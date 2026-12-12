#!/usr/bin/env bats
#
# vibe-web — the read-only queue page's API, and the vibe queue commands a session runs.
# Each test starts the server on a free port and talks to it with curl, as tailscale serve would.

load helper
load web

setup() {
  web_env
  web_start
}

ID=20261104-080000-proj-task

@test "vibe queue pause and resume: the paused file comes and goes; state reads it" {
  run "$REPO_ROOT/bin/vibe" queue pause
  [ "$status" -eq 0 ]
  [ -e "$Q/paused" ]
  [ "$(get /dev/api/state | sed '$d' | jq -r .paused)" = true ]
  run "$REPO_ROOT/bin/vibe" queue resume
  [ "$status" -eq 0 ]
  [ ! -e "$Q/paused" ]
}

@test "vibe-web: a POST to any route gets no 2xx and runs nothing; a GET without the right login is 403" {
  local r
  qjob "$ID" staged
  for r in state settings pause start retry merge seen whoami update-toolkit "job/$ID/log" nope; do
    run req POST "/dev/api/$r" -H 'Tailscale-User-Login: me@example.com' -H "Origin: https://127.0.0.1:$PORT" \
      -H 'Content-Type: application/json' -d "{\"id\": \"$ID\"}"
    [[ "${lines[${#lines[@]} - 1]}" != 2* ]] || false
  done
  [ ! -e "$Q/paused" ]
  [ ! -e "$Q/last-visit" ]
  [ ! -e "$Q/actions.log" ]
  [ "$(cat "$Q/queue/$ID/status")" = staged ]
  run req GET /dev/api/state
  [ "${lines[1]}" = 403 ]
  run req GET /dev/api/state -H 'Tailscale-User-Login: other@example.com'
  [ "${lines[1]}" = 403 ]
}

@test "vibe-web: no web_login in queue.conf: 403 for everyone" {
  printf 'web_port=%s\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  run req GET /dev/api/state -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 403 ]
}

@test "a foreign Host header gets 403" {
  local h
  for h in 'Host: evil.example' "Host: evil.example:$PORT" 'Host: 127.0.0.1@evil.example' 'Host: evil.ts.net.example' 'Host: [::1]x' 'Host:'; do
    run get /dev/api/settings -H "$h"
    [ "${lines[1]}" = 403 ]
  done
  # curl sends one Host header only. A duplicate needs a raw request.
  run python3 -c '
import socket, sys
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.sendall(b"GET /dev/api/settings HTTP/1.1\r\nHost: 127.0.0.1\r\nHost: 127.0.0.1\r\nTailscale-User-Login: me@example.com\r\nConnection: close\r\n\r\n")
print(s.recv(64).split(b" ")[1].decode())' "$PORT"
  [ "$output" = 403 ]
  # the Host check comes before the login check
  run req GET /dev/api/settings -H 'Host: evil.example'
  [ "${lines[0]}" = '{"error": "host"}' ]
  for h in "127.0.0.1:$PORT" localhost "[::1]:$PORT" machine.tail-1a2b.ts.net machine.tail-1a2b.ts.net:8443; do
    run get /dev/api/settings -H "Host: $h"
    [ "${lines[1]}" = 200 ]
  done
}

@test "vibe-web: an unknown or dropped route is 404; a route works under /dev/api, the old /queue/api and no prefix" {
  local r
  for r in /dev/api/nope /queue/api/nope /nope /dev/api/whoami /dev/api/seen /api/settings /other/api/settings /dev/api/queue/api/settings; do
    run req GET "$r" -H 'Tailscale-User-Login: me@example.com'
    [ "${lines[1]}" = 404 ]
  done
  for r in /dev/api/settings /queue/api/settings /settings; do
    run req GET "$r" -H 'Tailscale-User-Login: me@example.com'
    [ "${lines[1]}" = 200 ]
    run req GET "$r"
    [ "${lines[1]}" = 403 ]
  done
}

@test "vibe-web: the unit runs only on a server" {
  grep -q '^ExecStart=%h/bin/vibe-web$' "$REPO_ROOT/claude/systemd/vibe-web.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$REPO_ROOT/claude/systemd/vibe-web.service"
}

@test "vibe-web: a stalled client blocks nobody" {
  python3 -c '
import socket, sys, time
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.sendall(b"GET /state HTTP/1.1\r\n")
time.sleep(5)' "$PORT" &
  sleep 0.5
  run req GET /dev/api/settings -H 'Tailscale-User-Login: me@example.com' --max-time 2
  [ "${lines[1]}" = 200 ]
  kill $! 2>/dev/null || true
}

@test "vibe queue conf: sets a key; refuses an unknown key" {
  run "$REPO_ROOT/bin/vibe" queue conf review_rounds=2
  [ "$status" -eq 0 ]
  grep -qx review_rounds=2 "$XDG_CONFIG_HOME/vibe/queue.conf"
  run "$REPO_ROOT/bin/vibe" queue conf web_port=1
  [ "$status" -eq 1 ]
  grep -qx "web_port=$PORT" "$XDG_CONFIG_HOME/vibe/queue.conf"
}

@test "vibe queue unlimit: the usage limit goes" {
  mkdir -p "$Q"
  echo $(($(date +%s) + 3600)) >"$Q/limit"
  run "$REPO_ROOT/bin/vibe" queue unlimit
  [ "$status" -eq 0 ]
  [ ! -e "$Q/limit" ]
}

@test "vibe queue start: a staged job is queued" {
  qjob "$ID" staged
  run "$REPO_ROOT/bin/vibe" queue start "$ID"
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/queue/$ID/status")" = queued ]
  run "$REPO_ROOT/bin/vibe" queue start "$ID"
  [ "$status" -eq 1 ]
}

@test "vibe queue retry: no note: a failed job is queued again with its own task, the old one archived" {
  local n
  qjob "$ID" failed
  run "$REPO_ROOT/bin/vibe" queue retry "$ID"
  [ "$status" -eq 0 ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  [ "$(find "$Q/queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = task ]
}

@test "vibe queue retry: a note ends the task of a job without HANDOFF.md; a blocked job needs one" {
  local n
  qjob "$ID" blocked
  run "$REPO_ROOT/bin/vibe" queue retry "$ID"
  [ "$status" -eq 1 ]
  [[ "$output" == *"is blocked"*"give it a note"* ]] || false
  [ -d "$Q/queue/$ID" ]
  run "$REPO_ROOT/bin/vibe" queue retry "$ID" "Use plan B."
  [ "$status" -eq 0 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Use plan B.')" ]
  echo "done" >"$n/status"
  echo "$URL" >"$n/pr"
  run "$REPO_ROOT/bin/vibe" queue retry "${n##*/}" x
  [ "$status" -eq 1 ]
  [[ "$output" == *"is done with a PR — fix it"* ]] || false
}

@test "vibe queue retry with a note and a HANDOFF.md: a failed job keeps its plan, the note ends the task; a blocked job gets the answer" {
  local r wt n h
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nImplement the parser, then run the gate.\n\n## Blockers\n\nNone.\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  h="$(git -C "$wt" rev-parse HEAD)"
  qjob "$ID" failed
  echo "$wt" >"$Q/queue/$ID/worktree"
  run "$REPO_ROOT/bin/vibe" queue retry "$ID" "Also run the linter."
  [ "$status" -eq 0 ]
  grep -qx 'Implement the parser, then run the gate.' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" rev-parse HEAD)" = "$h" ]
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Also run the linter.')" ]
  [ "$(cat "$n/worktree")" = "$wt" ]
  # The follow-up stops on a question: a retry with a note answers it in HANDOFF.md.
  echo blocked >"$n/status"
  run "$REPO_ROOT/bin/vibe" queue retry "${n##*/}" "Plan B."
  [ "$status" -eq 0 ]
  [ "$(sed -n '/^## Next action/,/^## Blockers/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers')" ]
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): ${n##*/} unblocked" ]
}

@test "vibe queue cancel: a queued job ends skipped" {
  qjob "$ID"
  run "$REPO_ROOT/bin/vibe" queue cancel "$ID"
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/queue/$ID/status")" = skipped ]
}

@test "vibe queue stop: a running job gets the stop file" {
  qjob "$ID" running
  run "$REPO_ROOT/bin/vibe" queue stop "$ID"
  [ "$status" -eq 0 ]
  [ -s "$Q/queue/$ID/stop" ]
}

@test "vibe queue archive: an ended job moves to the archive" {
  qjob "$ID" "done"
  run "$REPO_ROOT/bin/vibe" queue archive "$ID"
  [ "$status" -eq 0 ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
}

# --- M3: review actions -------------------------------------------------------

URL=https://github.com/o/proj/pull/7

# newjob — the one queue dir that is not $ID.
newjob() { find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID"; }

@test "vibe queue retry: a blocked job's note replaces next action and blockers in HANDOFF.md; commit, push, follow-up queued, original archived" {
  local r wt n
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nPick a plan.\n\n## Blockers\n\nPlan A or B?\n\n## Gotchas\n\n- keep me\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  run "$REPO_ROOT/bin/vibe" queue retry "$ID" "Plan B."
  [ "$status" -eq 0 ]
  [ "$(sed -n '/^## Next action/,/^## Gotchas/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers\n\nAnswer: Plan B.\n\n## Gotchas')" ]
  grep -qx -- '- keep me' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): $ID unblocked" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse task)" = "$(git -C "$wt" rev-parse HEAD)" ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  n="$(newjob)"
  grep -qx branch=task "$n/job"
  [ "$(cat "$n/worktree")" = "$wt" ]
  [ "$(cat "$n/prompt.md")" = task ]
}

@test "vibe queue retry: a relative core.hooksPath runs no hook of the job's tree on the HANDOFF.md commit and the push" {
  local r wt m="$BATS_TEST_TMPDIR/hooked"
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  hook_files "$r" "$m" pre-commit commit-msg post-commit pre-push
  git -C "$r" config core.hooksPath .githooks
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nPick a plan.\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" -c core.hooksPath=/dev/null commit -q -m "docs: handoff"
  git -C "$wt" -c core.hooksPath=/dev/null push -q origin task
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  run "$REPO_ROOT/bin/vibe" queue retry "$ID" "Plan B."
  [ "$status" -eq 0 ]
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): $ID unblocked" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse task)" = "$(git -C "$wt" rev-parse HEAD)" ]
  [ ! -e "$m" ]
}

@test "vibe queue retry: a note for a blocked job with a HANDOFF.md waits until no job on its branch is queued" {
  local wt="$BATS_TEST_TMPDIR/wt"
  mkdir -p "$wt" && echo '# Handoff' >"$wt/HANDOFF.md"
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  qjob 20261104-090000-proj-task
  run "$REPO_ROOT/bin/vibe" queue retry "$ID" yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"is queued — wait until it ends"* ]] || false
  [ "$(find "$Q/queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 2 ]
}

@test "vibe queue fix: a follow-up job on the PR's branch, also from an archived job; refuses while one is queued or running" {
  local n
  qjob "$ID" "done"
  echo "$URL" >"$Q/queue/$ID/pr"
  "$REPO_ROOT/bin/vibe" queue archive "$ID" >/dev/null
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" Rename foo to bar.
  [ "$status" -eq 0 ]
  n="$(newjob)"
  grep -qx branch=task "$n/job"
  grep -qF "Fix on $URL (the task above is done; do only this): Rename foo to bar." "$n/prompt.md"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" again
  [ "$status" -eq 1 ]
  [[ "$output" == *"is queued — wait until it ends"* ]] || false
  echo running >"$n/status"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" again
  [ "$status" -eq 1 ]
  [[ "$output" == *"is running — wait until it ends"* ]] || false
  run "$REPO_ROOT/bin/vibe" queue fix https://github.com/o/proj/pull/99 x
  [ "$status" -eq 1 ]
  [[ "$output" == *"no job has PR"* ]] || false
}

@test "vibe queue fix: from a review round, an agent job, no review=" {
  local n
  qjob "$ID" "done"
  qjob "$ID-review2" "done"
  printf 'follow=1\nreview=2\n' >>"$Q/queue/$ID-review2/job"
  echo "$URL" >"$Q/queue/$ID-review2/pr"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" Rename foo.
  [ "$status" -eq 0 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID" ! -name "$ID-review2")"
  run grep -cE '^(review|follow)=' "$n/job"
  [ "$output" = 0 ]
}

@test "vibe queue choose: a job with no PR is retried with the option; the line is recorded in the archived dir" {
  local n
  qjob "$ID" blocked
  printf 'Pick a plan [a] [b]\n' >"$Q/queue/$ID/needs-you"
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 1 b
  [ "$status" -eq 0 ]
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: b')" ]
  [ "$(cat "$Q/archive/$(date +%Y-%m)/$ID/answered")" = "$(printf '1\tb')" ]
}

@test "vibe queue choose: a blocked job with a PR and a done job with none are retried with the option" {
  local n
  qjob "$ID" blocked
  echo "$URL" >"$Q/queue/$ID/pr"
  printf 'Pick a plan [a] [b]\n' >"$Q/queue/$ID/needs-you"
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 1 a
  [ "$status" -eq 0 ]
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: a')" ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  rm -rf "${n:?}"
  qjob "$ID-r" "done"
  echo "output=report" >>"$Q/queue/$ID-r/job"
  printf 'Pick a plan [a] [b]\n' >"$Q/queue/$ID-r/needs-you"
  run "$REPO_ROOT/bin/vibe" queue choose "$ID-r" 1 b
  [ "$status" -eq 0 ]
  [ "$(cat "$(find "$Q/queue" -mindepth 1 -maxdepth 1)/prompt.md")" = "$(printf 'task\n\nNote: b')" ]
}

@test "vibe queue choose: a job with a PR gets a fix job; an information line only clears; a bad line, option or a busy branch records nothing" {
  local n
  qjob "$ID" "done"
  echo "$URL" >"$Q/queue/$ID/pr"
  printf 'Pick a plan [a] [b]\n\nThe docs moved.\n' >"$Q/queue/$ID/needs-you"
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 1 c
  [ "$status" -eq 1 ]
  [[ "$output" == *"has no option [c]"* ]] || false
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 2 a
  [ "$status" -eq 1 ]
  [[ "$output" == *"has no open needs-you line 2"* ]] || false
  [ ! -e "$Q/queue/$ID/answered" ]
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 3
  [ "$status" -eq 0 ]
  [ -z "$(newjob)" ]
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 3
  [ "$status" -eq 1 ]
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 1 b
  [ "$status" -eq 0 ]
  n="$(newjob)"
  grep -qF "Fix on $URL (the task above is done; do only this): Pick a plan → b" "$n/prompt.md"
  [ "$(cat "$Q/queue/$ID/answered")" = "$(printf '3\t\n1\tb')" ]
  printf 'Pick again [x]\n' >>"$Q/queue/$ID/needs-you"
  run "$REPO_ROOT/bin/vibe" queue choose "$ID" 4 x
  [ "$status" -eq 1 ]
  [[ "$output" == *"is queued — wait until it ends"* ]] || false
  [ "$(cat "$Q/queue/$ID/answered")" = "$(printf '3\t\n1\tb')" ]
}

# --- M4: new work and recurring jobs -------------------------------------------

# qnew — the one queue dir there is.
qnew() { find "$Q/queue" -mindepth 1 -maxdepth 1; }

@test "vibe queue new: every slot filled; refuses no done-when and a queued branch" {
  local r n
  r="$(make_repo proj)"
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x "" Add x.
  [ "$status" -ne 0 ]
  [[ "$output" == *"no done-when"* ]] || false
  [ ! -d "$Q/queue" ] || [ -z "$(qnew)" ]
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x 'bats tests/x.bats passes' Add the x feature.
  [ "$status" -eq 0 ]
  n="$(qnew)"
  no_slot "$n/prompt.md"
  grep -qx "repo=$r" "$n/job"
  grep -qx branch=feat-x "$n/job"
  grep -qx 'context=Add the x feature.' "$n/job"
  grep -qx 'Add the x feature.' "$n/prompt.md"
  grep -qxF -- '- **Done when:** bats tests/x.bats passes' "$n/prompt.md"
  grep -qxF '**Changed:** <changed>' "$n/prompt.md"
  run grep -cE 'Source:|Kind:|Decisions/risks|report.md' "$n/prompt.md"
  [ "$output" = 0 ]
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x 'it works' Again.
  [ "$status" -ne 0 ]
  [[ "$output" == *"feat-x is queued"* ]] || false
  [ "$(qnew | wc -l | tr -d ' ')" = 1 ]
}

@test "source: queue new writes no from= key; --from writes one, and a bad --from queues nothing" {
  local r n bad
  r="$(make_repo proj)"
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x 'it works' Add x.
  [ "$status" -eq 0 ]
  [ "$(grep -c '^from=' "$(qnew)/job")" = 0 ]
  rm -rf "${Q:?}/queue"
  for bad in report "report a b" "$(printf 'report a\nmodel=opus')" "Report a"; do
    run "$REPO_ROOT/bin/vibe" queue new --from "$bad" "$r" feat-y 'it works' Add y.
    [ "$status" -ne 0 ]
    [[ "$output" == *"bad --from"* ]] || false
  done
  [ ! -d "$Q/queue" ] || [ -z "$(qnew)" ]
  run "$REPO_ROOT/bin/vibe" queue new --from "report 20261104-080000-proj-rep" "$r" feat-y 'it works' Add y.
  [ "$status" -eq 0 ]
  n="$(qnew)"
  [ "$(grep -c '^from=' "$n/job")" = 1 ]
  grep -qx 'from=report 20261104-080000-proj-rep' "$n/job"
}

# optin REPO JOB — REPO opts into the catalogue JOB, committed.
optin() {
  mkdir -p "$1/.vibe-jobs"
  printf -- '---\n---\n\nCheck it.\n' >"$1/.vibe-jobs/$2.md"
  git -C "$1" add .vibe-jobs && git -C "$1" commit -q -m "opt in $2"
}

@test "vibe job run: one recurring job queued now" {
  local r
  r="$(make_repo proj)"
  optin "$r" codebase-health
  run "$REPO_ROOT/bin/vibe" job run "$r" codebase-health
  [ "$status" -eq 0 ]
  grep -qx branch=jobs/codebase-health "$(qnew)/job"
  grep -qx recurring=codebase-health "$(qnew)/job"
}

@test "queue.conf: a trailing # comment, as in the docs, is no part of the value" {
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  printf 'review_rounds=2   # two\nweb_port=%s      # the page endpoint\nweb_login=me@example.com   # your login\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  web_start
  run req GET /dev/api/settings -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 200 ]
}

@test "vibe queue retry: a failed review round comes back as an agent job: no review= or follow=" {
  local n
  qjob "$ID" "done"
  qjob "$ID-review1" failed
  printf 'follow=1\nreview=1\n' >>"$Q/queue/$ID-review1/job"
  run "$REPO_ROOT/bin/vibe" queue retry "$ID-review1"
  [ "$status" -eq 0 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID")"
  run grep -cE '^(review|follow)=' "$n/job"
  [ "$output" = 0 ]
}

@test "GET settings: lists each claude-rc unit file once; the template is none" {
  local u="$XDG_CONFIG_HOME/systemd/user"
  # The servers: an instance unit file in the user dir or a *.wants/ of it, each once; the template is none.
  mkdir -p "$u/default.target.wants"
  touch "$u/claude-rc@.service" "$u/claude-rc@thesis.service"
  ln -s "$u/claude-rc@thesis.service" "$u/default.target.wants/claude-rc@thesis.service"
  ln -s "$u/claude-rc@.service" "$u/default.target.wants/claude-rc@agentic-dev-toolkit.service"
  run get /dev/api/settings
  [ "${lines[1]}" = 200 ]
  [ "$(jq -r '.servers | join(",")' <<<"${lines[0]}")" = agentic-dev-toolkit,thesis ]
}

@test "vibe server-remove: systemctl disables and stops, the unit symlink goes, a drop-in dir and a real unit file stay" {
  local u="$XDG_CONFIG_HOME/systemd/user" src="$BATS_TEST_TMPDIR/unit-src"
  mkdir -p "$u/claude-rc@thesis.service.d" "$src"
  touch "$src/claude-rc@thesis.service" "$u/claude-rc@other.service" "$u/claude-rc@thesis.service.d/override.conf"
  ln -s "$src/claude-rc@thesis.service" "$u/claude-rc@thesis.service"
  # A failed disable leaves the link: the server is not half removed.
  cp "$STUBS/systemctl" "$STUBS/systemctl.ok"
  printf '#!/bin/sh\nexit 1\n' >"$STUBS/systemctl"
  run "$REPO_ROOT/bin/vibe" server-remove thesis
  [ "$status" -ne 0 ]
  [ -L "$u/claude-rc@thesis.service" ]
  mv "$STUBS/systemctl.ok" "$STUBS/systemctl"
  run "$REPO_ROOT/bin/vibe" server-remove thesis
  [ "$status" -eq 0 ]
  grep -qx -- '--user disable --now claude-rc@thesis' "$STUBS/systemctl.log"
  [ ! -e "$u/claude-rc@thesis.service" ]
  [ ! -L "$u/claude-rc@thesis.service" ]
  [ -f "$u/claude-rc@thesis.service.d/override.conf" ]
  [ -f "$src/claude-rc@thesis.service" ]
  # A unit file that is no symlink stays; a name with no unit file is refused before systemctl runs.
  run "$REPO_ROOT/bin/vibe" server-remove other
  [ "$status" -eq 0 ]
  [[ "$output" == *"not a symlink: kept"* ]] || false
  [ -f "$u/claude-rc@other.service" ]
  : >"$STUBS/systemctl.log"
  run "$REPO_ROOT/bin/vibe" server-remove nosuch
  [ "$status" -eq 1 ]
  [[ "$output" == *"no claude-rc@nosuch unit file"* ]] || false
  [ ! -s "$STUBS/systemctl.log" ]
}

@test "vibe server-remove: an empty or missing name, or a name with no unit file, is refused before systemctl runs" {
  local n
  for n in "" nosuch; do
    run "$REPO_ROOT/bin/vibe" server-remove "$n"
    [ "$status" -ne 0 ]
  done
  run "$REPO_ROOT/bin/vibe" server-remove
  [ "$status" -ne 0 ]
  [ ! -s "$STUBS/systemctl.log" ]
}

@test "GET job/<id>/<file>: only the listed files, as plain text; no log, ../, other file or symlink" {
  local d="$Q/queue/$ID"
  qjob "$ID" "done"
  echo "# the report" >"$d/report.md"
  echo "gate ok" >"$d/gate.log"
  ln -s "$d/job" "$d/pr.md"
  echo '{"type":"system"}' >"$d/log"
  run get "/dev/api/job/$ID/report.md"
  [ "${lines[0]}" = "# the report" ]
  [ "${lines[1]}" = 200 ]
  echo "**Changed:** x" >"$d/pr-body.md"
  [ "$(get "/dev/api/job/$ID/pr-body.md" | sed -n 1p)" = "**Changed:** x" ]
  echo '$ make check' >"$d/check.log"
  echo "**R1** — 0 findings" >"$d/round-details.md"
  [ "$(get "/dev/api/job/$ID/check.log" | sed -n 1p)" = '$ make check' ]
  [ "$(get "/dev/api/job/$ID/round-details.md" | sed -n 1p)" = "**R1** — 0 findings" ]
  run curl -s -D - -o /dev/null -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/job/$ID/gate.log"
  [[ "$output" == *"Content-Type: text/plain; charset=utf-8"*"X-Content-Type-Options: nosniff"* ]] || false
  for p in "job/$ID/log" "job/$ID/status" "job/$ID/pr.md" "job/$ID/../$ID/note" "job/$ID/.." "job/../queue/$ID/note" "job/$ID/missing/note"; do
    run get "/dev/api/$p" --path-as-is
    [[ "$output" == *$'\n404' ]] || false
  done
  run req GET "/job/$ID/report.md"
  [ "${lines[1]}" = 403 ]
}

@test "GET job/<id>/job, prompt.md and spec.md: the overlay's three files as plain text" {
  local d="$Q/queue/$ID"
  qjob "$ID" "done"
  printf '# Agent job\n' >"$d/prompt.md"
  printf '# Spec\n' >"$d/spec.md"
  [ "$(get "/dev/api/job/$ID/job" | sed -n 1p)" = "$(sed -n 1p "$d/job")" ]
  [ "$(get "/dev/api/job/$ID/prompt.md" | sed -n 1p)" = "# Agent job" ]
  [ "$(get "/dev/api/job/$ID/spec.md" | sed -n 1p)" = "# Spec" ]
}

@test "GET job/<id>/<file> and log/stream: an archived job is read from the latest archive/<month>/" {
  local d="$Q/archive/2026-11/$ID"
  qjob "$ID" "done"
  mkdir -p "${d%/*}" "$Q/archive/2026-10/$ID" && mv "$Q/queue/$ID" "$d"
  echo "# the old report" >"$Q/archive/2026-10/$ID/report.md"
  echo "# the report" >"$d/report.md"
  echo 'plain line' >"$d/log"
  [ "$(get "/dev/api/job/$ID/report.md" | sed -n 1p)" = "# the report" ]
  run curl -s --max-time 10 -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/dev/api/job/$ID/log/stream"
  [ "$(grep '^data: "' <<<"$output")" = 'data: "plain line"' ]
}

@test "GET job/<id>/<file>: an archived job's file is served too" {
  local d="$Q/archive/2026-11/$ID"
  mkdir -p "$d"
  echo "**R1** — 0 findings" >"$d/round-details.md"
  run get "/dev/api/job/$ID/round-details.md"
  [ "${lines[0]}" = "**R1** — 0 findings" ]
  [ "${lines[1]}" = 200 ]
  run get "/dev/api/job/$ID/gate.log"
  [[ "$output" == *$'\n404' ]] || false
}

@test "GET job/<id>/gate.log and check.log: a small log whole; a big one its last 64 KiB from a line start; a nested path is 404" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  printf '$ make test\nok 1\n' >"$d/gate.log"
  run get "/dev/api/job/$ID/gate.log"
  [ "${lines[0]}" = '$ make test' ]
  echo '$ make gate' >"$d/gate-agent.log"
  echo '$ make first' >"$d/check-agent.log"
  run get "/dev/api/job/$ID/gate-agent.log"
  [ "${lines[0]}" = '$ make gate' ]
  run get "/dev/api/job/$ID/check-agent.log"
  [ "${lines[0]}" = '$ make first' ]
  { echo '$ make test' && seq 1 60000 && echo 'not ok 1 the end'; } >"$d/check.log"
  run get "/dev/api/job/$ID/check.log"
  [ "${lines[${#lines[@]} - 2]}" = 'not ok 1 the end' ]
  [[ "${lines[0]}" =~ ^[0-9]+$ ]] || false
  [ "${#output}" -lt 70000 ]
  { echo '$ make test' && python3 -c 'print("x" * 100000)'; } >"$d/gate.log"
  run get "/dev/api/job/$ID/gate.log"
  [ "${#lines[0]}" -gt 60000 ]
  mkdir -p "$d/out" && echo x >"$d/out/report.md"
  run get "/dev/api/job/$ID/out/report.md"
  [[ "$output" == *$'\n404' ]] || false
}

@test "GET state: the vibe queue state JSON; GET settings: commit, toolkit lines, servers and conf; both need the login" {
  qjob "$ID" blocked
  echo "Pick a plan [a] [b]" >"$Q/queue/$ID/needs-you"
  run get /dev/api/state
  [ "${lines[${#lines[@]} - 1]}" = 200 ]
  [ "$(get /dev/api/state | sed '$d' | jq -r '.needs_you[] | select(.kind == "line") | "\(.kind) \(.id) \(.options | join(","))"')" = "line $ID:1 a,b" ]
  [ "$(get /dev/api/state | sed '$d' | jq -r '.jobs[0].state')" = blocked ]
  run get /dev/api/settings
  [ "${lines[1]}" = 200 ]
  [ "$(jq -r '"\(.commit)|\(.servers | length)|\(.conf | endswith("config/vibe"))"' <<<"${lines[0]}")" = "|0|true" ]
  run req GET /dev/api/state
  [ "${lines[1]}" = 403 ]
}

@test "GET job/<id>/log/stream: a log whose last 64 KB are one cut line streams the lines after it and ends" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  head -c 70000 /dev/zero | tr '\0' x >"$d/log"
  (sleep 1.5 && printf 'xx\nafter the cut\n' >>"$d/log" && sleep 1 && echo "done" >"$d/status") &
  run curl -s --max-time 10 -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/dev/api/job/$ID/log/stream"
  [ "$(grep '^data: "' <<<"$output")" = 'data: "after the cut"' ]
  [[ "$output" == *$'event: end\n'* ]] || false
}

@test "GET job/<id>/log/stream: SSE of the agent texts and tool calls, the last 30 first; new lines follow; it ends after the job stops; a link is 404" {
  local d="$Q/queue/$ID" i
  qjob "$ID" running
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  TZ=UTC web_start
  run get "/dev/api/job/$ID/log/stream"
  [ "${lines[1]}" = 404 ]
  {
    printf '{"type":"system","subtype":"init"}\n'
    for i in $(seq 40); do
      printf '{"type":"assistant","timestamp":"2026-11-17T09:05:30.000Z","message":{"content":[{"type":"text","text":"Text  %s\\nmore"}]}}\n' "$i"
    done
    printf '{"type":"assistant","timestamp":"2026-11-17T09:07:00.000Z","parent_tool_use_id":"tu_1","message":{"content":[{"type":"text","text":"Sub text"}]}}\n'
    printf '{"type":"assistant","timestamp":"2026-11-17T09:08:00.000Z","message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"bin/vibe","description":"Fix the gate"}}]}}\n'
    echo 'plain line'
  } >"$d/log"
  (sleep 1.5 && echo '{"type":"assistant","timestamp":"2026-11-17T09:09:00.000Z","message":{"content":[{"type":"text","text":"Late"}]}}' >>"$d/log" && sleep 1 && echo "done" >"$d/status") &
  run curl -s --max-time 10 -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/dev/api/job/$ID/log/stream"
  [ "$(grep -c '^data: "' <<<"$output")" = 31 ]
  [ "$(grep '^data: "' <<<"$output" | sed -n '1p;28,31p' | paste -sd'|' -)" = 'data: "09:05 Text 13 more"|data: "09:05 Text 40 more"|data: "09:08 Edit: Fix the gate"|data: "plain line"|data: "09:09 Late"' ]
  [[ "$output" == *$'event: end\n'* ]] || false
  mv "$d/log" "$d/log.real" && ln -s "$d/log.real" "$d/log"
  run get "/dev/api/job/$ID/log/stream"
  [ "${lines[1]}" = 404 ]
}
