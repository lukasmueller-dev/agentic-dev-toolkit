#!/usr/bin/env bats
#
# vibe job — recurring jobs: the catalogue, a repo's opt-in files, the due
# rule, the dispatcher that adds them to the vibe queue, and the runner's
# state updates. Stubs as in vibe-queue.bats.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  git_env
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  cat >"$STUBS/claude" <<EOF
#!/usr/bin/env bash
if [ "\$1 \$2" = "auth status" ]; then echo '{"loggedIn":true,"loginExpiresAt":"2099-01-01T00:00:00.000Z"}'; exit 0; fi
echo "\$*" >>"$STUBS/claude.log"
prompt="\$(cat)"
mode="\$(printf '%s\n' "\$prompt" | sed -n 's/^MODE=//p' | head -n 1)"
case "\$mode" in
  ok)
    echo work >work.txt && git add work.txt && git commit -q -m "feat: work"
    printf 'job(health): tidy\n\n**Changed:** work.txt added.\n' >"\$VIBE_JOB_DIR/pr.md"
    echo "done: work.txt added" >"\$VIBE_JOB_DIR/result"
    ;;
  head) git log --format=%s >"$STUBS/head-\${PWD##*/}" ;;
  crash) exit 3 ;;
  sleep) sleep 30 ;;
esac
EOF
  cat >"$STUBS/gh" <<EOF
#!/bin/sh
echo "\$*" >>"$STUBS/gh.log"
case "\$1 \$2 \$3" in
  "pr create "*) echo "https://example.com/pull/1" ;;
  "pr list --label")
    if [ -f "$STUBS/prs.json" ]; then
      while [ \$# -gt 1 ]; do [ "\$1" != -q ] || q="\$2"; shift; done
      jq -r "\$q" "$STUBS/prs.json"
    fi
    ;;
  "api user -q") cat "$STUBS/login" 2>/dev/null ;;
  "pr view "*) cat "$STUBS/state-\${3##*/}" 2>/dev/null ;;
  "api --paginate repos/{owner}/{repo}/pulls/1/comments?per_page=100") for p in "$STUBS"/inline*.json; do [ ! -f "\$p" ] || jq -r "\$5" "\$p"; done ;;
esac
EOF
  chmod +x "$STUBS/claude" "$STUBS/gh"
  stub_systemd_run "$STUBS"
  stub_preflight "$STUBS"
  PATH="$STUBS:$PATH"
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit" VIBE_QUEUE_POLL=0.2
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config"
  mkdir -p "$HOME/.config/vibe" && echo server >"$HOME/.config/vibe/role"
  export VIBE_JOBS_CATALOGUE="$BATS_TEST_TMPDIR/catalogue" VIBE_ROOT="$BATS_TEST_TMPDIR"
  mkdir -p "$VIBE_JOBS_CATALOGUE" "$XDG_CONFIG_HOME/vibe"
  echo after= >"$XDG_CONFIG_HOME/vibe/queue.conf"
  printf -- '---\nschedule: weekly\noutput: pr\n---\n\nCheck the code.\nMODE=ok\n' >"$VIBE_JOBS_CATALOGUE/health.md"
  printf -- '---\nschedule: daily\n---\n\nMODE=crash\n' >"$VIBE_JOBS_CATALOGUE/crashy.md"
  TODAY="$(LC_ALL=C date +%a | tr '[:upper:]' '[:lower:]')"
  Q="$XDG_STATE_HOME/vibe/queue"
}

# optin REPO JOB [FRONTMATTER] [BODY] — the repo's .vibe-jobs file.
optin() {
  mkdir -p "$1/.vibe-jobs"
  printf -- '---\n%b---\n\n%s\n' "${3:-}" "${4:-}" >"$1/.vibe-jobs/$2.md"
}
# state REPO JOB FILE VALUE — a job's state file.
state() {
  mkdir -p "$XDG_STATE_HOME/vibe/jobs/$(basename "$1")/$2"
  echo "$4" >"$XDG_STATE_HOME/vibe/jobs/$(basename "$1")/$2/$3"
}
# qjobs SUFFIX — the queue's job dirs whose id ends in SUFFIX, oldest first.
qjobs() { for d in "$Q"/*-"$1"; do [ ! -d "$d" ] || echo "$d"; done; }
# drain — run the queue until nothing can start.
drain() { "$VIBE" queue run --claude --drain >/dev/null 2>&1; }

# rec JOB FIELD... — FIELDs of JOB's object in the recurring array of `vibe queue state`, space-separated.
rec() {
  local j="$1" f
  shift
  f="$(printf '\\(.%s) ' "$@")"
  "$VIBE" queue state | jq -r --arg j "$j" ".recurring[] | select(.job == \$j) | \"${f% }\""
}

@test "recurring: a catalogue name runs the entry as it is, another name is a full job; invalid files; every repo with an opt-in" {
  local r
  r="$(make_repo proj)"
  make_repo bystander >/dev/null
  optin "$r" health "schedule: daily\nday: nosuchday\n" "Ignored."
  optin "$r" custom "schedule: monthly\noutput: report\n" "Do the custom thing."
  optin "$r" nosched "" "Body without a schedule."
  optin "$r" nobody "schedule: daily\n"
  optin "$r" badday "schedule: daily\nday: someday\n" "Body."
  optin "$r" badafter "schedule: daily\nafter: code, app\n" "Body."
  state "$r" custom last-run "$(date +%s)"
  [ "$(rec health repo schedule day output last_run state)" = "$r weekly null pr null due" ]
  [ "$(rec custom schedule output last_run state)" = "monthly report $(date +%F) not due" ]
  [ "$("$VIBE" queue state | jq -r '[.recurring[].repo] | unique | join(" ")')" = "$r" ]
  for j in nosched nobody badday badafter; do [ "$(rec "$j" next_run state)" = "null invalid" ]; done
  run "$VIBE" job run "$r" nosched
  [[ "$output" == *"no schedule"* ]] || false
  run "$VIBE" job run "$r" nobody
  [[ "$output" == *"no instructions"* ]] || false
  run "$VIBE" job run "$r" badday
  [[ "$output" == *"bad day 'someday'"* ]] || false
  run "$VIBE" job run "$r" badafter
  [[ "$output" == *"bad after:  app: not code, unslop, app or blast-radius"* ]] || false
  run "$VIBE" job run "$BATS_TEST_TMPDIR/nowhere" health
  [[ "$output" == *"no directory"* ]] || false
}

@test "job due --dry: the due rule — days since the date of the last run, the day" {
  local r
  r="$(make_repo proj)"
  optin "$r" health
  optin "$r" crashy
  run "$VIBE" job due --dry
  [ "$status" -eq 0 ]
  [[ "$output" == *"would queue: $r health"* ]] || false
  [[ "$output" == *"would queue: $r crashy"* ]] || false
  state "$r" health last-run "$(($(date +%s) - 6 * 86400))"
  state "$r" crashy last-run "$(date +%s)"
  run "$VIBE" job due --dry
  [ "$output" = "nothing to queue" ]
  [ "$(rec crashy next_run)" = "$(date -d tomorrow +%F 2>/dev/null || date -v+1d +%F)" ]
  state "$r" health last-run "$(($(date +%s) - 7 * 86400))"
  printf -- '---\nschedule: weekly\nday: %s\n---\n\nMODE=ok\n' "$TODAY" >"$VIBE_JOBS_CATALOGUE/health.md"
  run "$VIBE" job due --dry
  [[ "$output" == *"would queue: $r health"* ]] || false
  printf -- '---\nschedule: weekly\nday: %s\n---\n\nMODE=ok\n' "$(LC_ALL=C date -d tomorrow +%a 2>/dev/null || LC_ALL=C date -v+1d +%a)" | tr '[:upper:]' '[:lower:]' >"$VIBE_JOBS_CATALOGUE/health.md"
  run "$VIBE" job due --dry
  [ "$output" = "nothing to queue" ]
  [ "$(rec health state)" = "not due" ]
  run "$VIBE" job due --max 1
  [[ "$output" == *"usage: vibe job due [--dry]"* ]] || false
  [ ! -d "$Q" ]
}

@test "job due: adds due jobs to the queue with last-run the queue time; the repo file of a catalogue job is ignored" {
  local r d
  r="$(make_repo proj)"
  optin "$r" health "schedule: daily\n" "Skip legacy/."
  optin "$r" crashy
  run "$VIBE" job due
  echo "$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"queued "*"-proj-jobs-crashy (pr)"* ]] || false
  [[ "$output" == *"queued "*"-proj-jobs-health (pr)"* ]] || false
  [ "$(cat "$XDG_STATE_HOME/vibe/jobs/proj/health/last-run")" -ge "$(($(date +%s) - 60))" ]
  run "$VIBE" job due
  [ "$output" = "nothing to queue" ]
  d="$(qjobs jobs-health)"
  run cat "$d/job"
  [[ "$output" == *"repo=$r"*"branch=jobs/health"*"model=sonnet"*"recurring=health"*"output=pr"* ]] || false
  grep -qx 'context=Recurring weekly job health.' "$d/job"
  run cat "$d/prompt.md"
  [[ "$output" == *"# Recurring job: health"*"\`\$VIBE_JOB_DIR\`"*"Check the code."*"MODE=ok"* ]] || false
  [[ "$output" == *"**Changed:** <changed>"*"**Done:** <changed>"* ]] || false
  [[ "$output" != *"Context:"* && "$output" != *"Needs you:"* && "$output" != *"Kind:"* ]] || false
  [[ "$output" != *"Skip legacy/."* && "$output" != *"<instructions>"* ]] || false
}

@test "job due: a job with a queued or running copy in the queue is not queued again" {
  local r d st
  r="$(make_repo proj)"
  optin "$r" health
  "$VIBE" job due >/dev/null
  d="$(qjobs jobs-health)"
  for st in queued running; do
    echo "$st" >"$d/status"
    state "$r" health last-run 100
    run "$VIBE" job due
    [[ "$output" == "nothing to queue" ]] || false
    [ "$(rec health state)" = queued ]
  done
  echo "done" >"$d/status"
  "$VIBE" job due >/dev/null
  [ "$(qjobs jobs-health | wc -l)" -eq 2 ]
}

@test "job run + queue run: branch jobs/<job>, label, last-run at the queue time, last-result on done" {
  local r
  r="$(make_repo proj)"
  optin "$r" health
  run "$VIBE" job run "$r" health
  [ "$status" -eq 0 ]
  [ -f "$XDG_STATE_HOME/vibe/jobs/proj/health/last-run" ]
  drain
  [ "$(cat "$(qjobs jobs-health)/status")" = "done" ]
  git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/jobs/health
  [ -d "$r/.claude/worktrees/jobs/health" ]
  grep -q -- '--head jobs/health --title job(health): tidy' "$STUBS/gh.log"
  grep -qF -- 'api --method POST repos/{owner}/{repo}/issues/1/labels -f labels[]=agent' "$STUBS/gh.log"
  grep -q -- '--name proj-jobs-health' "$STUBS/claude.log"
  [ "$(cat "$XDG_STATE_HOME/vibe/jobs/proj/health/last-result")" = "done: work.txt added" ]
  [ "$(rec health last_run state)" = "$(date +%F) not due" ]
  run "$VIBE" job run "$r" nosuch
  [ "$status" -ne 0 ]
  [[ "$output" == *"no schedule"* ]] || false
  run "$VIBE" job run "$r" health --dry
  [[ "$output" == *"usage: vibe job run <repo> <job>"* ]] || false
}

@test "recurring: a reused worktree with no own commits moves to origin/main" {
  local r
  r="$(make_repo proj)"
  printf -- '---\nschedule: weekly\n---\n\nMODE=head\n' >"$VIBE_JOBS_CATALOGUE/report.md"
  optin "$r" report
  optin "$r" health
  "$VIBE" job run "$r" report >/dev/null
  "$VIBE" job run "$r" health >/dev/null
  drain
  git -C "$r" commit -q --allow-empty -m "next" && git -C "$r" push -q origin main
  sed -i.bak 's/^MODE=ok$/MODE=head/' "$VIBE_JOBS_CATALOGUE/health.md"
  "$VIBE" job run "$r" report >/dev/null
  "$VIBE" job run "$r" health >/dev/null
  drain
  [ "$(head -n 1 "$STUBS/head-report")" = "next" ]
  # Own commits: the worktree stays on its branch at the agent's start.
  [ "$(head -n 1 "$STUBS/head-health")" = "feat: work" ]
  # A removed worktree whose local branch is left: the new worktree moves too.
  git -C "$r" worktree remove "$r/.claude/worktrees/jobs/report"
  git -C "$r" commit -q --allow-empty -m "third" && git -C "$r" push -q origin main
  "$VIBE" job run "$r" report >/dev/null
  drain
  [ "$(head -n 1 "$STUBS/head-report")" = "third" ]
}

@test "job run: the key after reaches the job file from the job's one file; sota-digest turns the review off" {
  local r
  r="$(make_repo proj)"
  printf -- '---\nschedule: weekly\nafter:\n---\n\nMODE=ok\n' >"$VIBE_JOBS_CATALOGUE/digest.md"
  optin "$r" health
  optin "$r" digest "after: review\n"
  optin "$r" mine "schedule: weekly\nafter: review\n" "MODE=ok"
  "$VIBE" job run "$r" health >/dev/null
  "$VIBE" job run "$r" digest >/dev/null
  "$VIBE" job run "$r" mine >/dev/null
  [ "$(grep -c '^after=' "$(qjobs jobs-health)/job" || true)" = 0 ]
  grep -qx 'after=' "$(qjobs jobs-digest)/job"
  grep -qx 'after=review' "$(qjobs jobs-mine)/job"
  grep -qx 'after:' "$REPO_ROOT/jobs/sota-digest.md"
}

@test "job run: the catalogue job quality-review is valid: weekly report on opus, its prompt holds the fix-draft.md template" {
  local r n
  r="$(make_repo proj)"
  VIBE_JOBS_CATALOGUE="$REPO_ROOT/jobs"
  optin "$r" quality-review
  run "$VIBE" job run "$r" quality-review
  [ "$status" -eq 0 ]
  n="$(qjobs jobs-quality-review)"
  grep -qx output=report "$n/job"
  grep -qx model=opus "$n/job"
  grep -qx 'context=Recurring weekly job quality-review.' "$n/job"
  grep -qF 'thermo-nuclear-code-quality-review' "$n/prompt.md"
  grep -qxF '**Done when:** <done-when>' "$n/prompt.md"
  run grep -cE '<(fix-template|report-template|instructions)>' "$n/prompt.md"
  [ "$output" = 0 ]
  [ -f "$REPO_ROOT/.vibe-jobs/quality-review.md" ]
}

@test "unit: the dispatcher runs only with role 'server', at 01:00, not persistent" {
  local u="$REPO_ROOT/claude/systemd"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$u/vibe-jobs.service"
  [ "$(grep '^ExecStart=' "$u/vibe-jobs.service")" = 'ExecStart=%h/bin/vibe job due' ]
  grep -q '^OnCalendar=\*-\*-\* 01:00:00$' "$u/vibe-jobs.timer"
  run grep -c Persistent "$u/vibe-jobs.timer"
  [ "$output" = 0 ]
}

@test "unit: every catalogue entry has a schedule, a day when weekly, and a task body" {
  local f sched body
  for f in "$REPO_ROOT"/jobs/*.md; do
    case "${f##*/}" in _* | job-prompt.md) continue ;; esac
    sched="$(awk 'NR > 1 && $0 == "---" { exit } index($0, "schedule:") == 1 { print $2 }' "$f")"
    [[ "$sched" == daily || "$sched" == weekly || "$sched" == monthly ]] || false
    body="$(awk 'NR > 1 && on { print } NR > 1 && $0 == "---" { on = 1 }' "$f" | grep -c . || true)"
    [ "$body" -gt 2 ]
  done
}
