#!/usr/bin/env bats
#
# vibe-web — the queue page's API. Each test starts the server on a
# free port and talks to it with curl, as tailscale serve would.

load helper
load web

setup() {
  web_env
  # A hung command waits out the timeout: 5 s here. 3 s killed a pause or render under load.
  case "$BATS_TEST_DESCRIPTION" in *hung*) export VIBE_WEB_TIMEOUT=5 ;; esac
  web_start
}

ID=20261104-080000-proj-task

@test "vibe-web: the right login pauses and resumes; one log line per write" {
  run post /queue/api/pause
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ -e "$Q/paused" ]
  [ "$(wc -l <"$Q/actions.log" | tr -d ' ')" = 1 ]
  [ "$(get /queue/api/state | sed '$d' | jq -r .paused)" = true ]
  grep -q $'\tme@example.com\tvibe queue pause\t0$' "$Q/actions.log"
  run post /resume
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/paused" ]
  [ "$(wc -l <"$Q/actions.log" | tr -d ' ')" = 2 ]
}

@test "vibe-web: a wrong or absent login, a foreign Origin, a non-JSON body get 403 and change nothing" {
  run req POST /queue/api/pause -H 'Tailscale-User-Login: other@example.com' -H "Origin: https://127.0.0.1:$PORT" -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H "Origin: https://127.0.0.1:$PORT" -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H 'Origin: https://evil.example.com' -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -H 'Origin: https://evil.example.com'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H "Origin: https://127.0.0.1:$PORT" -d 'a=1'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -d 'not json'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -d '[1]'
  [ "${lines[1]}" = 403 ]
  run req GET /queue/api/pause -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 404 ]
  [ ! -e "$Q/paused" ]
  [ ! -e "$Q/actions.log" ]
}

@test "vibe-web: no web_login in queue.conf: 403 for everyone" {
  printf 'web_port=%s\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  run post /queue/api/pause
  [ "${lines[1]}" = 403 ]
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 403 ]
  [ ! -e "$Q/paused" ]
}

@test "vibe-web: GET whoami returns the login, with and without the mount prefix" {
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[0]}" = '{"login": "me@example.com"}' ]
  [ "${lines[1]}" = 200 ]
  run req GET /whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 200 ]
  run req GET /queue/api/whoami
  [ "${lines[1]}" = 403 ]
}

@test "vibe-web: an unknown route is 404 and runs nothing" {
  run post /queue/api/nope
  [ "${lines[1]}" = 404 ]
  [ ! -e "$Q/actions.log" ]
}

@test "vibe-web: the unit runs only on a server; a restart keeps the detached ws commands" {
  grep -q '^ExecStart=%h/bin/vibe-web$' "$REPO_ROOT/claude/systemd/vibe-web.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$REPO_ROOT/claude/systemd/vibe-web.service"
  grep -q '^KillMode=process$' "$REPO_ROOT/claude/systemd/vibe-web.service"
}

@test "vibe-web: a bad Content-Length gets 403; a stalled client blocks nobody" {
  run post /queue/api/pause -H 'Content-Length: -1' --max-time 5
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -H 'Content-Length: 70000' --max-time 5
  [ "${lines[1]}" = 403 ]
  python3 -c '
import socket, sys, time
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.sendall(b"POST /pause HTTP/1.1\r\n")
time.sleep(5)' "$PORT" &
  sleep 0.5
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com' --max-time 2
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/paused" ]
  kill $! 2>/dev/null || true
}

@test "route conf: sets a key; vibe refuses an unknown key; a newline in the value is 400" {
  run act conf '{"set": "review_rounds=2"}'
  [ "${lines[1]}" = 200 ]
  grep -qx review_rounds=2 "$XDG_CONFIG_HOME/vibe/queue.conf"
  grep -q $'\tvibe queue conf review_rounds=2\t0$' "$Q/actions.log"
  run act conf '{"set": "web_port=1"}'
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
  grep -q $'\tvibe queue conf web_port=1\t1$' "$Q/actions.log"
  grep -qx "web_port=$PORT" "$XDG_CONFIG_HOME/vibe/queue.conf"
  run act conf '{"set": "review_rounds=2\nweb_login=evil@example.com"}'
  [ "${lines[1]}" = 400 ]
  grep -qx web_login=me@example.com "$XDG_CONFIG_HOME/vibe/queue.conf"
  run grep -c evil "$XDG_CONFIG_HOME/vibe/queue.conf"
  [ "$output" = 0 ]
}

@test "route restart: systemctl restarts vibe-queue" {
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue" ]
  grep -q $'\tsystemctl --user restart vibe-queue\t0$' "$Q/actions.log"
}

@test "route update-toolkit: pulls, installs, doctor; no systemctl restart of vibe-web; it re-execs itself after its reply" {
  local t o w="$BATS_TEST_TMPDIR/web"
  t="$(make_repo kit)"
  printf '#!/bin/sh\necho "install $*" >>"%s/install.log"\n' "$STUBS" >"$t/install.sh"
  chmod +x "$t/install.sh"
  git -C "$t" add install.sh && git -C "$t" commit -q -m installer && git -C "$t" push -q origin main
  o="$(clone_repo kit kit-other)"
  mkdir -p "$o/bin" && echo new >"$o/bin/vibe-web"
  git -C "$o" add bin && git -C "$o" commit -q -m endpoint && git -C "$o" push -q origin main
  # A copy of vibe-web beside a link to bin/vibe: the test changes the copy under the running server.
  mkdir -p "$w/bin" && cp "$REPO_ROOT/bin/vibe-web" "$w/bin/" && ln -s "$REPO_ROOT/bin/vibe" "$w/bin/vibe"
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  VIBE_TOOLKIT="$t" "$w/bin/vibe-web" 2>>"$BATS_TEST_TMPDIR/web.log" &
  echo $! >"$BATS_TEST_TMPDIR/web.pid"
  curl -s -o /dev/null --retry 30 --retry-connrefused --retry-delay 1 "http://127.0.0.1:$PORT/"
  printf '%s\n' 'import sys; sys.stderr.write("vibe-web: new code\n")' | cat - "$w/bin/vibe-web" >"$w/new"
  mv "$w/new" "$w/bin/vibe-web"
  run act update-toolkit '{}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'*'toolkit at '* ]] || false
  [ "$(git -C "$t" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
  [ "$(cat "$STUBS/install.log")" = "$(printf 'install \ninstall doctor')" ]
  run grep vibe-web "$STUBS/systemctl.log"
  [ "$status" -ne 0 ]
  eventually grep -q 'vibe-web: new code' "$BATS_TEST_TMPDIR/web.log"
  run act pause '{}' --retry 30 --retry-connrefused --retry-delay 1
  [ "${lines[1]}" = 200 ]
  [ -e "$Q/paused" ]
}

@test "routes: a hung command is killed after the timeout and blocks no later write" {
  touch "$STUBS/hang"
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 124'* ]] || false
  run act pause '{}' --max-time 10
  [ "${lines[1]}" = 200 ]
  [ -e "$Q/paused" ]
}

@test "route unlimit: the usage limit goes" {
  mkdir -p "$Q"
  echo $(($(date +%s) + 3600)) >"$Q/limit"
  run act unlimit '{}'
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/limit" ]
}

@test "route start: a staged job is queued" {
  qjob "$ID" staged
  run act start "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/queue/$ID/status")" = queued ]
  run act start "{\"id\": \"$ID\"}"
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
}

@test "route retry: Run again with no note: a failed job is queued again with its own task, the old one archived" {
  local n
  qjob "$ID" failed
  run act retry "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -q $'\tvibe queue retry '"$ID"$'\t0$' "$Q/actions.log"
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  [ "$(find "$Q/queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = task ]
}

@test "route retry: a note ends the task of a job without HANDOFF.md; a blocked job needs one; a bad note is 400" {
  local n
  qjob "$ID" blocked
  run act retry "{\"id\": \"$ID\"}"
  [[ "${lines[0]}" == *'"code": 1'*"is blocked"*"give it a note"* ]] || false
  [ -d "$Q/queue/$ID" ]
  run act retry "{\"id\": \"$ID\", \"note\": \"a\\tb\"}"
  [ "${lines[1]}" = 400 ]
  run act retry "{\"id\": \"$ID\", \"note\": \"Use plan B.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Use plan B.')" ]
  echo "done" >"$n/status"
  echo "$URL" >"$n/pr"
  run "$REPO_ROOT/bin/vibe" queue retry "${n##*/}" x
  [ "$status" -eq 1 ]
  [[ "$output" == *"is done with a PR — fix it"* ]] || false
}

@test "route retry with a note and a HANDOFF.md: a failed job keeps its plan, the note ends the task; a blocked job gets the answer" {
  local r wt n h
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nImplement the parser, then run the gate.\n\n## Blockers\n\nNone.\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  h="$(git -C "$wt" rev-parse HEAD)"
  qjob "$ID" failed
  echo "$wt" >"$Q/queue/$ID/worktree"
  run act retry "{\"id\": \"$ID\", \"note\": \"Also run the linter.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx 'Implement the parser, then run the gate.' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" rev-parse HEAD)" = "$h" ]
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Also run the linter.')" ]
  [ "$(cat "$n/worktree")" = "$wt" ]
  # The follow-up stops on a question: Run again with a note answers it in HANDOFF.md.
  echo blocked >"$n/status"
  run act retry "{\"id\": \"${n##*/}\", \"note\": \"Plan B.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ "$(sed -n '/^## Next action/,/^## Blockers/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers')" ]
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): ${n##*/} unblocked" ]
}

@test "route cancel: a queued job ends skipped" {
  qjob "$ID"
  run act cancel "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/queue/$ID/status")" = skipped ]
}

@test "route stop: a running job gets the stop file" {
  qjob "$ID" running
  run act stop "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ -s "$Q/queue/$ID/stop" ]
}

@test "route archive: an ended job moves to the archive" {
  qjob "$ID" "done"
  run act archive "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
}

@test "routes: an absent, non-string or bad id is 400 and runs nothing" {
  qjob "$ID"
  for body in '{}' '{"id": 1}' '{"id": "../x"}' '{"id": "20261104-080000-a/../b"}' '{"id": "--help"}'; do
    run act cancel "$body"
    [ "${lines[1]}" = 400 ]
  done
  run act retry "{\"id\": \"$ID\", \"note\": \"a\tb\"}"
  [ "${lines[1]}" = 400 ]
  [ ! -e "$Q/actions.log" ]
  [ ! -e "$Q/queue/$ID/status" ]
}

# --- M3: review actions -------------------------------------------------------

URL=https://github.com/o/proj/pull/7

# newjob — the one queue dir that is not $ID.
newjob() { find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID"; }

@test "route retry: a blocked job's note replaces next action and blockers in HANDOFF.md; commit, push, follow-up queued, original archived" {
  local r wt n x="$BATS_TEST_TMPDIR/ext/kind/kind"
  mkdir -p "${x%/*}"
  printf '%s\n' '#!/bin/sh' "if [ \"\$1 \$2\" = 'event follow' ]; then echo \"\$5\" >>$BATS_TEST_TMPDIR/kind; fi" >"$x"
  chmod +x "$x" && echo "$x" >"$XDG_CONFIG_HOME/vibe/extensions"
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nPick a plan.\n\n## Blockers\n\nPlan A or B?\n\n## Gotchas\n\n- keep me\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  run act retry "{\"id\": \"$ID\", \"note\": \"Plan B.\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ "$(sed -n '/^## Next action/,/^## Gotchas/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers\n\nAnswer: Plan B.\n\n## Gotchas')" ]
  grep -qx -- '- keep me' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): $ID unblocked" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse task)" = "$(git -C "$wt" rev-parse HEAD)" ]
  [ "$(cat "$BATS_TEST_TMPDIR/kind")" = answer ] # the follow kind an extension hears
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

@test "route choose: a job with no PR is retried with the option; the line is recorded in the archived dir" {
  local n
  qjob "$ID" blocked
  printf 'Pick a plan [a] [b]\n' >"$Q/queue/$ID/needs-you"
  run act choose "{\"id\": \"$ID\", \"line\": \"1\", \"option\": \"b\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -q $'\tvibe queue choose '"$ID"$' 1 b\t0$' "$Q/actions.log"
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: b')" ]
  [ "$(cat "$Q/archive/$(date +%Y-%m)/$ID/answered")" = "$(printf '1\tb')" ]
  run act choose "{\"id\": \"$ID\", \"line\": \"0\"}"
  [ "${lines[1]}" = 400 ]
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

# optin REPO JOB — REPO opts into the catalogue JOB, committed.
optin() {
  mkdir -p "$1/.vibe-jobs"
  printf -- '---\n---\n\nCheck it.\n' >"$1/.vibe-jobs/$2.md"
  git -C "$1" add .vibe-jobs && git -C "$1" commit -q -m "opt in $2"
}

@test "route run: one recurring job queued now" {
  local r
  r="$(make_repo proj)"
  optin "$r" codebase-health
  run act run "{\"repo\": \"$r\", \"job\": \"codebase-health\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx branch=jobs/codebase-health "$(qnew)/job"
  grep -qx recurring=codebase-health "$(qnew)/job"
}

# shellcheck disable=SC2016  # the stub's own $i and $(seq)
@test "routes: a long output keeps its first and its last lines" {
  printf '#!/bin/sh\nfor i in $(seq 1 400); do printf "Line %%03d %%070d\\n" "$i" 0; done\n' >"$STUBS/systemctl"
  run act restart '{}'
  [[ "${lines[0]}" == *'"out": "Line 001 '* ]] || false
  [[ "${lines[0]}" == *'Line 400 '* ]] || false
  [[ "${lines[0]}" != *'Line 200 '* ]] || false
}

@test "queue.conf: a trailing # comment, as in the docs, is no part of the value" {
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  printf 'review_rounds=2   # two\nweb_port=%s      # the page endpoint\nweb_login=me@example.com   # your login\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  web_start
  run curl -s -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/whoami"
  [ "$output" = '{"login": "me@example.com"}' ]
}

@test "route retry: a failed review round comes back as an agent job: no review= or follow=" {
  local n
  qjob "$ID" "done"
  qjob "$ID-review1" failed
  printf 'follow=1\nreview=1\n' >>"$Q/queue/$ID-review1/job"
  run act retry "{\"id\": \"$ID-review1\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID")"
  run grep -cE '^(review|follow)=' "$n/job"
  [ "$output" = 0 ]
}

@test "route server-restart: systemctl restarts claude-rc@<name>; a glob or option is 400; GET settings lists each unit file once" {
  local u="$XDG_CONFIG_HOME/systemd/user"
  run act server-restart '{"server": "agentic-dev-toolkit"}'
  [ "${lines[1]}" = 200 ]
  grep -qx -- '--user restart claude-rc@agentic-dev-toolkit' "$STUBS/systemctl.log"
  for body in '{"server": "*"}' '{"server": "-x"}' '{"server": "a b"}' '{}'; do
    run act server-restart "$body"
    [ "${lines[1]}" = 400 ]
  done
  [ "$(grep -c restart "$STUBS/systemctl.log")" = 1 ]
  # The servers: an instance unit file in the user dir or a *.wants/ of it, each once; the template is none.
  mkdir -p "$u/default.target.wants"
  touch "$u/claude-rc@.service" "$u/claude-rc@thesis.service"
  ln -s "$u/claude-rc@thesis.service" "$u/default.target.wants/claude-rc@thesis.service"
  ln -s "$u/claude-rc@.service" "$u/default.target.wants/claude-rc@agentic-dev-toolkit.service"
  run get /queue/api/settings
  [ "${lines[1]}" = 200 ]
  [ "$(jq -r '.servers | join(",")' <<<"${lines[0]}")" = agentic-dev-toolkit,thesis ]
}

@test "route server-remove and vibe server-remove: systemctl disables and stops, the unit symlink goes, a drop-in dir and a real unit file stay" {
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
  run act server-remove '{"server": "thesis"}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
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
  run act server-remove '{"server": "nosuch"}'
  [[ "${lines[0]}" == *'"code": 1'*"no claude-rc@nosuch unit file"* ]] || false
  [ ! -s "$STUBS/systemctl.log" ]
  for body in '{"server": "*"}' '{"server": "-x"}' '{"server": "a b"}' '{"server": "../x"}' '{}'; do
    run act server-remove "$body"
    [ "${lines[1]}" = 400 ]
  done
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

# get PATH [CURL ARG...] — a read by the right login: the body, then the HTTP code.
get() {
  local p="$1"
  shift
  req GET "$p" -H 'Tailscale-User-Login: me@example.com' "$@"
}

@test "route job/<id>/<file>: only the listed files, as plain text; the log's tail; no ../, other file or symlink" {
  local d="$Q/queue/$ID"
  qjob "$ID" "done"
  echo "# the report" >"$d/report.md"
  echo "gate ok" >"$d/gate.log"
  ln -s "$d/job" "$d/pr.md"
  python3 -c 'import sys; [print("line %06d %s" % (i, "x" * 90)) for i in range(2000)]' >"$d/log"
  run get "/queue/api/job/$ID/report.md"
  [ "${lines[0]}" = "# the report" ]
  [ "${lines[1]}" = 200 ]
  echo "**Changed:** x" >"$d/pr-body.md"
  [ "$(get "/queue/api/job/$ID/pr-body.md" | sed -n 1p)" = "**Changed:** x" ]
  run curl -s -D - -o /dev/null -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/job/$ID/gate.log"
  [[ "$output" == *"Content-Type: text/plain; charset=utf-8"*"X-Content-Type-Options: nosniff"* ]] || false
  run get "/job/$ID/log"
  [ "${lines[2000 - 1]-}" = "" ] # the tail only
  [[ "$output" == *$'\nline 001999 '*$'\n200' ]] || false
  [ "${#output}" -le 65540 ]
  for p in "job/$ID/job" "job/$ID/pr.md" "job/$ID/../$ID/note" "job/$ID/.." "job/../queue/$ID/note" "job/$ID/missing/note"; do
    run get "/queue/api/$p" --path-as-is
    [[ "$output" == *$'\n404' ]] || false
  done
  run req GET "/job/$ID/report.md"
  [ "${lines[1]}" = 403 ]
}

@test "route job/<id>/tool.log, out/report.md, out/files: the log's tail, the report, the file list; a link out of the job dir is 404" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  printf 'tool=kapso\n' >>"$d/job"
  python3 -c 'import sys; [print("step %06d %s" % (i, "x" * 90)) for i in range(2000)]' >"$d/tool.log"
  run get "/queue/api/job/$ID/tool.log"
  [[ "$output" == *$'\nstep 001999 '*$'\n200' ]] || false
  [ "${#output}" -le 65540 ]
  mkdir -p "$d/out/files/sub" "$BATS_TEST_TMPDIR/secret"
  echo "# Tool report" >"$d/out/report.md"
  echo a,b >"$d/out/files/table.csv"
  echo x >"$d/out/files/sub/b.txt"
  run get "/queue/api/job/$ID/out/report.md"
  [ "${lines[0]}" = "# Tool report" ]
  run get "/queue/api/job/$ID/out/files/"
  [ "$output" = "$(printf 'table.csv\nsub/b.txt\n\n200')" ]
  # A name that is not UTF-8 (Linux; APFS refuses it): a ? in the list, not a dropped connection.
  if touch "$d/out/files/caf$(printf '\351').txt" 2>/dev/null; then
    run get "/queue/api/job/$ID/out/files/"
    [ "${lines[0]}" = "caf?.txt" ]
    [ "${lines[3]}" = 200 ]
    rm "$d/out/files/caf"*
  fi
  # gate.log is no log tail: the first line, the command, stays.
  { echo '$ make test' && python3 -c 'print("x" * 100000)'; } >"$d/gate.log"
  run get "/queue/api/job/$ID/gate.log"
  [ "${lines[0]}" = '$ make test' ]
  echo hidden >"$BATS_TEST_TMPDIR/secret/report.md"
  rm -rf "$d/out/files"
  ln -s "$BATS_TEST_TMPDIR/secret" "$d/out/files"
  for p in out/files out/job out/report.md/x; do
    run get "/queue/api/job/$ID/$p"
    [[ "$output" == *$'\n404' ]] || false
  done
  rm -rf "$d/out"
  ln -s "$BATS_TEST_TMPDIR/secret" "$d/out"
  run get "/queue/api/job/$ID/out/report.md"
  [[ "$output" == *$'\n404' ]] || false
}

# shellcheck disable=SC2016  # literal JSON
@test "vibe-web: no route the page dropped is left in ROUTES; a post to one is 404" {
  local r
  run python3 -c 'import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("vw", sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader("vw", l)); l.exec_module(m)
print(" ".join(sorted(m.ROUTES)))' "$REPO_ROOT/bin/vibe-web"
  [ "$status" -eq 0 ]
  [ "$output" = 'archive cancel choose conf merge pause restart resume retry run server-remove server-restart start stop unlimit update-toolkit' ]
  for r in now noreview gpu-cancel writes fix ready merge-order new roadmap roadmap-new opt-in triage servers worktrees worktree-remove sync answer steer hold feature-ready feature-archive reset skip skip-undo; do
    run act "$r" '{"id": "20261104-080000-proj-task", "repo": "/x", "pr": "https://github.com/o/p/pull/1", "text": "x"}'
    [ "${lines[1]}" = 404 ]
  done
  [ ! -e "$Q/actions.log" ]
}

@test "routes: output that is not UTF-8 still gets a reply and a log line" {
  printf '#!/bin/sh\nprintf "bad \\377 byte\\n"\n' >"$STUBS/systemctl"
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'*'bad '?'ufffd byte'* ]] || false
  grep -q $'\tsystemctl --user restart vibe-queue\t0$' "$Q/actions.log"
}

@test "extension routes: a vibe argv with ARGS slots is a route; a built-in act, another program or an unknown slot is skipped with a log line" {
  local x="$BATS_TEST_TMPDIR/ext/kard/kard"
  mkdir -p "${x%/*}"
  # shellcheck disable=SC2016 # the stub's own $1
  printf '%s\n' '#!/bin/sh' '[ "$1" = describe ] || exit 0' 'echo "route kard-go vibe queue pause"' 'echo "route stop vibe queue cancel {id}"' \
    'echo "route shx sh -c {id}"' 'echo "route badkey vibe queue stop {nokey}"' >"$x"
  chmod +x "$x" && echo "$x" >"$XDG_CONFIG_HOME/vibe/extensions"
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")"
  web_start
  run act kard-go '{}'
  [ "${lines[1]}" = 200 ]
  grep -q $'\tvibe queue pause\t' "$Q/actions.log"
  run act stop "{\"id\": \"$ID\"}"
  grep -q $'\tvibe queue stop '"$ID"$'\t' "$Q/actions.log"
  for r in shx badkey; do
    run act "$r" "{\"id\": \"$ID\"}"
    [ "${lines[1]}" = 404 ]
  done
  [ "$(grep -c '^vibe-web: route skipped: ' "$BATS_TEST_TMPDIR/web.log")" = 3 ]
}

@test "GET state: the vibe queue state JSON; GET settings: commit, toolkit lines, servers and conf; both need the login" {
  qjob "$ID" blocked
  echo "Pick a plan [a] [b]" >"$Q/queue/$ID/needs-you"
  run get /queue/api/state
  [ "${lines[${#lines[@]} - 1]}" = 200 ]
  [ "$(get /queue/api/state | sed '$d' | jq -r '.needs_you[] | select(.kind == "line") | "\(.kind) \(.id) \(.options | join(","))"')" = "line $ID:1 a,b" ]
  [ "$(get /queue/api/state | sed '$d' | jq -r '.jobs[0].state')" = blocked ]
  run get /queue/api/settings
  [ "${lines[1]}" = 200 ]
  [ "$(jq -r '"\(.commit)|\(.servers | length)|\(.conf | endswith("config/vibe"))"' <<<"${lines[0]}")" = "|0|true" ]
  run req GET /queue/api/state
  [ "${lines[1]}" = 403 ]
}

@test "POST seen: epoch s now in the last-visit file, outside web/; state's last_visit reads it; a GET or a foreign Origin writes nothing" {
  local t
  run req GET /queue/api/seen -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 404 ]
  run act seen '{}' -H 'Origin: https://evil.example'
  [ ! -e "$Q/last-visit" ]
  t="$(date +%s)"
  run act seen '{}'
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/last-visit")" -ge "$t" ]
  [ "$(cat "$Q/last-visit")" -le "$(date +%s)" ]
  [ "$(get /queue/api/state | sed '$d' | jq -r .last_visit)" = "$(cat "$Q/last-visit")" ]
  [ ! -e "$Q/web/last-visit" ]
  [ ! -e "$Q/actions.log" ]
}

@test "route merge: gh pr merge of a done queue job's PR with --merge --delete-branch; another URL is 400, a foreign or blocked PR 403" {
  qjob "$ID" "done"
  echo https://github.com/o/p/pull/12 >"$Q/queue/$ID/pr"
  run act merge '{"pr": "https://github.com/o/p/pull/12"}'
  [ "${lines[1]}" = 200 ]
  grep -qx 'pr merge https://github.com/o/p/pull/12 --merge --delete-branch' "$STUBS/gh.log"
  for pr in 'https://example.com/o/p/pull/1' 'https://github.com/o/p/pull/1 --admin' '--admin' 'https://github.com/o/../pull/1x'; do
    run act merge "{\"pr\": \"$pr\"}"
    [ "${lines[1]}" = 400 ]
  done
  run act merge '{"pr": "https://github.com/o/other/pull/7"}'
  [ "${lines[1]}" = 403 ]
  echo failed >"$Q/queue/$ID/status"
  run act merge '{"pr": "https://github.com/o/p/pull/12"}'
  [ "${lines[1]}" = 403 ]
  [ "$(wc -l <"$STUBS/gh.log" | tr -d ' ')" = 1 ]
}

@test "GET job/<id>/log/stream: a log whose last 64 KB are one cut line streams the lines after it and ends" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  head -c 70000 /dev/zero | tr '\0' x >"$d/log"
  (sleep 1.5 && printf 'xx\nafter the cut\n' >>"$d/log" && sleep 1 && echo "done" >"$d/status") &
  run curl -s --max-time 10 -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/queue/api/job/$ID/log/stream"
  [ "$(grep '^data: "' <<<"$output")" = 'data: "after the cut"' ]
  [[ "$output" == *$'event: end\n'* ]] || false
}

@test "GET job/<id>/log/stream: SSE of the agent texts and tool calls, the last 30 first; new lines follow; it ends after the job stops; a link is 404" {
  local d="$Q/queue/$ID" i
  qjob "$ID" running
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  TZ=UTC web_start
  run get "/queue/api/job/$ID/log/stream"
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
  run curl -s --max-time 10 -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/queue/api/job/$ID/log/stream"
  [ "$(grep -c '^data: "' <<<"$output")" = 31 ]
  [ "$(grep '^data: "' <<<"$output" | sed -n '1p;28,31p' | paste -sd'|' -)" = 'data: "09:05 Text 13 more"|data: "09:05 Text 40 more"|data: "09:08 Edit: Fix the gate"|data: "plain line"|data: "09:09 Late"' ]
  [[ "$output" == *$'event: end\n'* ]] || false
  mv "$d/log" "$d/log.real" && ln -s "$d/log.real" "$d/log"
  run get "/queue/api/job/$ID/log/stream"
  [ "${lines[1]}" = 404 ]
}
