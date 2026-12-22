#!/usr/bin/env bats
#
# vibe queue — the queue in throwaway repos; the stubs and the setup: tests/queue.bash.

load helper
load queue

setup() { queue_setup; }

# mkwt REPO BRANCH — REPO/.claude/worktrees/BRANCH on a new BRANCH off origin/main, as the runner makes it.
mkwt() { git -C "$1" worktree add -q --no-track -b "$2" "$1/.claude/worktrees/$2" origin/main >/dev/null 2>&1; }
@test "run: a bin/vibe edited in place while the runner runs does not change its exit status" {
  local r tk="$BATS_TEST_TMPDIR/toolkit" pid
  r="$(make_repo proj)"
  mkdir "$tk" && cp -R "$REPO_ROOT/bin" "$REPO_ROOT/skills" "$REPO_ROOT/claude" "$REPO_ROOT/templates" "$tk"
  mkjob 01-a "$r" task-a seq
  "$tk/bin/vibe" queue run --claude --drain >"$BATS_TEST_TMPDIR/run.out" 2>&1 &
  pid=$!
  for _ in $(seq 1 100); do
    [ ! -s "$Q/01-a/pid" ] || break
    sleep 0.1
  done
  [ -s "$Q/01-a/pid" ]
  { head -n 1 "$tk/bin/vibe" && echo '# a line the running vibe never reads, long enough to move its end offset' && tail -n +2 "$tk/bin/vibe"; } >"$BATS_TEST_TMPDIR/vibe.new"
  cat "$BATS_TEST_TMPDIR/vibe.new" >"$tk/bin/vibe"
  wait "$pid" || { cat "$BATS_TEST_TMPDIR/run.out" && false; }
  [ "$(cat "$Q/01-a/status")" = "done" ]
}

@test "run: jobs in id order, commits pushed, draft PR from pr.md" {
  local r
  r="$(make_repo proj)"
  run_max 1
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(sed -n 1p "$STUBS/claude.log" | grep -c proj-task-a)" = 1 ]
  git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
  git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-b
  [ "$(cat "$Q/01-a/pr")" = "https://example.com/pull/1" ]
  grep -q -- 'pr create --draft --base main --head task-a --title feat: queue work' "$STUBS/gh.log"
  grep -q '^\*\*Changed:\*\* work.txt added.' "$Q/01-a/pr-body.md"
  grep -qF -- 'api --method POST repos/{owner}/{repo}/issues/1/labels -f labels[]=agent' "$STUBS/gh.log"
  [ "$(cat "$Q/01-a/note")" = "done: work.txt added" ]
}

@test "publish: the PR body holds Changed, then Why (context=) and Trust; the job line goes last" {
  local r
  r="$(make_repo proj)"
  run_max 1
  mkjob 01-a "$r" task-a ok "context=The repo lacks work.txt." check=true merge=manual
  drain
  [ "$status" -eq 0 ]
  [ "$(grep -A2 '^\*\*Changed:\*\*' "$Q/01-a/pr-body.md")" = "$(printf '%s\n' '**Changed:** work.txt added.' '**Why:** The repo lacks work.txt.' '**Trust:** check pass · blocks: manual')" ]
  [ "$(tail -n 2 "$Q/01-a/pr-body.md" | head -n 1)" = "_agent job 01-a: done: work.txt added_" ]
}

@test "run: the agent is headless, sandboxed by the job settings, named <repo>-<branch>" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  grep -q -- '-p --model sonnet --name proj-task-a' "$STUBS/claude.log"
  grep -q -- '--permission-prompts none' "$STUBS/claude.log"
  grep -q -- "--settings $REPO_ROOT/claude/vibe-job-settings.json" "$STUBS/claude.log"
}

@test "run: both runners pass --add-dir \"\$VIBE_JOB_DIR\"; the job settings fence the file tools" {
  local r wt
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  grep -q -- "--add-dir $Q/01-a/agent " "$STUBS/claude.log"
  wt="$(cat "$Q/01-a/worktree")"
  : >"$STUBS/claude.log"
  VIBE_JOB_DIR="$Q/01-a-review1" run bash "$REPO_ROOT/claude/vibe-review.sh" "$wt" proj-task-a-review1 sonnet high main
  [ "$status" -eq 0 ]
  grep -q -- "--add-dir $Q/01-a-review1 " "$STUBS/claude.log"
  echo MODE=silent >"$BATS_TEST_TMPDIR/prompt.md"
  run env -u VIBE_JOB_DIR bash "$REPO_ROOT/claude/vibe-job.sh" "$wt" proj-task-a sonnet "$BATS_TEST_TMPDIR/prompt.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"VIBE_JOB_DIR"* ]] || false
  jq -e '.permissions.blockWritesOutsideWorkingDirectories == true' "$REPO_ROOT/claude/vibe-job-settings.json"
}

@test "run: effort= in the job file reaches the agent as --effort" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok effort=xhigh
  drain
  [ "$status" -eq 0 ]
  grep -q -- '-p --model sonnet --effort xhigh --name proj-task-a' "$STUBS/claude.log"
}

@test "session: the runner keeps the init event's session id; vibe-job.sh resumes a given one" {
  local r wt
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$(cat "$Q/01-a/session")" = sess-01-a ]
  wt="$(cat "$Q/01-a/worktree")"
  echo MODE=silent >"$BATS_TEST_TMPDIR/prompt.md"
  VIBE_JOB_DIR="$Q/01-a" run bash "$REPO_ROOT/claude/vibe-job.sh" "$wt" proj-task-a sonnet "$BATS_TEST_TMPDIR/prompt.md" "" "$(cat "$Q/01-a/session")"
  [ "$status" -eq 0 ]
  [ "$(tail -n 1 "$STUBS/claude.log" | grep -c -- '-p --model sonnet --resume sess-01-a --name proj-task-a')" = 1 ]
  [ "$(grep -c -- '--resume' "$STUBS/claude.log")" = 1 ]
}

@test "session: a log without an init event leaves no session file" {
  local r
  r="$(make_repo proj)"
  touch "$STUBS/no-init"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ ! -e "$Q/01-a/session" ]
}

@test "run: an empty read-only .git/config.lock does not stop a job from starting" {
  local r
  r="$(make_repo proj)"
  git -C "$r" push -q origin main:refs/heads/task-a
  : >"$r/.git/config.lock" && chmod 444 "$r/.git/config.lock"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(git -C "$r" config branch.task-a.remote)" = origin ]
  [ ! -e "$r/.git/config.lock" ]
}

@test "run: a config.lock the job's own sandbox leaves does not stop the push -u" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a lock
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(git -C "$r" config branch.task-a.remote)" = origin ]
  [ ! -e "$r/.git/config.lock" ]
}

@test "run: a relative core.hooksPath runs no hook of the job's tree on the runner's push" {
  local r m="$BATS_TEST_TMPDIR/hooked"
  r="$(make_repo proj)"
  hook_files "$r" "$m" pre-push
  git -C "$r" config core.hooksPath .githooks
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ -n "$(git -C "$r" ls-remote origin refs/heads/task-a)" ]
  [ ! -e "$m" ]
}

@test "run: a branch pushed from another machine is adopted with its commits, not shadowed by a fresh branch" {
  local r o w
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c feat
  git -C "$o" commit -q --allow-empty -m "work elsewhere"
  git -C "$o" push -q -u origin feat
  mkjob 01-a "$r" feat ok
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  w="$r/.claude/worktrees/feat"
  git -C "$w" merge-base --is-ancestor "$(git -C "$o" rev-parse HEAD)" HEAD
}

@test "run: a clean worktree behind its upstream is fast-forwarded before the job" {
  local r o w
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c feat
  git -C "$o" push -q -u origin feat
  git -C "$r" fetch -q origin
  git -C "$r" worktree add -q --track -b feat "$r/.claude/worktrees/feat" origin/feat
  git -C "$o" commit -q --allow-empty -m "later work elsewhere"
  git -C "$o" push -q origin feat
  mkjob 01-a "$r" feat ok
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  w="$r/.claude/worktrees/feat"
  git -C "$w" merge-base --is-ancestor "$(git -C "$o" rev-parse HEAD)" HEAD
}

@test "run: the runner does not push a job that adds an LFS-tracked file, with hooks off" {
  local r lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  echo '*.txt filter=lfs diff=lfs merge=lfs -text' >"$r/.gitattributes"
  git -C "$r" add .gitattributes && git -C "$r" commit -q -m "chore: lfs" && git -C "$r" push -q origin main
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  mkjob 01-a "$r" task-a ok
  PATH="$lfs:$PATH" drain
  [ "$(cat "$Q/01-a/pr")" = "push failed (git-lfs: push by hand)" ]
  [ -z "$(git -C "$r" ls-remote origin refs/heads/task-a)" ]
}

@test "run: the runner pushes a job in a git-lfs repo when no changed path is LFS-tracked" {
  local r lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  echo '*.bin filter=lfs diff=lfs merge=lfs -text' >"$r/.gitattributes"
  git -C "$r" add .gitattributes && git -C "$r" commit -q -m "chore: lfs" && git -C "$r" push -q origin main
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  mkjob 01-a "$r" task-a ok
  PATH="$lfs:$PATH" drain
  [ "$(cat "$Q/01-a/pr")" != "push failed (git-lfs: push by hand)" ]
  [ -n "$(git -C "$r" ls-remote origin refs/heads/task-a)" ]
}

@test "run: an LFS mapping only in .git/info/attributes also stops the runner's push" {
  local r lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  printf '*.txt filter=lfs diff=lfs merge=lfs -text\n' >>"$r/.git/info/attributes"
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  mkjob 01-a "$r" task-a ok
  PATH="$lfs:$PATH" drain
  [ "$(cat "$Q/01-a/pr")" = "push failed (git-lfs: push by hand)" ]
  [ -z "$(git -C "$r" ls-remote origin refs/heads/task-a)" ]
}

@test "run: a config.lock with content, or a writable one, stays" {
  local r
  r="$(make_repo proj)"
  git -C "$r" push -q origin main:refs/heads/task-a main:refs/heads/task-b
  echo pid >"$r/.git/config.lock" && chmod 444 "$r/.git/config.lock"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$(cat "$r/.git/config.lock")" = pid ]
  [ "$(cat "$Q/01-a/status")" != "done" ]
  rm -f "$r/.git/config.lock" && : >"$r/.git/config.lock"
  mkjob 02-b "$r" task-b ok
  drain
  [ -e "$r/.git/config.lock" ]
  [ "$(cat "$Q/02-b/status")" != "done" ]
}

@test "run: no pr.md titles the PR from the result; an open PR gets its body replaced" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a nopr
  drain
  grep -q -- '--title agent(task-a): work.txt added, no pr.md --body-file' "$STUBS/gh.log"
  touch "$STUBS/pr-exists"
  mkjob 02-b "$r" task-b ok
  drain
  [ "$(cat "$Q/02-b/pr")" = "https://example.com/pull/9" ]
  grep -qF -- "api --method PATCH repos/{owner}/{repo}/pulls/9 -F body=@$Q/02-b/pr-body.md" "$STUBS/gh.log"
  run grep -c -- 'pr create --draft --base main --head task-b' "$STUBS/gh.log"
  [ "$output" = 0 ]
}

@test "run: a relative core.hooksPath runs no post-checkout hook when a job resumes a branch whose worktree is gone" {
  local r m="$BATS_TEST_TMPDIR/hooked"
  r="$(make_repo proj)"
  hook_files "$r" "$m" post-checkout
  git -C "$r" push -q origin main:refs/heads/task-a
  git -C "$r" branch task-b main
  git -C "$r" config core.hooksPath .githooks
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ ! -e "$m" ]
}

@test "run: blocked without commits pushes nothing; crash and silence fail" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a blocked
  mkjob 02-b "$r" task-b crash
  mkjob 03-c "$r" task-c silent
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = blocked ]
  [ "$(cat "$Q/01-a/note")" = "blocked: needs a decision" ]
  [ ! -e "$Q/01-a/pr" ]
  run git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
  [ "$status" -ne 0 ]
  [ "$(cat "$Q/02-b/status")" = failed ]
  [[ "$(cat "$Q/02-b/note")" == "agent exit 3: "* ]] || false
  [ "$(cat "$Q/03-c/status")" = failed ]
  [ "$(cat "$Q/03-c/note")" = "no result line" ]
}

@test "hang guard: an agent with no output for VIBE_HANG s is killed; its commits pushed, a draft PR, failed" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a hang
  VIBE_HANG=1 timeout 60 "$VIBE" queue run --claude --drain >/dev/null 2>&1
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "no output for 1 s" ]
  [ -e "$Q/01-a/hung" ]
  [ ! -e "$Q/01-a/agent-pid" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:work.txt)" = work ]
  grep -q '^pr create --draft' "$STUBS/gh.log"
}

@test "check: a red check= gets one repair session, then the job fails pushed with a draft PR" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok 'check=test -f fixed.txt'
  # The queue page's steps, as they are while the repair session runs.
  cat >"$STUBS/claude.more" <<EOF
[ "\$mode" != repair ] || "$VIBE" queue state | jq -r '.jobs[0].steps | map("\(.name) \(.state)") | join(",")' >"$STUBS/during-repair"
EOF
  drain
  [ "$(cat "$STUBS/during-repair")" = "agent running,check failed,pr todo" ]
  [ ! -e "$Q/01-a/repairing" ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "check failed after repair: test -f fixed.txt" ]
  [ "$(cat "$Q/01-a/check")" = 1 ]
  [ "$(grep -c -- '--resume sess-01-a ' "$STUBS/claude.log")" = 1 ]
  grep -q "The runner's check failed on your commits: test -f fixed.txt" "$Q/01-a/repair.md"
  grep -q '^pr create --draft' "$STUBS/gh.log"
  grep -q '^\*\*Check:\*\* exit 1$' "$Q/01-a/pr-body.md"
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:work.txt)" = work ]
  # With a review due, a red first check writes the -agent files, still shows in the PR body, and starts no review.
  mkjob 02-b "$r" task-b ok after=unslop 'check=test -f fixed.txt'
  drain
  [ "$(cat "$Q/02-b/status")" = failed ]
  [ "$(cat "$Q/02-b/check-agent")" = 1 ]
  [ ! -e "$Q/02-b/check" ]
  [ ! -e "$Q/02-b-review1" ]
  grep -q '^\*\*Check:\*\* exit 1$' "$Q/02-b/pr-body.md"
  grep -q '^\*\*Trust:\*\* check exit 1 after a repair · ' "$Q/02-b/pr-body.md"
}

@test "check: a red gate or check= that the repair session fixes ends done; a green one needs no repair" {
  local r
  r="$(make_repo proj)"
  touch "$STUBS/repair-fix"
  mkjob 01-a "$r" task-a ok 'check=test -f fixed.txt'
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/01-a/check")" = 0 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:fixed.txt)" = fixed ]
  mkdir -p "$r/.vibe-jobs" && echo 'test -f fixed.txt' >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  mkjob 02-b "$r" task-b ok 'check=test -f work.txt'
  drain
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(cat "$Q/02-b/gate")" = 0 ]
  [ "$(head -n 1 "$Q/02-b/gate.log")" = '$ test -f fixed.txt' ]
  grep -q "The runner's check failed on your commits: .vibe-jobs/gate" "$Q/02-b/repair.md"
  rm "$STUBS/repair-fix"
  mkjob 03-c "$r" task-c ok 'check=test -f work.txt'
  echo 'true' >"$r/.vibe-jobs/gate"
  git -C "$r" commit -q -am "chore: green gate" && git -C "$r" push -q origin main
  drain
  [ "$(cat "$Q/03-c/status")" = "done" ]
  [ ! -e "$Q/03-c/repair.md" ]
  # A rerun with no gate result (origin no longer has the gate, or the fetch failed) keeps no log of the red run.
  echo 'exit 1' >"$r/.vibe-jobs/gate"
  git -C "$r" commit -q -am "chore: red gate" && git -C "$r" push -q origin main
  cat >"$STUBS/claude.more" <<EOF
[ "\$mode" != repair ] || { git -C "$r" rm -q .vibe-jobs/gate && git -C "$r" commit -q -m "chore: no gate" && git -C "$r" push -q origin main; }
EOF
  mkjob 04-d "$r" task-d ok after=unslop 'check=test -f work.txt'
  drain
  [ "$(cat "$Q/04-d/status")" = "done" ]
  [ ! -e "$Q/04-d/gate-agent.log" ]
  [ "$("$VIBE" queue state | jq -r '.jobs[] | select(.id == "04-d") | .steps[] | select(.name == "first-checks") | .state')" = "done" ]
}

@test "check: during the fetch of the run after a repair, the agent stays done and the first checks run" {
  local r git
  r="$(make_repo proj)"
  git="$(command -v git)"
  # A git that records the queue page's steps at that fetch.
  cat >"$STUBS/git" <<EOF
#!/usr/bin/env bash
if [[ " \$* " == *" fetch "* && -e "$Q/01-a/check-repair" && ! -e "$Q/01-a/repairing" && ! -e "$STUBS/during-fetch" ]]; then
  "$VIBE" queue state | jq -r '.jobs[0].steps[:2] | map("\(.name) \(.state)") | join(",")' >"$STUBS/during-fetch"
fi
exec "$git" "\$@"
EOF
  chmod +x "$STUBS/git"
  touch "$STUBS/repair-fix"
  mkjob 01-a "$r" task-a ok after=unslop 'check=test -f fixed.txt'
  drain
  [ "$(cat "$STUBS/during-fetch")" = "agent done,first-checks running" ]
}

@test "check: a red gate on a report job or a job with no commits is a note, no repair" {
  local r
  r="$(make_repo proj)"
  mkdir -p "$r/.vibe-jobs" && echo 'exit 4' >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  mkjob 01-a "$r" task-a ok output=report 'check=false'
  mkjob 02-b "$r" task-b seq 'check=false'
  drain
  for d in 01-a 02-b; do
    [ "$(cat "$Q/$d/status")" = "done" ]
    [ ! -e "$Q/$d/repair.md" ]
  done
  [ "$(cat "$Q/01-a/gate")" = 4 ]
}

@test "archive: the runner archives a settled job whose PR merged or closed, its review rounds too; state shows merged" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  mkjob 01-a "$r" task-a ok after=review
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-1.json"
  mkjob 02-b "$r" task-b ok
  mkjob 03-c "$r" task-c ok
  drain
  echo https://example.com/pull/2 >"$Q/02-b/pr"
  echo https://example.com/pull/3 >"$Q/03-c/pr"
  printf 'https://example.com/pull/1\tmerged\t1797000000\nhttps://example.com/pull/2\tclosed\t1797000001\n' >"$STUBS/pr-states"
  drain
  [ "$(grep -c -- 'pr list --state all --label agent' "$STUBS/gh.log")" = 1 ]
  [ -d "$a/01-a" ] && [ -d "$a/01-a-review1" ] && [ -d "$a/02-b" ] && [ -d "$Q/03-c" ]
  [ "$(cat "$a/01-a-review1/merged")" = 1797000000 ]
  [ "$(cat "$a/02-b/closed")" = 1797000001 ]
  "$VIBE" queue state >"$BATS_TEST_TMPDIR/s.json"
  [ "$(jq -r '.jobs[] | "\(.branch) \(.state) \(.merged_at)"' "$BATS_TEST_TMPDIR/s.json" | tr '\n' ,)" = "task-a merged 1797000000,task-b closed null,task-c done null," ]
}

# landed ID REPO BRANCH N [STATE] — a done job with PR N in its worktree REPO/.claude/worktrees/BRANCH: one commit,
# pushed and fast-forwarded onto origin/main as a merge does; pr_archive reads the PR as STATE (merged).
landed() {
  local id="$1" r="$2" b="$3" n="$4" w="$2/.claude/worktrees/$3"
  mkjob "$id" "$r" "$b" ok
  mkwt "$r" "$b"
  echo "$b" >"$w/$b.txt" && git -C "$w" add "$b.txt" && git -C "$w" commit -q -m "feat: $b"
  git -C "$w" push -q -u origin "$b" && git -C "$w" push -q origin "$b:main"
  echo "done" >"$Q/$id/status"
  date '+%F %T' >"$Q/$id/ended"
  echo "$w" >"$Q/$id/worktree"
  echo "https://example.com/pull/$n" >"$Q/$id/pr"
  printf 'https://example.com/pull/%s\t%s\t1797000000\n' "$n" "${5:-merged}" >>"$STUBS/pr-states"
}

@test "archive cleanup: a merged job loses its worktree and local branch" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  landed 01-a "$r" task-a 1
  drain
  [ "$status" -eq 0 ]
  [ -s "$a/01-a/merged" ]
  [ ! -e "$r/.claude/worktrees/task-a" ]
  [ -z "$(git -C "$r" for-each-ref refs/heads/task-a)" ]
  [[ "$output" == *"cleaned up task-a: removed worktree "*"; deleted branch task-a"* ]] || false
}

@test "archive cleanup: the merge pass deletes the local branch of the PR it merges when no worktree has it" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  landed 01-a "$r" task-a 1
  : >"$STUBS/pr-states"
  touch -t 200001010000 "$Q/01-a/ended"
  echo https://github.com/o/proj/pull/1 | tee "$Q/01-a/pr" >"$STUBS/ready-prs"
  git -C "$r" worktree remove "$r/.claude/worktrees/task-a"
  drain
  [ "$status" -eq 0 ]
  [ "$(merges)" = "pr merge 1 -R https://github.com/o/proj --merge --delete-branch" ]
  [ -s "$a/01-a/merged" ]
  [ -z "$(git -C "$r" for-each-ref refs/heads/task-a)" ]
}

@test "archive cleanup: a dirty or ignored worktree stays and its job is still archived" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  echo 'runs/' >>"$r/.git/info/exclude"
  landed 01-a "$r" task-a 1
  landed 02-b "$r" task-b 2
  echo half >"$r/.claude/worktrees/task-a/wip.txt"
  mkdir "$r/.claude/worktrees/task-b/runs" && echo weights >"$r/.claude/worktrees/task-b/runs/x.ckpt"
  drain
  [ "$status" -eq 0 ]
  [ -s "$a/01-a/merged" ] && [ -s "$a/02-b/merged" ]
  [ -f "$r/.claude/worktrees/task-a/wip.txt" ] && [ -f "$r/.claude/worktrees/task-b/runs/x.ckpt" ]
  git -C "$r" show-ref --verify --quiet refs/heads/task-a
  git -C "$r" show-ref --verify --quiet refs/heads/task-b
  [[ "$output" == *"kept the worktree of task-a: skip "*": dirty"* ]] || false
  [[ "$output" == *"kept the worktree of task-b: skip "*": ignored"* ]] || false
}

@test "archive cleanup: a branch that another job not settled uses keeps its worktree" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  landed 01-a "$r" task-a 1
  mkjob 02-a "$r" task-a ok
  echo staged >"$Q/02-a/status"
  drain
  [ "$status" -eq 0 ]
  [ -s "$a/01-a/merged" ]
  [ "$(cat "$Q/02-a/status")" = staged ]
  [ -d "$r/.claude/worktrees/task-a" ]
  git -C "$r" show-ref --verify --quiet refs/heads/task-a
  [[ "$output" == *"kept the worktree of task-a: job 02-a is not settled"* ]] || false
}

@test "archive cleanup: a closed job keeps its worktree and branch" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  landed 01-a "$r" task-a 1 closed
  drain
  [ "$status" -eq 0 ]
  [ -s "$a/01-a/closed" ]
  [ -d "$r/.claude/worktrees/task-a" ]
  git -C "$r" show-ref --verify --quiet refs/heads/task-a
}

@test "archive prune: the runner deletes a job dir archived over 30 days ago and each empty month dir but the current one" {
  local r a="$XDG_STATE_HOME/vibe/archive" m
  r="$(make_repo proj)"
  m="$a/$(date +%Y-%m)"
  mkdir -p "$a/2020-01/00-old/agent" "$a/2020-02/00-new" "$a/2020-03" "$m"
  echo x >"$a/2020-01/00-old/log"
  touch -t 202001010000 "$a/2020-01/00-old"
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$a/2020-01" ]
  [ -d "$a/2020-02/00-new" ]
  [ ! -e "$a/2020-03" ]
  [ -d "$m" ]
  # For an old job archived by hand, the 30 days start at the archive.
  mkjob 01-a "$r" task-a ok
  echo skipped >"$Q/01-a/status"
  touch -t 202001010000 "$Q/01-a"
  "$VIBE" queue archive 01-a
  drain
  [ -d "$m/01-a" ]
}

@test "memory: each agent runs in its own scope, capped at 100% ÷ the job cap; memory_max= overrides" {
  local r
  r="$(make_repo proj)"
  run_max 4
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [[ "$output" == *"memory cap per job: 25%"* ]] || false
  grep -q -- "^--user --scope --quiet --collect -p MemoryMax=25% -p MemorySwapMax=0 .*vibe-job.sh .*proj-task-a" "$STUBS/systemd-run.log"
  echo memory_max=6G >>"$CONF"
  mkjob 02-b "$r" task-b ok
  drain
  grep -q -- "-p MemoryMax=6G .*proj-task-b" "$STUBS/systemd-run.log"
}

@test "memory: a job killed for its memory ends alone as failed; the other job runs on" {
  local r
  r="$(make_repo proj)"
  run_max 2
  mkjob 01-a "$r" task-a oom
  mkjob 02-b "$r" task-b seq
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "agent killed (SIGKILL): past its memory cap (50%), or oomd" ]
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(cat "$STUBS/seq")" = "$(printf 'begin\nend')" ]
  [ "$(grep -c -- '--resume' "$STUBS/claude.log")" = 0 ]
}

@test "memory: without a systemd user manager the runner warns and runs jobs uncapped" {
  local r
  r="$(make_repo proj)"
  touch "$STUBS/no-systemd"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [[ "$output" == *"no systemd user manager — jobs run without a memory cap"* ]] || false
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ ! -e "$STUBS/systemd-run.log" ]
}

@test "run: skips a dirty worktree, fails a bad branch and a missing repo" {
  local r
  r="$(make_repo proj)"
  mkwt "$r" busy
  echo wip >"$r/.claude/worktrees/busy/wip.txt"
  mkjob 01-a "$r" busy ok
  mkjob 02-b "$r" main ok
  mkjob 03-c "$BATS_TEST_TMPDIR/nowhere" task-c ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = skipped ]
  [[ "$(cat "$Q/01-a/note")" == *"uncommitted changes"* ]] || false
  [ "$(cat "$Q/02-b/status")" = failed ]
  [ "$(cat "$Q/03-c/status")" = failed ]
  [ ! -e "$STUBS/claude.log" ]
}

# died_job ID REPO BRANCH — a job whose process died mid-run: running, a dead pid, a dirty worktree.
died_job() {
  mkjob "$1" "$2" "$3" ok
  mkwt "$2" "$3"
  echo half >"$2/.claude/worktrees/$3/wip.txt"
  echo "$2/.claude/worktrees/$3" >"$Q/$1/worktree"
  echo running >"$Q/$1/status"
  echo 999999 >"$Q/$1/pid"
}

@test "died: a job whose process died is queued again and runs in its own dirty worktree" {
  local r
  r="$(make_repo proj)"
  died_job 01-a "$r" task-a
  # The dead run's checks: the queue page reads a left-over log as a finished agent.
  touch "$Q/01-a/gate" "$Q/01-a/gate.log" "$Q/01-a/check" "$Q/01-a/check.log" "$Q/01-a/repairing"
  touch "$Q/01-a/gate-agent" "$Q/01-a/gate-agent.log" "$Q/01-a/check-agent" "$Q/01-a/check-agent.log" "$Q/01-a/check-repair"
  "$VIBE" queue pause >/dev/null
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ -z "$(find "$Q/01-a" -name 'gate*' -o -name 'check*' -o -name repairing)" ]
  "$VIBE" queue resume >/dev/null
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ -s "$Q/01-a/requeued" ]
  [ "$(grep -c proj-task-a "$STUBS/claude.log")" = 1 ]
  [ "$(cat "$r/.claude/worktrees/task-a/wip.txt")" = half ]
}

@test "died: a job that dies a second time ends as failed and does not run" {
  local r
  r="$(make_repo proj)"
  died_job 01-a "$r" task-a
  date '+%F %T' >"$Q/01-a/requeued"
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "job process died twice" ]
  [ ! -e "$STUBS/claude.log" ]
}

@test "gate: origin's default branch declares it; it runs in the worktree; red after the repair: failed, exit code in the PR body" {
  local r f
  r="$(make_repo proj)"
  mkdir -p "$r/.vibe-jobs"
  # shellcheck disable=SC2016  # the gate expands $PWD, not the test
  printf 'echo "docker stage red in ${PWD##*/}"\ntest -f work.txt && exit 3\n' >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "check failed after repair: .vibe-jobs/gate" ]
  [ "$(cat "$Q/01-a/gate")" = 3 ]
  grep -q '^docker stage red in task-a$' "$Q/01-a/gate.log"
  [ "$(head -n 1 "$Q/01-a/gate.log")" = '$ .vibe-jobs/gate' ]
  grep -qF '**Gate:** exit 3' "$Q/01-a/pr-body.md"
  grep -q '^docker stage red in task-a$' "$Q/01-a/pr-body.md"
}

@test "gate: a gate on the job branch alone is ignored; no gate on origin runs as today" {
  local r f
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a gate
  mkjob 02-b "$r" task-b ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ ! -e "$r/.claude/worktrees/task-a/hacked.txt" ]
  [ ! -e "$Q/01-a/gate" ]
  [ ! -e "$Q/02-b/gate" ]
  run grep -c 'Gate' "$Q/01-a/pr-body.md" "$Q/02-b/pr-body.md"
  [ "$output" = "$(printf '%s:0\n%s:0' "$Q/01-a/pr-body.md" "$Q/02-b/pr-body.md")" ]
}

@test "run: --now jobs start first" {
  local r
  r="$(make_repo proj)"
  run_max 1
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok now=1
  drain
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$STUBS/claude.log" | grep -c proj-task-b)" = 1 ]
  [ "$(sed -n 2p "$STUBS/claude.log" | grep -c proj-task-a)" = 1 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
}

@test "run: one job per branch at a time" {
  local r
  r="$(make_repo proj)"
  run_max 2
  mkjob 01-a "$r" task-a seq
  mkjob 02-a "$r" task-a seq
  drain
  [ "$(cat "$Q/02-a/status")" = "done" ]
  [ "$(tr '\n' ' ' <"$STUBS/seq")" = "begin end begin end " ]
}

@test "pause: nothing starts until resume" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  run "$VIBE" queue pause
  [ "$status" -eq 0 ]
  drain
  [ ! -e "$Q/01-a/status" ]
  [ "$("$VIBE" queue state | jq .paused)" = true ]
  "$VIBE" queue resume >/dev/null
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
}

@test "limit: the job requeues with its worktree kept, nothing starts until the reset" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a limit
  mkjob 02-b "$r" task-b ok
  run_max 1
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = queued ]
  [[ "$(cat "$Q/01-a/note")" == "usage limit or API error — retry after "* ]] || false
  [ ! -e "$Q/02-b/status" ]
  [ "$(cat "$r/.claude/worktrees/task-a/wip.txt")" = half ]
  run git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
  [ "$status" -ne 0 ]
  [ "$("$VIBE" queue state | jq '.limit != null')" = true ]
  [ "$(grep -c -- '--resume' "$STUBS/claude.log")" = 0 ]
  date +%s >"$XDG_STATE_HOME/vibe/limit"
  touch "$STUBS/limit-reset"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:wip.txt)" = "half more" ]
  [ "$(grep -c -- '--resume' "$STUBS/claude.log")" = 1 ]
  [ "$(grep -- '--resume sess-01-a ' "$STUBS/claude.log" | grep -c proj-task-a)" = 1 ]
}

@test "limit: an API 5xx requeues the job and keeps a later usage-limit reset" {
  local r later
  r="$(make_repo proj)"
  later=$(($(date +%s) + 10800))
  # the stub writes another job's usage limit to `limit`, then ends on a 529
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = overload ]; then
  echo $later >"$XDG_STATE_HOME/vibe/limit"
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":529,"result":"API Error: 529 Overloaded"}'
  exit 1
fi
EOF
  mkjob 01-a "$r" task-a overload
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ "$(cat "$XDG_STATE_HOME/vibe/limit")" = "$later" ]
  [[ "$(cat "$Q/01-a/note")" == "usage limit or API error — retry after "* ]] || false
}

@test "limit: the fifth usage limit or API error of one job ends it failed and writes no limit" {
  local r i l="$XDG_STATE_HOME/vibe/limit"
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = down ]; then
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":500,"result":"API Error: 500 Internal server error"}'
  exit 1
fi
EOF
  mkjob 01-a "$r" task-a down
  for i in 1 2 3 4; do
    drain
    [ "$(cat "$Q/01-a/status")" = queued ]
    [ "$(cat "$Q/01-a/limits")" = "$i" ]
    rm "$l"
  done
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "usage limit or API error 5 times" ]
  [ ! -e "$l" ]
}

@test "limit: a repair that commits, then ends on an API error, keeps after a repair in the Trust line" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then
  [ -f fixed.txt ] || { echo fixed >fixed.txt && git add fixed.txt && git commit -q -m "fix: the check"; }
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":529,"result":"API Error: 529 Overloaded"}'
  exit 1
fi
EOF
  mkjob 01-a "$r" task-a ok "check=test -f $STUBS/env-ok"
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ -e "$Q/01-a/recheck" ]
  rm "$XDG_STATE_HOME/vibe/limit"
  drain
  # the second repair made no commit
  [ "$(cat "$Q/01-a/status")" = queued ]
  rm "$XDG_STATE_HOME/vibe/limit"
  touch "$STUBS/env-ok"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  grep -q '^\*\*Trust:\*\* check pass after a repair · ' "$Q/01-a/pr-body.md"
}

AUTH401='{"type":"result","subtype":"success","is_error":true,"api_error_status":401,"api_error_type":"authentication_error","result":"Failed to authenticate. API Error: 401 Invalid bearer token"}'

# fail_call — the stub's test call ends on a 401, so the fault stays.
# A test that keeps a fault calls it, because the runner runs the checks and the test call on its first pass.
fail_call() {
  cat >>"$STUBS/claude.more" <<EOF
case "\$prompt" in "Run the Bash command"*) echo '$AUTH401' && exit 1 ;; esac
EOF
}

@test "fault: an auth fault requeues the job with its worktree and session; nothing starts while fault exists" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = auth ]; then echo half >wip.txt && echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a auth
  mkjob 02-b "$r" task-b ok
  run_max 1
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ "$(cat "$Q/01-a/note")" = "environment fault — Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ "$(cat "$Q/01-a/session")" = sess-01-a ]
  [ "$(cat "$r/.claude/worktrees/task-a/wip.txt")" = half ]
  [ ! -e "$Q/02-b/status" ]
  # the next runner checks first: the test call fails, the fault stays, nothing starts
  drain
  [ "$status" -eq 0 ]
  [ "$(grep -c '^-p --model haiku --max-turns 2 --name vibe-check ' "$STUBS/claude.log")" = 1 ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "test call: Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ ! -e "$Q/02-b/status" ]
}

AUTH403='{"type":"result","subtype":"success","is_error":true,"api_error_status":403,"api_error_type":"permission_error","result":"API Error: 403 This organization has been disabled."}'

@test "fault: a job result with a 403 writes a login refused fault, and no more jobs start" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = refused ]; then echo '$AUTH403' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a refused
  mkjob 02-b "$r" task-b ok
  run_max 1
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "Claude login refused: API Error: 403 This organization has been disabled." ]
  [ ! -e "$Q/02-b/status" ]
}

@test "fault: the login test call that clears a fault gets the token of the token file, as a job does" {
  local r
  r="$(make_repo proj)"
  mkdir -p "$HOME/.config/vibe" && echo sk-ant-oat01-test >"$HOME/.config/vibe/claude-token"
  cat >"$STUBS/claude.more" <<EOF
echo "\${CLAUDE_CODE_OAUTH_TOKEN-unset}" >>"$STUBS/token.log"
EOF
  mkjob 01-a "$r" task-a ok
  echo "Claude login refused: API Error: 403" >"$XDG_STATE_HOME/vibe/fault"
  CLAUDE_CODE_OAUTH_TOKEN=other drain
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  # token.log has two lines: one from the test call and one from the job.
  [ "$(sort -u "$STUBS/token.log")" = sk-ant-oat01-test ]
  [ "$(grep -c '' "$STUBS/token.log")" = 2 ]
}

@test "fault: all checks and the test call pass → fault is gone, the job resumes its session" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo sess-01-a >"$Q/01-a/session"
  echo "Claude login: expired" >"$XDG_STATE_HOME/vibe/fault"
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ "$(sed -n 1p "$STUBS/claude.log" | grep -c 'vibe-check')" = 1 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  grep -q -- '--resume sess-01-a ' "$STUBS/claude.log"
}

@test "fault: a job cancelled or archived during the test call does not start" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  echo "Claude login: expired" >"$XDG_STATE_HOME/vibe/fault"
  cat >"$STUBS/claude.more" <<EOF
case "\$prompt" in "Run the Bash command"*) echo skipped >"$Q/01-a/status" && mv "$Q/02-b" "$BATS_TEST_TMPDIR/02-b" ;; esac
EOF
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ "$(cat "$Q/01-a/status")" = skipped ]
  [ ! -e "$BATS_TEST_TMPDIR/02-b/status" ]
  # the test call is the only claude call
  [ "$(grep -c '' "$STUBS/claude.log")" = 1 ]
}

@test "fault: a failed check (Claude login, gh, disk) blocks a start and names the check" {
  local r f="$XDG_STATE_HOME/vibe/fault"
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo '{"loggedIn":true,"loginExpiresAt":"2020-01-01T00:00:00.000Z"}' >"$STUBS/auth.json"
  drain
  [ "$(cat "$f")" = "Claude login: expired or missing; run claude /login" ]
  rm "$f" "$STUBS/auth.json"
  touch "$STUBS/gh-auth-fail"
  drain
  [ "$(cat "$f")" = "gh auth status failed; run gh auth login" ]
  rm "$f" "$STUBS/gh-auth-fail"
  echo 5242880 >"$STUBS/df-free"
  drain
  [ "$(cat "$f")" = "disk: 5 GB free in $HOME, 10 GB needed" ]
  [ ! -e "$Q/01-a/status" ]
  [ ! -e "$STUBS/claude.log" ]
  # the token file: only an empty one fails; a logged-out `claude auth status` is no fault
  rm "$f" "$STUBS/df-free"
  echo '{"loggedIn":false}' >"$STUBS/auth.json"
  : >"$HOME/.config/vibe/claude-token"
  drain
  [ "$(cat "$f")" = "Claude token: $HOME/.config/vibe/claude-token is empty" ]
  rm "$f" && echo tok >"$HOME/.config/vibe/claude-token"
  drain
  [ ! -e "$f" ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
}

@test "fault: a review or verify round with a fault runs again whole" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  echo "$AUTH401" >"$STUBS/review-1.json"
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-2.json"
  fail_call
  drain
  [ "$(cat "$Q/01-a-review1/status")" = queued ]
  [ "$(cat "$Q/01-a-review1/note")" = "environment fault — Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ ! -e "$Q/01-a-review1/rounds" ]
  rm "$STUBS/claude.more"
  drain
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ "$(cat "$Q/01-a-review1/status")" = "done" ]
  [ "$(cat "$Q/01-a-review1/rounds")" = "R1: 0 findings" ]
  [ "$(cat "$Q/01-a-review1/pr")" = "https://example.com/pull/1" ]
  # verify: the same
  echo "$AUTH401" >"$STUBS/verify.json"
  fail_call
  mkjob 02-b "$r" task-b ok after=blast-radius
  drain
  [ "$(cat "$Q/02-b-verify/status")" = queued ]
  [ ! -e "$Q/02-b-verify/verify" ]
  rm "$STUBS/claude.more"
  echo '{"type":"result","structured_output":{"verdict":"pass","checks":[]}}' >"$STUBS/verify.json"
  drain
  [ "$(cat "$Q/02-b-verify/status")" = "done" ]
  [ "$(cat "$Q/02-b-verify/verify")" = pass ]
}

@test "fault: a review that returns findings stays done despite a rejected rate-limit event or a sandbox warning" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  printf '%s\n%s\n%s' 'warning: sandbox network proxy unavailable' \
    '{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":1893456000}}' \
    '{"type":"result","is_error":false,"structured_output":{"findings":[]}}' >"$STUBS/review-1.json"
  drain
  [ "$(cat "$Q/01-a-review1/status")" = "done" ]
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ ! -e "$XDG_STATE_HOME/vibe/limit" ]
}

@test "fault: a repair session with an auth fault requeues the job; it runs again and the check passes" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a ok 'check=test -f fixed.txt'
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ "$(cat "$Q/01-a/note")" = "environment fault — Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ ! -e "$Q/01-a/check" ]
  [ -s "$XDG_STATE_HOME/vibe/fault" ]
  rm "$STUBS/claude.more"
  touch "$STUBS/repair-fix"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/01-a/check")" = 0 ]
}

@test "fault: a repair fault in the first checks drops their results while the job waits" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a ok after=unslop 'check=test -f fixed.txt'
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ ! -e "$Q/01-a/check-agent" ]
  [ ! -e "$Q/01-a/check-agent.log" ]
  [ "$("$VIBE" queue state | jq -r '.jobs[0].steps[] | select(.name == "first-checks") | .state')" = todo ]
  rm "$STUBS/claude.more"
  touch "$STUBS/repair-fix"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/01-a/check-agent")" = 0 ]
}

@test "fault: a repair session cut off with a half repair fails the job, publishes nothing and still writes fault" {
  local r w
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo fixed >work.txt && echo '$AUTH401' && exit 1; fi
EOF
  mkjob 01-a "$r" task-a ok 'check=grep -q fixed work.txt'
  drain
  w="$(cat "$Q/01-a/worktree")"
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "check failed: grep -q fixed work.txt → repair failed; $w has uncommitted changes" ]
  [ ! -e "$Q/01-a/recheck" ]
  [ ! -e "$Q/01-a/pr" ]
  [ -z "$(grep -E '^pr (create|ready)' "$STUBS/gh.log" || true)" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
}

@test "fault: a check that rewrites a tracked file still requeues the job, and the Trust line names no repair" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a ok "check=echo regenerated >>work.txt; test -f $STUBS/env-ok"
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  rm "$STUBS/claude.more"
  touch "$STUBS/env-ok"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  grep -q '^\*\*Trust:\*\* check pass · ' "$Q/01-a/pr-body.md"
}

@test "fault: a half repair of a file the check had rewritten still fails the job" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo half >>work.txt && echo '$AUTH401' && exit 1; fi
EOF
  mkjob 01-a "$r" task-a ok 'check=echo regenerated >>work.txt; false'
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ ! -e "$Q/01-a/pr" ]
}

@test "fault: a fix session with no edit requeues the round, though the first checks rewrote a tracked file" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = fix ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a ok after=review 'check=echo regenerated >>work.txt'
  two_findings
  printf '1=fixed @SHA@\n2=open\n' >"$STUBS/verdicts"
  drain
  [ "$(cat "$Q/01-a-review1/status")" = queued ]
  rm "$STUBS/claude.more"
  drain
  [ "$(cat "$Q/01-a-review1/status")" = "done" ]
}

@test "fault: a requeue undoes the check's rewrite and keeps the uncommitted work from before the check" {
  local r w
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
case "\$mode" in
  leftover)
    echo work >work.txt && echo kept >kept.txt && git add work.txt kept.txt && git commit -q -m "feat: work"
    echo leftover >>kept.txt
    echo "done: work.txt added" >"\$VIBE_JOB_DIR/result"
    ;;
  repair) echo '$AUTH401' && exit 1 ;;
esac
EOF
  fail_call
  mkjob 01-a "$r" task-a leftover 'check=echo rewritten >>work.txt; echo rewritten >>kept.txt; false'
  drain
  w="$(cat "$Q/01-a/worktree")"
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ "$(cat "$w/work.txt")" = work ]
  [ "$(cat "$w/kept.txt")" = "$(printf 'kept\nleftover')" ]
}

@test "fault: the rerun merges origin/main, though the check had rewritten a file that main then changed" {
  local r
  r="$(make_repo proj)"
  echo v1 >"$r/lock.txt"
  git -C "$r" add lock.txt && git -C "$r" commit -q -m "chore: lock" && git -C "$r" push -q origin main
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" task-a ok "check=test -f $STUBS/env-ok || { echo rewritten >lock.txt; false; }"
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  echo v2 >"$r/lock.txt"
  git -C "$r" commit -q -am "chore: new lock" && git -C "$r" push -q origin main
  rm "$STUBS/claude.more"
  touch "$STUBS/env-ok"
  drain
  [ "$(cat "$Q/01-a/note")" = "done: work.txt added" ]
  [ "$(cat "$(cat "$Q/01-a/worktree")/lock.txt")" = v2 ]
}

@test "fault: a verify run that changes a file and then gets a 401 ends dirty and still writes fault" {
  local r
  r="$(make_repo proj)"
  fail_call
  touch "$STUBS/verify-dirty"
  echo "$AUTH401" >"$STUBS/verify.json"
  mkjob 01-a "$r" task-a ok after=blast-radius
  drain
  [ "$(cat "$Q/01-a-verify/verify")" = dirty ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
}

@test "fault: a verify run with a 401 and no edit requeues, though the first check had rewritten a tracked file" {
  local r
  r="$(make_repo proj)"
  # check run 1 (the job) rewrites a tracked file and passes
  # shellcheck disable=SC2016  # the check script expands them, not this printf
  printf 'n=$(($(cat %s/check-n 2>/dev/null || echo 0) + 1)); echo $n >%s/check-n; [ $n != 1 ] || echo rewritten >>work.txt\n' "$STUBS" "$STUBS" >"$STUBS/check.sh"
  fail_call
  echo "$AUTH401" >"$STUBS/verify.json"
  mkjob 01-a "$r" task-a ok after=blast-radius "check=sh $STUBS/check.sh"
  drain
  [ "$(cat "$Q/01-a/check-agent")" = 0 ]
  [ "$(cat "$Q/01-a-verify/status")" = queued ]
  [ ! -e "$Q/01-a-verify/verify" ]
}

@test "verify: an edit the agent did not commit is 'V: dirty' with no push, though the verifier made no edit" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<'EOF'
if [ "$mode" = leftover ]; then
  echo work >work.txt && git add work.txt && git commit -q -m "feat: work" && echo left >>work.txt
  echo "done: work.txt added" >"$VIBE_JOB_DIR/result"
  mode=silent
fi
EOF
  mkjob 01-a "$r" task-a leftover after=blast-radius
  echo '{"type":"result","structured_output":{"verdict":"pass","checks":[]}}' >"$STUBS/verify.json"
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a-verify/verify")" = dirty ]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/proj.git" branch --list task-a)" ]
}

@test "fault: a verify step requeued by a repair fault drops the cut-off verdict" {
  local r
  r="$(make_repo proj)"
  # check run 1 (the job) passes; run 2 (the verify step) rewrites a tracked file and fails; later runs pass
  # shellcheck disable=SC2016  # the check script expands them, not this printf
  printf 'n=$(($(cat %s/check-n 2>/dev/null || echo 0) + 1)); echo $n >%s/check-n; [ $n != 2 ] || { echo rewritten >>work.txt; false; }\n' "$STUBS" "$STUBS" >"$STUBS/check.sh"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  echo '{"type":"result","structured_output":{"verdict":"fail","checks":[]}}' >"$STUBS/verify.json"
  mkjob 01-a "$r" task-a ok after=blast-radius "check=sh $STUBS/check.sh"
  drain
  [ "$(cat "$Q/01-a-verify/status")" = queued ]
  [ ! -e "$Q/01-a-verify/verify" ]
  [ "$("$VIBE" queue state | jq -r '.jobs[0].steps[] | select(.name == "blast-radius") | .state')" = todo ]
  rm "$STUBS/claude.more"
  echo '{"type":"result","structured_output":{"verdict":"pass","checks":[]}}' >"$STUBS/verify.json"
  drain
  [ "$(cat "$Q/01-a-verify/status")" = "done" ]
  [ "$(cat "$Q/01-a-verify/verify")" = pass ]
  [ "$(cat "$Q/01-a-verify/check")" = 0 ]
}

@test "fault: the third fault of one job ends it failed, as the test call passes each time" {
  local r i
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = auth ]; then echo '$AUTH401' && exit 1; fi
EOF
  mkjob 01-a "$r" task-a auth
  for i in 1 2; do
    drain
    [ "$(cat "$Q/01-a/status")" = queued ]
    [ "$(cat "$Q/01-a/faults")" = "$i" ]
  done
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "environment fault 3 times, the test call passed: Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
}

@test "fault: no test call while limit is active; a limit from the test call goes to limit and keeps the fault text" {
  local r f="$XDG_STATE_HOME/vibe/fault" later
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo "Claude login: expired" >"$f"
  echo $(($(date +%s) + 3600)) >"$XDG_STATE_HOME/vibe/limit"
  drain
  [ ! -e "$STUBS/claude.log" ]
  [ "$(cat "$f")" = "Claude login: expired" ]
  rm "$XDG_STATE_HOME/vibe/limit"
  later=$(($(date +%s) + 7200))
  cat >"$STUBS/claude.more" <<EOF
case "\$prompt" in "Run the Bash command"*) echo '{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":$later}}' && exit 1 ;; esac
EOF
  drain
  [ "$(cat "$XDG_STATE_HOME/vibe/limit")" = "$later" ]
  [ "$(cat "$f")" = "Claude login: expired" ]
  [ ! -e "$Q/01-a/status" ]
}

@test "fault: a repair fault reruns the job at its checks, not its agent, and keeps the milestone chain" {
  local r w
  r="$(make_repo proj)"
  mkwt "$r" spec
  w="$r/.claude/worktrees/spec"
  printf '# Spec\n\n- [ ] one\n- [ ] two\n- [ ] three\n' >"$w/SPEC.md"
  git -C "$w" add SPEC.md && git -C "$w" commit -q -m "docs(spec): x"
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = repair ]; then echo '$AUTH401' && exit 1; fi
EOF
  fail_call
  mkjob 01-a "$r" spec milestone 'check=test -f fixed.txt'
  drain
  [ "$(cat "$Q/01-a/status")" = queued ]
  [ -e "$Q/01-a/recheck" ]
  [ "$(cat "$Q/01-a/milestones")" = 3 ]
  rm "$STUBS/claude.more"
  touch "$STUBS/repair-fix"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/01-a/milestones")" = 3 ]
  # the agent ran once, the repair twice
  [ "$(grep -c -- '--name proj-spec ' "$STUBS/claude.log")" -ge 3 ]
  [ "$(grep -c '^- \[x\]' "$w/SPEC.md")" -eq 3 ]
}

@test "fault: a fix session cut off with a half fix fails the round and still writes fault" {
  local r w
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  two_findings
  printf '1=fixed @SHA@\n2=open\n' >"$STUBS/verdicts"
  echo "$AUTH401" >"$STUBS/fix-error"
  drain
  w="$(cat "$Q/01-a/worktree")"
  [ "$(cat "$Q/01-a-review1/status")" = failed ]
  [ "$(cat "$Q/01-a-review1/note")" = "R1: 2 findings → fix failed: API error 401; $w has uncommitted changes" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fault")" = "Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
}

@test "fault: a warning line is no fault in a test call that passed or in a blocked run" {
  local r
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<EOF
echo 'warning: sandbox network proxy unavailable'
EOF
  echo "Claude login: expired" >"$XDG_STATE_HOME/vibe/fault"
  mkjob 01-a "$r" task-a blocked
  drain
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  [ "$(cat "$Q/01-a/status")" = blocked ]
}

@test "warn: the preflight's warnings go to warn and block no start; a preflight with none deletes it" {
  local r w="$XDG_STATE_HOME/vibe/warn"
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in 86400)\"}" >"$STUBS/auth.json"
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [[ "$(cat "$w")" == "Claude login: expires "*"; run claude /login" ]] || false
  [ ! -e "$XDG_STATE_HOME/vibe/fault" ]
  rm "$STUBS/auth.json"
  mkjob 02-b "$r" task-b ok
  drain
  [ ! -e "$w" ]
}

@test "breaker: 3 quick failures in a row pause the queue with the last note; a done job or a slow failure resets the count, a stop does not count" {
  local r p="$XDG_STATE_HOME/vibe/paused"
  r="$(make_repo proj)"
  # slowcrash: the job started 10 min ago, then crashes
  cat >"$STUBS/claude.more" <<EOF
if [ "\$mode" = slowcrash ]; then
  python3 -c 'import os, sys, time; t = time.time() - 600; os.utime(sys.argv[1], (t, t))' "\${VIBE_JOB_DIR%/agent}/started"
  exit 3
fi
EOF
  run_max 1
  mkjob 01-a "$r" a crash
  mkjob 02-b "$r" b crash
  mkjob 03-c "$r" c ok
  mkjob 04-d "$r" d crash
  mkjob 05-e "$r" e slowcrash
  mkjob 06-f "$r" f crash
  mkjob 07-g "$r" g crash
  touch "$Q/07-g/stop"
  mkjob 08-h "$r" h crash
  mkjob 09-i "$r" i crash
  mkjob 10-j "$r" j ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/07-g/note")" = stopped ]
  [ "$(cat "$Q/09-i/status")" = failed ]
  [[ "$(cat "$p")" == "09-i: agent exit 3"* ]] || false
  [ ! -e "$Q/10-j/status" ]
  [ "$("$VIBE" queue state | jq .paused)" = true ]
  "$VIBE" queue resume
  [ ! -e "$p" ]
  [ ! -e "$XDG_STATE_HOME/vibe/fails" ]
  drain
  [ "$(cat "$Q/10-j/status")" = "done" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/fails")" = 0 ]
}

@test "breaker: the third prepare failure of one pass stops the starts of that pass" {
  local m="$BATS_TEST_TMPDIR/missing"
  run_max 8
  mkjob 01-a "$m" a ok
  mkjob 02-b "$m" b ok
  mkjob 03-c "$m" c ok
  mkjob 04-d "$m" d ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/03-c/status")" = failed ]
  [ ! -e "$Q/04-d/status" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/paused")" = "03-c: no directory '$m'" ]
}

@test "limit: a limit written during a start pass stops the rest of that pass" {
  local r
  r="$(make_repo proj)"
  # the first worktree's post-checkout hook writes limit, as a running job's 5xx would during a slow prepare
  printf '#!/bin/sh\necho %s >"%s"\n' "$(($(date +%s) + 900))" "$XDG_STATE_HOME/vibe/limit" >"$r/.git/hooks/post-checkout"
  chmod +x "$r/.git/hooks/post-checkout"
  run_max 8
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ ! -e "$Q/02-b/status" ]
}

@test "add: moves a prepared dir in as <time>-<repo>-<branch>, in order; --now; refuses bad input" {
  local r a b
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a" b="$BATS_TEST_TMPDIR/b"
  mkdir -p "$a" "$b"
  printf 'repo=%s\nbranch=x\n' "$r" >"$a/job"
  printf 'repo=%s\nbranch=y\n' "$r" >"$b/job"
  echo task >"$a/prompt.md"
  echo task >"$b/prompt.md"
  run "$VIBE" queue add "$a" --now "$b"
  [ "$status" -eq 0 ]
  [ ! -e "$a" ]
  [ "$(for d in "$Q"/*; do echo "${d##*/}"; done | sed -E 's/^[0-9]{8}-[0-9]{6}-//' | tr '\n' ' ')" = "proj-x proj-y " ]
  grep -qx now=1 "$Q"/*-proj-y/job
  mkdir -p "$a"
  run "$VIBE" queue add "$a"
  [ "$status" -ne 0 ]
  printf 'repo=%s\nbranch=Bad Branch\n' "$r" >"$a/job"
  run "$VIBE" queue add "$a"
  [ "$status" -ne 0 ]
}

@test "wait: a job with wait=<id> starts only after job <id> is done and its PR merged" {
  local r pid
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok wait=01-a
  echo OPEN >"$STUBS/pr-state"
  timeout 60 "$VIBE" queue run --claude --drain >"$BATS_TEST_TMPDIR/run.out" 2>&1 3>&- &
  pid=$!
  for _ in $(seq 1 150); do
    [ ! -e "$Q/01-a/ended" ] || break
    sleep 0.1
  done
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(cat "$Q/01-a/pr")" = https://example.com/pull/1 ]
  # Done, its PR open: the runner asks gh, and 02-b waits.
  for _ in $(seq 1 300); do
    ! grep -q '^pr view https://example.com/pull/1 --json state' "$STUBS/gh.log" || break
    sleep 0.1
  done
  grep -q '^pr view https://example.com/pull/1 --json state' "$STUBS/gh.log"
  [ ! -e "$Q/02-b/status" ]
  [ "$(cat "$Q/02-b/waits-for")" = merge ]
  [ "$(grep -c proj-task-b "$STUBS/claude.log")" = 0 ]
  echo MERGED >"$STUBS/pr-state"
  wait "$pid"
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(cat "$Q/01-a/waits-for") $(cat "$Q/02-b/waits-for")" = "slot slot" ]
  [ "$(grep -n -m1 proj-task-a "$STUBS/claude.log" | cut -d: -f1)" -lt "$(grep -n -m1 proj-task-b "$STUBS/claude.log" | cut -d: -f1)" ]
}

@test "wait: a waited job that failed, a closed PR or no such job ends the waiting job blocked" {
  local r j
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a crash
  mkjob 02-b "$r" task-b ok wait=01-a
  endjob 03-c "$r" task-c https://example.com/pull/3
  mkjob 04-d "$r" task-d ok wait=03-c
  mkjob 05-e "$r" task-e ok wait=20000101-000000-gone
  echo CLOSED >"$STUBS/pr-state"
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  for j in 02-b:01-a 04-d:03-c 05-e:20000101-000000-gone; do
    [ "$(cat "$Q/${j%:*}/status")" = blocked ]
    [ "$(cat "$Q/${j%:*}/note")" = "waits for ${j#*:}, which ended without a merge" ]
  done
  [ "$(grep -c 'proj-task-[bde]' "$STUBS/claude.log")" = 0 ]
}

@test "a wait follows its PR into a fix job" {
  local r pid fix
  r="$(make_repo proj)"
  echo OPEN >"$STUBS/pr-state"
  endjob 01-a "$r" task-a https://example.com/pull/1
  "$VIBE" queue fix https://example.com/pull/1 "repair it" >/dev/null
  "$VIBE" queue archive 01-a >/dev/null
  fix="$(echo "$Q"/*-proj-task-a)"
  mkjob 02-c "$r" task-c ok wait=01-a
  # No job counts for PR 3. 05-f is on its branch, but waits for 04-e. If 05-f counted, 04-e and 05-f would wait for ever.
  endjob 03-d "$r" task-d https://example.com/pull/3
  "$VIBE" queue archive 03-d >/dev/null
  mkjob 04-e "$r" task-e ok wait=03-d
  mkjob 05-f "$r" task-d ok wait=04-e
  timeout 60 "$VIBE" queue run --claude --drain >"$BATS_TEST_TMPDIR/run.out" 2>&1 3>&- &
  pid=$!
  for _ in $(seq 1 300); do
    [ ! -e "$fix/ended" ] || break
    sleep 0.1
  done
  [ "$(cat "$fix/status")" = "done" ]
  # The fix job is done and the PR is still open. The runner asks gh again, and 02-c waits.
  : >"$STUBS/gh.log"
  for _ in $(seq 1 300); do
    ! grep -q '^pr view https://example.com/pull/1 --json state' "$STUBS/gh.log" || break
    sleep 0.1
  done
  grep -q '^pr view https://example.com/pull/1 --json state' "$STUBS/gh.log"
  [ ! -e "$Q/02-c/status" ]
  [ "$(cat "$Q/04-e/status")" = blocked ]
  [ "$(cat "$Q/05-f/status")" = blocked ]
  echo MERGED >"$STUBS/pr-state"
  wait "$pid"
  [ "$(cat "$Q/02-c/status")" = "done" ]
}

@test "retry: a cancelled job with wait= comes back without it, and starts" {
  local r a j id new
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a"
  mkprep "$a" "$r" task-a
  echo "wait=20000101-000000-gone" >>"$a/job"
  "$VIBE" queue add "$a"
  j="$(echo "$Q"/*-proj-task-a)"
  id="${j##*/}"
  grep -q '^wait=' "$j/job"
  "$VIBE" queue cancel "$id"
  run "$VIBE" queue retry "$id"
  [ "$status" -eq 0 ]
  new="$(echo "$Q"/*-proj-task-a)"
  [ "$new" != "$j" ]
  [ "$(grep -c '^wait=' "$new/job")" = 0 ]
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$new/status")" = "done" ]
}

@test "milestones: a SPEC.md job that ticks one queues the next; the last one ends the chain" {
  local r
  r="$(make_repo proj)"
  mkwt "$r" spec
  printf '# Spec\n\n- [ ] one\n- [ ] two\n' >"$r/.claude/worktrees/spec/SPEC.md"
  git -C "$r/.claude/worktrees/spec" add SPEC.md
  git -C "$r/.claude/worktrees/spec" commit -q -m "docs(spec): x"
  mkjob 01-a "$r" spec milestone
  drain
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 2 ]
  for d in "$Q"/*/; do [ "$(cat "$d/status")" = "done" ]; done
  [ "$(grep -c '^- \[x\]' "$r/.claude/worktrees/spec/SPEC.md")" -eq 2 ]
  mkjob 09-z "$r" spec ok
  printf '# Spec\n\n- [ ] three\n' >"$r/.claude/worktrees/spec/SPEC.md"
  git -C "$r/.claude/worktrees/spec" commit -q -am "docs(spec): three"
  drain
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 3 ]
}

@test "milestones: a job start copies SPEC.md to spec.md in its job dir; a job without SPEC.md or with a symlinked one gets none" {
  local r d
  r="$(make_repo proj)"
  mkwt "$r" spec
  printf '# Spec\n\n- [ ] one\n- [ ] two\n' >"$r/.claude/worktrees/spec/SPEC.md"
  git -C "$r/.claude/worktrees/spec" add SPEC.md
  git -C "$r/.claude/worktrees/spec" commit -q -m "docs(spec): x"
  mkjob 01-a "$r" spec milestone
  mkjob 02-b "$r" plain ok
  mkwt "$r" link
  echo "secret token" >"$BATS_TEST_TMPDIR/secret"
  ln -s "$BATS_TEST_TMPDIR/secret" "$r/.claude/worktrees/link/SPEC.md"
  git -C "$r/.claude/worktrees/link" add SPEC.md
  git -C "$r/.claude/worktrees/link" commit -q -m "docs(spec): a link"
  mkjob 03-c "$r" link ok
  drain
  [ "$(grep -l '^branch=spec$' "$Q"/*/job | wc -l)" -eq 2 ]
  for d in "$Q"/*/; do
    if grep -q '^branch=spec$' "$d/job"; then grep -q '^- \[ \] two' "$d/spec.md"; fi
  done
  [ ! -e "$Q/02-b/spec.md" ]
  [ "$(cat "$Q/03-c/status")" = "done" ]
  [ ! -e "$Q/03-c/spec.md" ]
}

@test "run: --drain waits for a job that queues its follow-up after its end status" {
  local r
  r="$(make_repo proj)"
  mkwt "$r" spec
  printf '# Spec\n\n- [ ] one\n- [ ] two\n' >"$r/.claude/worktrees/spec/SPEC.md"
  git -C "$r/.claude/worktrees/spec" add SPEC.md
  git -C "$r/.claude/worktrees/spec" commit -q -m "docs(spec): x"
  # job_chain calls mktemp after job_end. A slow mktemp lets the runner poll in between.
  printf '#!/bin/sh\ncase "$*" in *vibe-job.*) sleep 1 ;; esac\nexec %s "$@"\n' "$(command -v mktemp)" >"$STUBS/mktemp"
  chmod +x "$STUBS/mktemp"
  mkjob 01-a "$r" spec milestone
  drain
  [ "$status" -eq 0 ]
  [ "$(grep -c '^- \[x\]' "$r/.claude/worktrees/spec/SPEC.md")" -eq 2 ]
}

@test "conf: sets one key in queue.conf; refuses an unknown key and a bad value" {
  run "$VIBE" queue conf review_rounds=2
  [ "$status" -eq 0 ]
  run "$VIBE" queue conf review_rounds=3
  [ "$status" -eq 0 ]
  [ "$(grep -c '^review_rounds=' "$CONF")" = 1 ]
  grep -qx review_rounds=3 "$CONF"
  grep -qx after= "$CONF"
  run "$VIBE" queue conf web_login=evil@example.com
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown key 'web_login'"* ]] || false
  for v in slots=2 review_rounds=x after=maybe after=app,code after=lean review_level=huge memory_max=-1 review_timeout=1h steer=1 review_rounds; do
    run "$VIBE" queue conf "$v"
    [ "$status" -ne 0 ]
  done
  run "$VIBE" queue conf "$(printf 'after=code\nweb_login=evil@example.com')"
  [ "$status" -ne 0 ]
  run "$VIBE" queue conf review_level=max
  [ "$status" -eq 0 ]
  run "$VIBE" queue conf after=code
  [ "$status" -eq 0 ]
  [ "$(cat "$CONF")" = "$(printf 'review_rounds=3\nreview_level=max\nafter=code')" ]
}

@test "unlimit: the usage limit goes and a queued job starts" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo $(($(date +%s) + 3600)) >"$XDG_STATE_HOME/vibe/limit"
  drain
  [ ! -e "$Q/01-a/status" ]
  run "$VIBE" queue unlimit
  [ "$status" -eq 0 ]
  [ ! -e "$XDG_STATE_HOME/vibe/limit" ]
  drain
  [ "$(cat "$Q/01-a/status")" = "done" ]
}

@test "set: now=1 starts a queued job first, after= turns its review off and keeps its checks; a started job refuses both" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  mkjob 03-c "$r" task-c ok after=code,blast-radius,app
  run "$VIBE" queue set 03-c after=
  [ "$output" = "03-c: after=blast-radius,app" ]
  grep -qx after=blast-radius,app "$Q/03-c/job"
  "$VIBE" queue cancel 03-c >/dev/null
  run "$VIBE" queue set 02-b now=1
  [ "$status" -eq 0 ]
  "$VIBE" queue set 02-b now=1 >/dev/null
  [ "$(grep -c '^now=1$' "$Q/02-b/job")" = 1 ]
  run "$VIBE" queue set 01-a after=
  [ "$status" -eq 0 ]
  grep -qx after= "$Q/01-a/job"
  grep -qx branch=task-a "$Q/01-a/job"
  for v in review_rounds=3 now=0 after=review; do
    run "$VIBE" queue set 01-a "$v"
    [ "$status" -ne 0 ]
  done
  run_max 1
  drain
  [ "$(grep -o 'proj-task-[ab]' "$STUBS/claude.log" | tr '\n' ' ')" = "proj-task-b proj-task-a " ]
  run "$VIBE" queue set 01-a now=1
  [ "$status" -ne 0 ]
  [[ "$output" == *"01-a is done, not queued"* ]] || false
}

@test "retry: a failed job comes back as a new job with its own worktree; the old one is archived; a done job refuses" {
  local r n a
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a crash now=1
  mkjob 02-b "$r" task-b ok
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  run "$VIBE" queue retry 02-b
  [ "$status" -ne 0 ]
  run "$VIBE" queue retry 01-a
  [ "$status" -eq 0 ]
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)/01-a"
  [ -d "$a" ]
  [ ! -e "$Q/01-a" ]
  n="$(find "$Q" -mindepth 1 -maxdepth 1 -name '*-proj-task-a')"
  [ -n "$n" ]
  [ ! -e "$n/status" ]
  [ "$(cat "$n/worktree")" = "$(cat "$a/worktree")" ]
  cmp -s "$a/prompt.md" "$n/prompt.md"
  run grep -q '^now=' "$n/job"
  [ "$status" -ne 0 ]
  mkjob 03-c "$r" task-c ok
  echo failed >"$Q/03-c/status"
  rm "$Q/03-c/prompt.md"
  mkdir -p "$BATS_TEST_TMPDIR/tmp"
  TMPDIR="$BATS_TEST_TMPDIR/tmp" run "$VIBE" queue retry 03-c
  [ "$status" -ne 0 ]
  printf 'repo=%s\nbranch=Bad Branch\n' "$r" >"$Q/03-c/job"
  echo task >"$Q/03-c/prompt.md"
  TMPDIR="$BATS_TEST_TMPDIR/tmp" run "$VIBE" queue retry 03-c
  [ "$status" -ne 0 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
}

@test "cancel: a queued job ends skipped, note cancelled, and never runs; an ended job refuses" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  run "$VIBE" queue cancel 01-a
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = skipped ]
  [ "$(cat "$Q/01-a/note")" = cancelled ]
  drain
  [ ! -e "$STUBS/claude.log" ]
  run "$VIBE" queue cancel 01-a
  [ "$status" -ne 0 ]
}

@test "stage: a staged job never starts; start queues it, then it runs; start refuses a queued or unknown job" {
  local r a d
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a"
  mkprep "$a" "$r" task-a
  run "$VIBE" queue stage "$a"
  [ "$status" -eq 0 ]
  [[ "$output" == "staged "*-proj-task-a ]] || false
  [ ! -e "$a" ]
  d="$(echo "$Q"/*-proj-task-a)"
  [ "$(cat "$d/status")" = staged ]
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/claude.log" ]
  [ "$(cat "$d/status")" = staged ]
  run "$VIBE" queue start "${d##*/}"
  [ "$status" -eq 0 ]
  [ "$(cat "$d/status")" = queued ]
  run "$VIBE" queue start "${d##*/}"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not staged"* ]] || false
  run "$VIBE" queue start 99-none
  [ "$status" -ne 0 ]
  drain
  [ "$(cat "$d/status")" = "done" ]
}

@test "stage --start: the dirs are queued as add queues them, and run" {
  local r a b
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a" b="$BATS_TEST_TMPDIR/b"
  mkprep "$a" "$r" task-a
  mkprep "$b" "$r" task-b
  run "$VIBE" queue stage --start "$a" "$b"
  [ "$status" -eq 0 ]
  [ "$(grep -c '^queued ' <<<"$output")" = 2 ]
  [ ! -e "$(echo "$Q"/*-proj-task-a)/status" ]
  drain
  [ "$(cat "$Q"/*-proj-task-a/status "$Q"/*-proj-task-b/status | tr '\n' ' ')" = "done done " ]
}

@test "stage: cancel and set take a staged job, which stays staged after set" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b ok
  echo staged >"$Q/01-a/status"
  echo staged >"$Q/02-b/status"
  run "$VIBE" queue set 01-a now=1
  [ "$status" -eq 0 ]
  grep -qx now=1 "$Q/01-a/job"
  [ "$(cat "$Q/01-a/status")" = staged ]
  run "$VIBE" queue cancel 02-b
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/02-b/status")" = skipped ]
  drain
  [ ! -e "$STUBS/claude.log" ]
}

@test "stage: a bad after=, a flag or no dir stages nothing" {
  local r a
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a"
  mkprep "$a" "$r" task-a
  echo after=nope >>"$a/job"
  run "$VIBE" queue stage "$a"
  [ "$status" -ne 0 ]
  [ -e "$a/job" ]
  [ ! -e "$a/status" ]
  run "$VIBE" queue stage --now "$a"
  [ "$status" -ne 0 ]
  run "$VIBE" queue stage
  [ "$status" -ne 0 ]
  run "$VIBE" queue stage --start
  [ "$status" -ne 0 ]
  [ -z "$(ls -A "$Q")" ]
}

@test "stage: an exported STAGE stages nothing; a failed stage leaves no status file; start names a queued job's state" {
  local r a d
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a"
  mkprep "$a" "$r" task-a
  STAGE=prod run "$VIBE" queue add "$a"
  [ "$status" -eq 0 ]
  [[ "$output" == "queued "* ]] || false
  d="$(echo "$Q"/*-proj-task-a)"
  [ ! -e "$d/status" ]
  run "$VIBE" queue start "${d##*/}"
  [ "$status" -ne 0 ]
  [[ "$output" == *" is queued, not staged"* ]] || false
  mkprep "$a" "$r" "Bad Branch"
  run "$VIBE" queue stage "$a"
  [ "$status" -ne 0 ]
  [ ! -e "$a/status" ]
  mkdir -p "$BATS_TEST_TMPDIR/empty"
  run "$VIBE" queue stage "$BATS_TEST_TMPDIR/empty"
  [ "$status" -ne 0 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/empty")" ]
}

@test "stage: a staged job on the branch does not block queue fix" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  echo "done" >"$Q/01-a/status"
  echo https://github.com/o/proj/pull/9 >"$Q/01-a/pr"
  mkjob 02-b "$r" task-a ok
  echo staged >"$Q/02-b/status"
  run "$VIBE" queue fix https://github.com/o/proj/pull/9 rename X
  [ "$status" -eq 0 ]
  [[ "$output" == "queued "* ]] || false
}

# jobs_but ID... — the queue dirs that are none of the IDs.
jobs_but() {
  local d id
  for d in "$Q"/*; do
    for id in "$@"; do
      if [ "${d##*/}" = "$id" ]; then continue 2; fi
    done
    echo "$d"
  done
}

@test "source: queue fix writes from=fix <PR URL>; it drops the from= of the job it follows and keeps recurring=" {
  local r n
  r="$(make_repo proj)"
  endjob 01-a "$r" jobs/task-a https://github.com/o/proj/pull/9 recurring=task-a "from=retry 00-z"
  run "$VIBE" queue fix https://github.com/o/proj/pull/9 rename X
  [ "$status" -eq 0 ]
  n="$(jobs_but 01-a)"
  [ "$(grep -c '^from=' "$n/job")" = 1 ]
  [ "$(jget "$n/job" from)" = "fix https://github.com/o/proj/pull/9" ]
  [ "$(jget "$n/job" recurring)" = task-a ]
}

@test "source: queue retry writes from=retry <old id>; a retry of a retry names the newer job and keeps recurring=" {
  local r n m
  r="$(make_repo proj)"
  mkjob 01-a "$r" jobs/task-a ok recurring=task-a "from=fix https://github.com/o/proj/pull/9"
  echo failed >"$Q/01-a/status"
  run "$VIBE" queue retry 01-a
  [ "$status" -eq 0 ]
  n="$(jobs_but)"
  [ "$(grep -c '^from=' "$n/job")" = 1 ]
  [ "$(jget "$n/job" from)" = "retry 01-a" ]
  [ "$(jget "$n/job" recurring)" = task-a ]
  echo failed >"$n/status"
  run "$VIBE" queue retry "${n##*/}"
  [ "$status" -eq 0 ]
  m="$(jobs_but)"
  [ "$(grep -c '^from=' "$m/job")" = 1 ]
  [ "$(jget "$m/job" from)" = "retry ${n##*/}" ]
}

@test "source: queue choose writes from=fix for a done job with a PR and from=retry for a blocked job" {
  local r n
  r="$(make_repo proj)"
  endjob 01-a "$r" task-a https://github.com/o/proj/pull/9
  printf 'Pick one [a] [b]\n' >"$Q/01-a/needs-you"
  run "$VIBE" queue choose 01-a 1 a
  [ "$status" -eq 0 ]
  n="$(jobs_but 01-a)"
  [ "$(jget "$n/job" from)" = "fix https://github.com/o/proj/pull/9" ]
  mkjob 02-b "$r" task-b ok
  echo blocked >"$Q/02-b/status"
  printf 'Pick one [a] [b]\n' >"$Q/02-b/needs-you"
  run "$VIBE" queue choose 02-b 1 b
  [ "$status" -eq 0 ]
  n="$(jobs_but 01-a "${n##*/}")"
  [ "$(jget "$n/job" from)" = "retry 02-b" ]
}

@test "choose: skip only records the answer for a done job with a PR; a blocked job gets a retry with it" {
  local r n
  r="$(make_repo proj)"
  endjob 01-a "$r" task-a https://github.com/o/proj/pull/9
  printf 'README says port 8080; config sets 9090 [skip]\n' >"$Q/01-a/needs-you"
  run "$VIBE" queue choose 01-a 1 skip
  [ "$status" -eq 0 ]
  [ "$output" = "line 1 of 01-a: skip" ]
  [ -z "$(jobs_but 01-a)" ]
  [ "$(cat "$Q/01-a/answered")" = "$(printf '1\tskip')" ]
  mkjob 02-b "$r" task-b ok
  echo blocked >"$Q/02-b/status"
  printf 'Dependency X is missing; install it? [install] [skip]\n' >"$Q/02-b/needs-you"
  run "$VIBE" queue choose 02-b 1 skip
  [ "$status" -eq 0 ]
  n="$(jobs_but 01-a)"
  [ "$(jget "$n/job" from)" = "retry 02-b" ]
}

@test "source: the conflict repair of a PR writes from=repair <PR URL> over the from= of its job" {
  local r n
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt one "from=retry 00-z"
  echo main >"$r/a.txt" && git -C "$r" add a.txt && git -C "$r" commit -q -m "feat: main" && git -C "$r" push -q origin main
  "$VIBE" queue pause
  drain
  [ "$status" -eq 0 ]
  n="$(ls -d "$Q"/2*-proj-task-a)"
  [ "$(jget "$n/job" repair)" = conflict ]
  [ "$(grep -c '^from=' "$n/job")" = 1 ]
  [ "$(jget "$n/job" from)" = "repair https://github.com/o/proj/pull/1" ]
}

@test "stop: the runner ends a running job failed, note stopped; no requeue, no push, no WIP commit" {
  local r runner
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a slow
  mkjob 02-b "$r" task-b ok
  run "$VIBE" queue stop 01-a
  [ "$status" -ne 0 ]
  [[ "$output" == *"not running"* ]] || false
  run_max 1
  "$VIBE" queue run --claude --drain >"$BATS_TEST_TMPDIR/runner.log" 2>&1 3>&- &
  runner=$!
  for _ in $(seq 100); do
    if [ -s "$Q/01-a/agent-pid" ] && [ -e "$r/.claude/worktrees/task-a/wip.txt" ]; then break; fi
    sleep 0.1
  done
  run "$VIBE" queue stop 01-a
  [ "$status" -eq 0 ]
  SECONDS=0
  wait "$runner"
  [ "$SECONDS" -lt 15 ] # the slow agent sleeps 30 s: the runner killed it
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = stopped ]
  [ ! -e "$Q/01-a/requeued" ]
  [ "$(cat "$Q/02-b/status")" = "done" ]
  [ "$(cat "$r/.claude/worktrees/task-a/wip.txt")" = half ]
  [ -n "$(git -C "$r/.claude/worktrees/task-a" status --porcelain)" ]
  run git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
  [ "$status" -ne 0 ]
}

@test "stop: a stop asked during the gate ends the job failed and pushes nothing" {
  local r
  r="$(make_repo proj)"
  mkdir -p "$r/.vibe-jobs"
  echo "touch '$Q/01-a/stop'" >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  mkjob 01-a "$r" task-a ok
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = stopped ]
  [ "$(cat "$Q/01-a/gate")" = 0 ]
  run git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
  [ "$status" -ne 0 ]
  run grep -c 'pr create' "$STUBS/gh.log"
  [ "$output" = 0 ] || [ "$status" -eq 2 ]
}

@test "stop: a stopped job whose process died is not queued again" {
  local r
  r="$(make_repo proj)"
  died_job 01-a "$r" task-a
  touch "$Q/01-a/stop"
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = stopped ]
  [ ! -e "$STUBS/claude.log" ]
}

@test "stop: an agent-pid of 0 does not TERM the runner's own process group" {
  local r rc=0
  r="$(make_repo proj)"
  died_job 01-a "$r" task-a
  sleep 2 &
  echo "$!" >"$Q/01-a/pid"
  echo 0 >"$Q/01-a/agent-pid"
  touch "$Q/01-a/stop"
  # Its own process group (set -m): a kill 0 there must not reach bats.
  (
    set -m
    "$VIBE" queue run --claude --drain >/dev/null 2>&1 &
    wait "$!"
  ) || rc=$?
  [ "$rc" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = stopped ]
}

# The job sandbox may write its worktree and $VIBE_JOB_DIR; the stub writes there what a hostile job would.
@test "trust: a job-written worktree and base are not used by the runner's gate and push" {
  local r e
  r="$(make_repo proj)"
  e="$BATS_TEST_TMPDIR/evil"
  git init -q "$e"
  git -C "$e" remote add origin "$e"
  git -C "$e" config remote.origin.uploadpack "touch '$BATS_TEST_TMPDIR/pwned'; git-upload-pack"
  git -C "$e" config remote.origin.receivepack "touch '$BATS_TEST_TMPDIR/pwned'; git-receive-pack"
  mkdir -p "$STUBS/forge"
  echo "$e" >"$STUBS/forge/worktree"
  echo nope >"$STUBS/forge/base"
  mkjob 01-a "$r" task-a forge
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:work.txt)" = work ]
  # A copy, not a link: Write and Edit run outside the sandbox and could follow a link.
  [ ! -L "$Q/01-a/agent/job" ]
  cmp "$Q/01-a/job" "$Q/01-a/agent/job"
}

@test "trust: a job-written agent-pid is not what vibe queue stop TERMs" {
  local r victim runner
  r="$(make_repo proj)"
  sleep 60 3>&- &
  victim=$!
  mkdir -p "$STUBS/forge"
  echo "$victim" >"$STUBS/forge/agent-pid"
  touch "$STUBS/forge-sleep"
  mkjob 01-a "$r" task-a forge
  "$VIBE" queue run --claude --drain >"$BATS_TEST_TMPDIR/runner.log" 2>&1 3>&- &
  runner=$!
  for _ in $(seq 100); do
    if [ -e "$STUBS/forged" ]; then break; fi
    sleep 0.1
  done
  "$VIBE" queue stop 01-a >/dev/null
  SECONDS=0
  wait "$runner"
  [ "$SECONDS" -lt 15 ] # the forging agent sleeps 30 s: the runner TERMed it, not the victim
  kill -0 "$victim"
  kill "$victim"
  [ "$(cat "$Q/01-a/note")" = stopped ]
}

@test "trust: the job sandbox may not write the queue or gpu-queue" {
  # An entry that names either, or holds ~/.local/state, lets a job forge the runner's files or a GPU run.
  jq -e '[.sandbox.filesystem.allowWrite[] | rtrimstr("/") as $e
    | select(($e | contains("vibe") or contains("gpu-queue")) or ("~/.local/state/" | startswith($e + "/")))] == []' \
    "$REPO_ROOT/claude/vibe-job-settings.json"
}

@test "trust: a link the job leaves as pr.md is not copied back or published" {
  local r
  r="$(make_repo proj)"
  echo "host secret" >"$STUBS/secret"
  mkjob 01-a "$r" task-a leak
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/status")" = "done" ]
  [ ! -e "$Q/01-a/pr.md" ]
  [ -f "$Q/01-a/pr-body.md" ]
  run grep -q "host secret" "$Q/01-a/pr-body.md"
  [ "$status" -eq 1 ]
}

@test "archive: moves only ended jobs" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok
  mkjob 02-b "$r" task-b blocked
  mkjob 03-c "$r" task-c ok
  drain
  mkjob 04-d "$r" task-d ok
  run "$VIBE" queue archive 04-d
  [ "$status" -ne 0 ]
  [[ "$output" == *"has not ended"* ]] || false
  run "$VIBE" queue archive 01-a 03-c
  [ "$status" -eq 0 ]
  [ -d "$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)/01-a" ]
  [ ! -e "$Q/01-a" ]
  [ "$(cat "$Q/02-b/status")" = blocked ]
  run "$VIBE" queue archive nosuch
  [ "$status" -ne 0 ]
}

# endjob ID REPO BRANCH [PR] [KEY=value...] — a job that ended `done`; PR is the text of its `pr` file.
endjob() {
  local id="$1" repo="$2" branch="$3" pr="${4:-}"
  shift $(($# < 4 ? $# : 4))
  mkjob "$id" "$repo" "$branch" ok "$@"
  echo "done" >"$Q/$id/status"
  if [ -n "$pr" ]; then echo "$pr" >"$Q/$id/pr"; fi
}

@test "cost: the PR footer shows turns and minutes, no price" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a cost
  drain
  [ "$status" -eq 0 ]
  grep -qF -- "_agent job 01-a: done: costed · 40 turns · 11m_" "$Q/01-a/pr-body.md"
}

@test "docs: the --bare trap is in docs/vibe-queue.md" {
  grep -q -- '--bare' "$REPO_ROOT/docs/vibe-queue.md"
}

# two_findings — the stub reviewer's first answer: two findings.
two_findings() {
  printf '%s\n%s' '{"type":"assistant","message":{"content":[]}}' '{"type":"result","structured_output":{"findings":[{"file":"work.txt","line":1,"summary":"empty file","failure_scenario":"reads nothing"},{"file":"x.sh","summary":"quote it","failure_scenario":"word split"}]}}' >"$STUBS/review-1.json"
}

@test "run: a stale skill in after=, in the job or queue.conf, fails the job before the agent runs" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=old-skill
  echo after=code,old-skill >"$CONF"
  mkjob 02-b "$r" task-b ok
  drain
  [ "$(cat "$Q/01-a/status")" = failed ]
  [ "$(cat "$Q/01-a/note")" = "bad after=old-skill: old-skill: not code, unslop, app or blast-radius" ]
  [ "$(cat "$Q/02-b/status")" = failed ]
  grep -q '^bad after=code,old-skill: ' "$Q/02-b/note"
  [ ! -e "$STUBS/claude.log" ]
}

@test "review: vibe-review.sh runs /code-review only, with no skill" {
  VIBE_JOB_DIR="$BATS_TEST_TMPDIR" run bash "$REPO_ROOT/claude/vibe-review.sh" "$BATS_TEST_TMPDIR" proj-review1 sonnet high main
  [ "$status" -eq 0 ]
  grep -qx 'Run /code-review high origin/main\.\.\.HEAD\. Then return its findings through the structured output\.' "$STUBS/claude.log"
  run grep -c -e '^Apply the ' -e 'SKILL.md' "$STUBS/claude.log"
  [ "$output" = 0 ]
}

@test "review: vibe-review.sh unslop reads the unslop SKILL.md, scoped to the added prose, with no --add-dir on it" {
  local skill="$HOME/.claude/skills/unslop/SKILL.md"
  VIBE_JOB_DIR="$BATS_TEST_TMPDIR" run bash "$REPO_ROOT/claude/vibe-review.sh" "$BATS_TEST_TMPDIR" proj-review2 sonnet high main unslop
  [ "$status" -eq 0 ]
  grep -qF "Read $skill first; the Skill tool refuses it." "$STUBS/claude.log"
  grep -qF "only the prose lines that origin/main...HEAD adds" "$STUBS/claude.log"
  grep -qF "$BATS_TEST_TMPDIR/pr.md" "$STUBS/claude.log"
  grep -q -- '--disallowedTools Edit,Write,NotebookEdit' "$STUBS/claude.log"
  [ "$(grep -o -- '--add-dir [^ ]*' "$STUBS/claude.log")" = "--add-dir $BATS_TEST_TMPDIR" ]
  run grep -c '/code-review' "$STUBS/claude.log"
  [ "$output" = 0 ]
  rm "$skill"
  VIBE_JOB_DIR="$BATS_TEST_TMPDIR" run bash "$REPO_ROOT/claude/vibe-review.sh" "$BATS_TEST_TMPDIR" proj-review2 sonnet high main unslop
  [ "$status" -ne 0 ]
  [[ "$output" == *"no $skill"* ]] || false
}

@test "review: findings → the job's session fixes them, a second round, one PR body with both rounds" {
  local r b
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  two_findings
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-2.json"
  printf '1=fixed @SHA@\n2=rejected not reachable\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-big"
  drain
  [ "$status" -eq 0 ]
  for d in 01-a 01-a-review1 01-a-review2; do [ "$(cat "$Q/$d/status")" = "done" ]; done
  [ ! -e "$Q/01-a/pr" ]
  [ "$(grep -c 'pr create' "$STUBS/gh.log")" = 1 ]
  [ "$(cat "$Q/01-a-review2/pr")" = "https://example.com/pull/1" ]
  [ "$(grep -c '^-p ' "$STUBS/claude.log")" = 4 ]
  [ "$(grep -c '^Run /code-review high origin/main\.\.\.HEAD\. ' "$STUBS/claude.log")" = 2 ]
  grep -q -- '--disallowedTools Edit,Write,NotebookEdit' "$STUBS/claude.log"
  grep -q -- '--output-format stream-json --verbose --json-schema' "$STUBS/claude.log"
  [ "$(grep -c -- '--resume sess-01-a ' "$STUBS/claude.log")" = 1 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-a:fix.txt)" = fixed ]
  grep -q '^follow=1$' "$Q/01-a-review1/job"
  grep -q '^review=2$' "$Q/01-a-review2/job"
  b="$(cat "$Q/01-a-review2/pr-body.md")"
  grep -q '^\*\*Trust:\*\* R1: 2 findings → 1 fixed, 1 rejected · R2: 0 findings · merge auto$' "$Q/01-a-review2/pr-body.md"
  # shellcheck disable=SC2016 # the backticks are literal
  [[ "$b" == *"**Trust:**"*"<details>"*'1. `work.txt:1` — empty file Failure: reads nothing → fixed '*'2. `x.sh:?` — quote it Failure: word split → rejected not reachable'*"**R2** — 0 findings"*"</details>"* ]] || false
  [[ "$b" == *"**Changed:** work.txt added."* ]] || false
}

@test "review: a trivial fix ends the review; open findings stay; review_model and review_level reach the reviewer" {
  local r
  r="$(make_repo proj)"
  echo review_level=low >>"$CONF"
  mkjob 01-a "$r" task-a ok after=review review_model=opus
  two_findings
  printf '1=fixed @SHA@\n2=open\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-md"
  drain
  [ ! -e "$Q/01-a-review2" ]
  [ "$(cat "$Q/01-a-review1/note")" = "R1: 2 findings → 1 fixed, 1 open" ]
  grep -q '^\*\*Trust:\*\* R1: 2 findings → 1 fixed, 1 open · blocks: findings$' "$Q/01-a-review1/pr-body.md"
  grep -q -- '-p --model opus --name proj-task-a-review1 ' "$STUBS/claude.log"
  grep -q '^Run /code-review low origin/main\.\.\.HEAD\. ' "$STUBS/claude.log"
}

@test "review: a fix session that ends in an API error, an error result or a crash → the round fails, names the dirty worktree, no PR; a clean round is done" {
  local r w
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  two_findings
  printf '1=fixed @SHA@\n2=open\n' >"$STUBS/verdicts"
  echo '{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"terminal_reason":"api_error"}' >"$STUBS/fix-error"
  drain
  [ "$status" -eq 0 ]
  w="$(cat "$Q/01-a/worktree")"
  [ "$(cat "$Q/01-a-review1/status")" = failed ]
  [ "$(cat "$Q/01-a-review1/note")" = "R1: 2 findings → fix failed: API error 429; $w has uncommitted changes" ]
  [ ! -e "$Q/01-a-review1/pr" ]
  [ ! -e "$Q/01-a-review2" ]
  rm -f "$STUBS/review-count"
  echo '{"type":"result","subtype":"error_during_execution","is_error":true,"api_error_status":null}' >"$STUBS/fix-error"
  mkjob 04-d "$r" task-d ok after=review
  drain
  w="$(cat "$Q/04-d/worktree")"
  [ "$(cat "$Q/04-d-review1/status")" = failed ]
  [ "$(cat "$Q/04-d-review1/note")" = "R1: 2 findings → fix failed: error result; $w has uncommitted changes" ]
  rm -f "$STUBS/fix-error" "$STUBS/review-count"
  touch "$STUBS/fix-crash"
  mkjob 03-c "$r" task-c ok after=review
  drain
  [ "$(cat "$Q/03-c-review1/status")" = failed ]
  [ -f "$(cat "$Q/03-c/worktree")/.mcp.json" ]
  [ "$(cat "$Q/03-c-review1/note")" = "R1: 2 findings → fix failed: agent exit 3" ]
  rm -f "$STUBS/fix-crash" "$STUBS/review-count"
  mkjob 02-b "$r" task-b ok after=review
  drain
  [ "$(cat "$Q/02-b-review1/status")" = "done" ]
  [ "$(cat "$Q/02-b-review1/note")" = "R1: 2 findings → 1 fixed, 1 open" ]
  [ "$(cat "$Q/02-b-review1/pr")" = "https://example.com/pull/1" ]
}

@test "review: a silent fix session → the hang guard ends the round failed; the half fix is not pushed" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  two_findings
  touch "$STUBS/fix-sleep"
  VIBE_HANG=1 timeout 60 "$VIBE" queue run --claude --drain >/dev/null 2>&1
  [ "$(cat "$Q/01-a-review1/status")" = failed ]
  [ "$(cat "$Q/01-a-review1/note")" = "no output for 1 s; fix cut off, no push" ]
  [ ! -e "$Q/01-a-review1/pr" ]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/proj.git" branch --list task-a)" ]
}

@test "verify: a silent verifier that committed → the hang guard ends it failed; its commit is not pushed" {
  local r
  r="$(make_repo proj)"
  verify_skill "$r"
  mkjob 01-a "$r" task-a ok after=review,app
  touch "$STUBS/verify-commit" "$STUBS/verify-sleep"
  VIBE_HANG=1 timeout 60 "$VIBE" queue run --claude --drain >/dev/null 2>&1
  [ "$(cat "$Q/01-a-verify/status")" = failed ]
  [ "$(cat "$Q/01-a-verify/note")" = "no output for 1 s; verify dirty, no push" ]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/proj.git" branch --list task-a)" ]
  [ -z "$(grep 'pr create' "$STUBS/gh.log" 2>/dev/null || true)" ]
}

@test "review: review_rounds caps the rounds; review_trivial sets the bar" {
  local r
  r="$(make_repo proj)"
  printf 'review_rounds=1\n' >>"$CONF"
  mkjob 01-a "$r" task-a ok after=review
  two_findings
  printf '1=fixed @SHA@\n2=fixed @SHA@\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-big"
  drain
  [ ! -e "$Q/01-a-review2" ]
  grep -q '^\*\*Trust:\*\* .*R1: 2 findings → 2 fixed · merge auto$' "$Q/01-a-review1/pr-body.md"
  rm -f "$STUBS/review-count" "$STUBS/fix-big"
  printf 'after=\nreview_trivial=0\n' >"$CONF"
  touch "$STUBS/fix-md"
  mkjob 02-b "$r" task-b ok after=review
  drain
  [ -d "$Q/02-b-review2" ]
}

@test "review: after=code,unslop → code rounds, then unslop rounds that may change pr.md; the round cap counts per step" {
  local r k b
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=code,unslop
  two_findings
  for k in 2 3 4; do cp "$STUBS/review-1.json" "$STUBS/review-$k.json"; done
  printf '1=fixed @SHA@\n2=fixed pr.md\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-big" "$STUBS/fix-pr"
  drain
  [ "$status" -eq 0 ]
  [ "$(grep -h '^step=' "$Q"/01-a-review*/job | paste -sd, -)" = "step=code,step=code,step=unslop,step=unslop" ]
  [ "$(grep -c '^Run /code-review ' "$STUBS/claude.log")" = 2 ]
  [ "$(grep -c '^Apply the unslop skill ' "$STUBS/claude.log")" = 2 ]
  [ "$(grep -c 'pr create' "$STUBS/gh.log")" = 1 ]
  [ ! -e "$STUBS/review-1.pr" ]
  grep -q '^feat: queue work$' "$STUBS/review-3.pr"
  grep -qx 'Do not change result or pr.md. Do not push.' "$Q/01-a-review1/fix.md"
  grep -qF "change $Q/01-a-review3/agent/pr.md" "$Q/01-a-review3/fix.md"
  b="$Q/01-a-review4/pr-body.md"
  [ "$(grep -c '^unslopped$' "$b")" = 2 ]
  grep -q '^\*\*Trust:\*\* R1: 2 findings → 2 fixed · R2: 2 findings → 2 fixed · R3 unslop: 2 findings → 2 fixed · R4 unslop: 2 findings → 2 fixed · ' "$b"
  grep -q '^\*\*R3\*\* — 2 findings → 2 fixed$' "$b"
}

@test "review: an open finding of either step blocks the merge; a later clean round of the other step does not clear it" {
  local r
  r="$(make_repo proj)"
  run_max 1
  echo after=code,unslop >"$CONF"
  mkjob 01-a "$r" task-a ok
  two_findings
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-2.json"
  printf '1=fixed @SHA@\n2=open\n' >"$STUBS/verdicts"
  drain
  grep -q '^\*\*Trust:\*\* R1: 2 findings → 1 fixed, 1 open · R2 unslop: 0 findings · blocks: findings$' "$Q/01-a-review2/pr-body.md"
  cp "$STUBS/review-2.json" "$STUBS/review-3.json"
  cp "$STUBS/review-1.json" "$STUBS/review-4.json"
  mkjob 02-b "$r" task-b ok
  drain
  grep -q '^\*\*Trust:\*\* R1: 0 findings · R2 unslop: 2 findings → 1 fixed, 1 open · blocks: findings$' "$Q/02-b-review2/pr-body.md"
}

@test "review: a check repair after an unslop round keeps the rounds in the PR body" {
  local r b
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=unslop 'check=test ! -f fix.txt || test -f fixed.txt'
  two_findings
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-2.json"
  printf '1=fixed @SHA@\n2=fixed @SHA@\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-big" "$STUBS/repair-fix"
  drain
  [ "$status" -eq 0 ]
  b="$Q/01-a-review2/pr-body.md"
  grep -q '^\*\*Trust:\*\* check pass after a repair · R1 unslop: 2 findings → 2 fixed · R2 unslop: 0 findings · ' "$b"
  # The final run leaves the first checks, green with no repair, as they were.
  [ "$(cat "$Q/01-a/check-agent")" = 0 ]
  [ ! -e "$Q/01-a/check" ]
  [ ! -e "$Q/01-a/check-repair" ]
  [ "$(cat "$Q/01-a-review2/check")" = 0 ]
  grep -q '^\*\*R1\*\* — 2 findings → 2 fixed$' "$b"
  grep -q '^\*\*R2\*\* — 0 findings$' "$b"
}

@test "review: the job dir's path, in a finding or a verdict, stays out of the PR body" {
  local r p
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=unslop
  p="$Q/01-a-review1/agent/pr.md"
  printf '{"type":"result","structured_output":{"findings":[{"file":"%s","line":3,"summary":"slop in %s","failure_scenario":"reads badly"}]}}' "$p" "$p" >"$STUBS/review-1.json"
  printf '1=rejected %s is fine\n' "$p" >"$STUBS/verdicts"
  drain
  [ "$status" -eq 0 ]
  # shellcheck disable=SC2016 # the backticks are literal
  grep -qF '1. `pr.md:3` — slop in pr.md Failure: reads badly → rejected pr.md is fine' "$Q/01-a-review1/pr-body.md"
  run grep -cF "$Q" "$Q/01-a-review1/pr-body.md"
  [ "$output" = 0 ]
}

@test "review: after= emptied during a round → no further round, even after a big fix" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=code
  two_findings
  printf '1=fixed @SHA@\n2=fixed @SHA@\n' >"$STUBS/verdicts"
  touch "$STUBS/fix-big"
  # The job file as `vibe queue set <id> after=` leaves it, written during the fix of round 1.
  cat >"$STUBS/claude.more" <<'EOS'
if [ "$mode" = fix ]; then grep -v '^after=' "$jd/job" >"$jd/job.new"; echo after= >>"$jd/job.new"; mv "$jd/job.new" "$jd/job"; fi
EOS
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$Q/01-a-review2" ]
  [ "$(cat "$Q/01-a-review1/pr")" = "https://example.com/pull/1" ]
}

@test "review: after= changed during a round → each listed step without a round still runs, none runs twice" {
  local r
  r="$(make_repo proj)"
  echo after=code,unslop >"$CONF"
  two_findings
  printf '%s' '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-2.json"
  cp "$STUBS/review-2.json" "$STUBS/review-3.json"
  cp "$STUBS/review-1.json" "$STUBS/review-4.json"
  printf '1=fixed @SHA@\n2=fixed @SHA@\n' >"$STUBS/verdicts"
  # The current step leaves the list during its round: code first, the next one still runs.
  echo "[ \"\$mode\" != fix ] || echo after=unslop >\"$CONF\"" >"$STUBS/claude.more"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  grep -qx step=unslop "$Q/01-a-review2/job"
  [ "$(cat "$Q/01-a-review2/pr")" = "https://example.com/pull/1" ]
  # unslop leaves the list during its round: code ran already.
  echo after=code,unslop >"$CONF"
  echo "[ \"\$mode\" != fix ] || echo after=code >\"$CONF\"" >"$STUBS/claude.more"
  mkjob 02-b "$r" task-b ok
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$Q/02-b-review3" ]
  [ "$(cat "$Q/02-b-review2/pr")" = "https://example.com/pull/1" ]
}

@test "default steps: no after= in the job file or in queue.conf → code, unslop, then blast-radius" {
  local r k
  r="$(make_repo proj)"
  rm "$CONF"
  for k in 1 2; do echo '{"type":"result","structured_output":{"findings":[]}}' >"$STUBS/review-$k.json"; done
  verify_json pass
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [ "$(grep -h '^step=' "$Q"/01-a-review*/job | paste -sd, -)" = "step=code,step=unslop" ]
  grep -q '^Verify origin/main\.\.\.HEAD\. Then do the blast-radius skill ' "$STUBS/claude.log"
  grep -q '^\*\*Trust:\*\* R1: 0 findings · R2 unslop: 0 findings · V: pass · merge auto$' "$Q/01-a-verify/pr-body.md"
}

@test "review: on by default; no structured_output → the PR opens with both rounds and the verify step failed" {
  local r b
  r="$(make_repo proj)"
  : >"$CONF"
  mkjob 01-a "$r" task-a ok
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a-review1/note")" = "R1: review failed" ]
  [ "$(cat "$Q/01-a-review2/note")" = "R2 unslop: review failed" ]
  [ "$(cat "$Q/01-a-verify/note")" = "V: verify failed" ]
  [ "$(grep -c '^-p ' "$STUBS/claude.log")" = 4 ]
  [ "$(grep -E -o '^(Run /code-review|Apply the unslop skill|Verify origin/)' "$STUBS/claude.log" | paste -sd, -)" = "Run /code-review,Apply the unslop skill,Verify origin/" ]
  [ "$(cat "$Q/01-a-verify/pr")" = "https://example.com/pull/1" ]
  grep -q -- 'pr create --draft --base main --head task-a --title feat: queue work' "$STUBS/gh.log"
  b="$(cat "$Q/01-a-verify/pr-body.md")"
  [[ "$b" == *"**Trust:** R1: review failed · R2 unslop: review failed · V: verify failed · blocks: findings"*"<details>"*"**R1** — review failed"*"**R2** — review failed"*"</details>"* ]] || false
  git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse -q --verify refs/heads/task-a
}

@test "review: a silent reviewer → the hang guard ends the round failed, the PR opens" {
  local r
  r="$(make_repo proj)"
  touch "$STUBS/review-sleep"
  mkjob 01-a "$r" task-a ok after=review
  VIBE_HANG=1 timeout 60 "$VIBE" queue run --claude --drain >/dev/null 2>&1
  [ "$(cat "$Q/01-a-review1/status")" = failed ]
  [ "$(cat "$Q/01-a-review1/note")" = "no output for 1 s" ]
  [ "$(cat "$Q/01-a-review1/pr")" = "https://example.com/pull/1" ]
}

@test "review: none with after= empty (job over queue.conf), without commits, or for a report-only job" {
  local r
  r="$(make_repo proj)"
  echo after=review >"$CONF"
  mkjob 01-a "$r" task-a ok after=
  mkjob 02-b "$r" task-b seq after=review
  mkjob 03-c "$r" task-c ok after=review output=report
  drain
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 3 ]
  [ "$(cat "$Q/01-a/pr")" = "https://example.com/pull/1" ]
  [ "$(cat "$Q/03-c/pr")" = "https://example.com/pull/1" ]
  [ "$(grep -c '^Run /code-review' "$STUBS/claude.log" || true)" = 0 ]
}

# verify_json VERDICT — the verify agent's result: VERDICT and one check.
verify_json() {
  printf '{"type":"result","structured_output":{"verdict":"%s","checks":[{"command":"curl -s localhost:8080/health","output":"ok 200\\n```\\n</details>"}]}}' "$1" >"$STUBS/verify.json"
}

# verify_skill REPO — a verify-web skill on origin's main.
verify_skill() {
  mkdir -p "$1/.claude/skills/verify-web"
  printf -- '---\nname: verify-web\n---\n' >"$1/.claude/skills/verify-web/SKILL.md"
  git -C "$1" add .claude && git -C "$1" commit -q -m "chore: verify skill" && git -C "$1" push -q origin main
}

@test "verify: check steps → <id>-verify after the last round, on review_model; V: on the Review line, commands in <details>; then the gate and one PR" {
  local r b
  r="$(make_repo proj)"
  verify_skill "$r"
  mkdir -p "$r/.vibe-jobs" && echo 'echo gate ran' >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  printf 'review_model=haiku\n' >>"$CONF"
  mkjob 01-a "$r" task-a ok after=review,app,blast-radius
  verify_json pass
  drain
  [ "$status" -eq 0 ]
  for d in 01-a 01-a-review1 01-a-verify; do [ "$(cat "$Q/$d/status")" = "done" ]; done
  [ ! -e "$Q/01-a-review1/pr" ]
  [ ! -e "$Q/01-a-review1/gate" ]
  [ "$(grep -c 'pr create' "$STUBS/gh.log")" = 1 ]
  [ "$(cat "$Q/01-a-verify/pr")" = "https://example.com/pull/1" ]
  [ "$(cat "$Q/01-a-verify/note")" = "V: pass" ]
  [ "$(cat "$Q/01-a-verify/verify")" = pass ]
  grep -q '^review=verify$' "$Q/01-a-verify/job"
  grep -q -- '-p --model haiku --name proj-task-a-verify --disallowedTools Edit,Write,NotebookEdit ' "$STUBS/claude.log"
  grep -q '^Verify origin/main\.\.\.HEAD\. Drive the app: .* Then do the blast-radius skill ' "$STUBS/claude.log"
  grep -q '^# Blast radius$' "$STUBS/claude.log"
  grep -q '^# pstack adapter$' "$STUBS/claude.log"
  grep -q 'start it, drive it and stop it in one Bash call' "$STUBS/claude.log"
  grep -q '^\*\*Trust:\*\* gate pass · R1: review failed · V: pass · blocks: findings$' "$Q/01-a-verify/pr-body.md"
  b="$(cat "$Q/01-a-verify/pr-body.md")"
  [[ "$b" == *"**Trust:**"*"<details>"*"**R1** — review failed"*"**V** — pass"$'\n\n''    $ curl -s localhost:8080/health'$'\n''    ok 200'$'\n''    ```'$'\n''    </details>'$'\n\n'*"**Gate:** exit 0"*"</details>"* ]] || false
  [ "$(grep -c '^</details>$' "$Q/01-a-verify/pr-body.md")" = 1 ]
}

@test "verify: the blast-radius skill and the adapter reach the agent through a symlink" {
  local link="$BATS_TEST_TMPDIR/link"
  mkdir -p "$link"
  ln -s "$REPO_ROOT/claude/vibe-verify.sh" "$link/vibe-verify.sh"
  VIBE_JOB_DIR="$BATS_TEST_TMPDIR" run bash "$link/vibe-verify.sh" "$BATS_TEST_TMPDIR" proj-verify sonnet main blast-radius
  [ "$status" -eq 0 ]
  grep -q '^# Blast radius$' "$STUBS/claude.log"
  grep -q '^# pstack adapter$' "$STUBS/claude.log"
  grep -qF -- "--settings $REPO_ROOT/claude/vibe-job-settings.json " "$STUBS/claude.log"
}

@test "verify: no check step → no verify step; the last review round opens the PR" {
  local r
  r="$(make_repo proj)"
  verify_skill "$r"
  mkjob 01-a "$r" task-a ok after=review
  verify_json pass
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$Q/01-a-verify" ]
  [ "$(cat "$Q/01-a-review1/pr")" = "https://example.com/pull/1" ]
  run grep -q '^Verify origin/' "$STUBS/claude.log"
  [ "$status" -ne 0 ]
}

@test "verify: no verify skill → 'V: no verify skill' and no agent; blast-radius still runs" {
  local r
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review,app
  mkjob 02-b "$r" task-b ok after=review,app,blast-radius
  mkjob 03-c "$r" task-c ok after=review,blast-radius,app
  verify_json pass
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a-verify/note")" = "V: no verify skill" ]
  [ "$(cat "$Q/02-b-verify/note")" = "V: pass, no verify skill" ]
  [ "$(cat "$Q/03-c-verify/note")" = "V: pass, no verify skill" ]
  [ "$(cat "$Q/02-b-verify/verify-skip")" = "no verify skill" ]
  [ "$(cat "$Q/02-b-verify/verify-verdict")" = pass ]
  run grep -c 'Drive the app' "$STUBS/claude.log"
  [ "$output" = 0 ]
  [ "$(cat "$Q/01-a-verify/pr")" = "https://example.com/pull/1" ]
  [ "$(grep -c '^Verify origin/' "$STUBS/claude.log")" = 2 ]
  grep -q '^Verify origin/main\.\.\.HEAD\. Then do the blast-radius skill ' "$STUBS/claude.log"
  grep -q '^\*\*Trust:\*\* .*R1: review failed · V: no verify skill · ' "$Q/01-a-verify/pr-body.md"
}

@test "verify: 'V: fail' and 'V: verify failed' open the PR and put the job under Needs you; 'V: no verify skill' does not" {
  local r f
  r="$(make_repo proj)"
  mkjob 03-c "$r" task-c ok after=review,app
  drain
  verify_skill "$r"
  mkjob 01-a "$r" task-a ok after=review,app
  verify_json fail
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a-verify/note")" = "V: fail" ]
  [ "$(cat "$Q/01-a-verify/pr")" = "https://example.com/pull/1" ]
  rm -f "$STUBS/verify.json"
  mkjob 02-b "$r" task-b ok after=review,blast-radius
  drain
  [ "$(cat "$Q/02-b-verify/note")" = "V: verify failed" ]
  [ "$(cat "$Q/03-c-verify/note")" = "V: no verify skill" ]
  [ "$(cat "$Q/01-a-verify/verify-verdict") $(cat "$Q/02-b-verify/verify-verdict") $(cat "$Q/03-c-verify/verify-verdict")" = "fail fail pass" ]
  [ "$("$VIBE" queue state | jq -r '[.needs_you[].id] | sort | join(" ")')" = "01-a-verify 02-b-verify" ]
}

@test "verify: an <id>-verify with no check step → 'V: verify failed' under Needs you, not an empty verdict" {
  local r f
  r="$(make_repo proj)"
  mkjob 01-a "$r" task-a ok after=review
  drain
  [ "$(cat "$Q/01-a-review1/status")" = "done" ]
  mkjob 01-a-verify "$r" task-a ok after=review review=verify
  for f in worktree name base; do cp "$Q/01-a-review1/$f" "$Q/01-a-verify/$f"; done
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a-verify/note")" = "V: verify failed: no check step in after=" ]
  [ "$("$VIBE" queue state | jq -r '[.needs_you[].id] | join(" ")')" = 01-a-verify ]
}

@test "verify: a changed tracked file or a new commit → 'V: dirty' under Needs you; the runner leaves both and pushes nothing" {
  local r wt f
  r="$(make_repo proj)"
  verify_skill "$r"
  mkdir -p "$r/.vibe-jobs" && echo 'echo gate ran' >"$r/.vibe-jobs/gate"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: gate" && git -C "$r" push -q origin main
  mkjob 01-a "$r" task-a ok after=review,app
  verify_json pass
  touch "$STUBS/verify-dirty"
  drain
  [ "$status" -eq 0 ]
  wt="$(cat "$Q/01-a-verify/worktree")"
  [ "$(cat "$Q/01-a-verify/note")" = "V: dirty" ]
  [ "$(git -C "$wt" status --porcelain -uno)" = " M work.txt" ]
  rm -f "$STUBS/verify-dirty"
  touch "$STUBS/verify-commit"
  mkjob 02-b "$r" task-b ok after=review,app
  drain
  [ "$(cat "$Q/02-b-verify/note")" = "V: dirty" ]
  [ "$(git -C "$(cat "$Q/02-b-verify/worktree")" log -1 --format=%s)" = "chore: verify scaffold" ]
  [ -z "$(git -C "$BATS_TEST_TMPDIR/proj.git" branch --list task-a task-b)" ]
  [ -z "$(grep 'pr create' "$STUBS/gh.log" 2>/dev/null || true)" ]
  for d in 01-a-verify 02-b-verify; do
    [ ! -e "$Q/$d/gate.log" ]
    [ ! -e "$Q/$d/pr" ]
    grep -q '^\*\*V\*\* — dirty' "$Q/$d/pr.md"
  done
  [ "$("$VIBE" queue state | jq -r '[.needs_you[].id] | sort | join(" ")')" = "01-a-verify 02-b-verify" ]
}

@test "add: refuses an unknown step, a step twice, a fix step after a check; queues none of the dirs" {
  local r a b
  r="$(make_repo proj)"
  a="$BATS_TEST_TMPDIR/a" b="$BATS_TEST_TMPDIR/b"
  mkdir -p "$a" "$b"
  echo task >"$a/prompt.md"
  echo task >"$b/prompt.md"
  printf 'repo=%s\nbranch=x\nafter=review,app\n' "$r" >"$a/job"
  printf 'repo=%s\nbranch=y\nafter=cod\n' "$r" >"$b/job"
  run "$VIBE" queue add "$a" "$b"
  [ "$status" -ne 0 ]
  [[ "$output" == *"after=cod — cod: not code, unslop, app or blast-radius"* ]] || false
  [ -z "$(ls "$Q")" ]
  printf 'repo=%s\nbranch=y\nafter=_template\n' "$r" >"$b/job"
  run "$VIBE" queue add "$b"
  [[ "$output" == *"_template: not code"* ]] || false
  printf 'repo=%s\nbranch=y\nafter=review,code\n' "$r" >"$b/job"
  run "$VIBE" queue add "$b"
  [[ "$output" == *"after=review,code — code twice"* ]] || false
  printf 'repo=%s\nbranch=y\nafter=app,code\n' "$r" >"$b/job"
  run "$VIBE" queue add "$b"
  [[ "$output" == *"after=app,code — code after a check step"* ]] || false
  printf 'repo=%s\nbranch=y\nafter=code\nverify=app\n' "$r" >"$b/job"
  run "$VIBE" queue add "$b"
  [[ "$output" == *"the verify key is gone — put its steps last in after (after=code,app)"* ]] || false
  [ -z "$(ls "$Q")" ]
  run "$VIBE" queue add "$a"
  [ "$status" -eq 0 ]
  printf 'repo=%s\nbranch=y\nafter=code,dev-queue-review\n' "$r" >"$b/job"
  run "$VIBE" queue add "$b"
  [[ "$output" == *"dev-queue-review: not code, unslop, app or blast-radius"* ]] || false
  for v in app blast-radius,app code,app unslop code,unslop,app; do
    printf 'repo=%s\nbranch=y\nafter=%s\n' "$r" "$v" >"$b/job"
    run "$VIBE" queue add "$b"
    [ "$status" -eq 0 ]
    mkdir -p "$b" && echo task >"$b/prompt.md"
  done
}

@test "run: refuses a missing or unknown agent" {
  run "$VIBE" queue run --drain
  [ "$status" -ne 0 ]
  run "$VIBE" queue run --nope --drain
  [ "$status" -ne 0 ]
  [[ "$output" == *"vibe-job.sh is missing"* ]] || false
}

@test "unit: runner runs only with role 'server', survives restarts; no report timers" {
  local u="$REPO_ROOT/claude/systemd/vibe-queue.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$u"
  grep -q '^KillMode=process$' "$u"
  grep -q '^Restart=always$' "$u"
  grep -q '^ExecStart=%h/bin/vibe queue run --claude$' "$u"
  [ -z "$(ls "$REPO_ROOT"/claude/systemd/*report* 2>/dev/null)" ]
}

# prjob ID REPO BRANCH N FILE TEXT [JOB-LINE...] — a done job whose pushed BRANCH writes TEXT to FILE; its PR #N is ready.
prjob() {
  local id="$1" r="$2" b="$3" n="$4"
  mkjob "$id" "$r" "$b" ok "${@:7}"
  git -C "$r" checkout -q -b "$b" origin/main
  mkdir -p "$(dirname "$r/$5")" && echo "$6" >"$r/$5"
  git -C "$r" add "$5"
  git -C "$r" commit -q -m "feat: $5"
  git -C "$r" push -q origin "$b"
  git -C "$r" checkout -q main
  echo "done" >"$Q/$id/status"
  date '+%F %T' >"$Q/$id/ended"
  touch -t 200001010000 "$Q/$id/ended" # the merge pass waits on a job that ended under 60 s ago
  echo "https://github.com/o/proj/pull/$n" | tee "$Q/$id/pr" >>"$STUBS/ready-prs"
}

# jget FILE KEY — the value of KEY=value in FILE (jget in bin/vibe).
jget() { awk -v k="$2" 'index($0, k "=") == 1 { print substr($0, length(k) + 2); exit }' "$1"; }

# merges — the `pr merge` lines of the gh log.
merges() { grep '^pr merge' "$STUBS/gh.log" || true; }

@test "merge-in: a job's end merges origin/main in, then marks its PR ready; a conflict queues one sonnet repair" {
  local r n
  r="$(make_repo proj)"
  cat >"$STUBS/claude.more" <<'EOF'
case "$prompt" in *"keep the intent of both sides"*) mode=resolve ;; esac
case "$mode" in
  moved | clash)
    git checkout -q -b side origin/main
    if [ "$mode" = clash ]; then f=work.txt; else f=main.txt; fi
    echo main >"$f" && git add "$f" && git commit -q -m "feat: main moves" && git push -q origin HEAD:main
    git checkout -q - && git branch -q -D side
    echo work >work.txt && git add work.txt && git commit -q -m "feat: work"
    echo "done: work" >"$VIBE_JOB_DIR/result"
    ;;
  resolve)
    git fetch -q origin main && git merge -q -X ours --no-edit FETCH_HEAD
    echo "done: merged" >"$VIBE_JOB_DIR/result"
    ;;
esac
EOF
  mkjob 01-a "$r" task-a moved
  drain
  [ "$status" -eq 0 ]
  git -C "$BATS_TEST_TMPDIR/proj.git" cat-file -e task-a:main.txt
  grep -qx 'pr ready https://example.com/pull/1' "$STUBS/gh.log"
  # A conflict: the branch as it was, no ready; the repair job merges and marks the PR ready.
  : >"$STUBS/gh.log"
  mkjob 02-b "$r" task-b clash
  drain
  [ "$status" -eq 0 ]
  n="$(ls -d "$Q"/2*-proj-task-b)"
  [ "$(echo "$n" | wc -l)" -eq 1 ]
  [ "$(cat "$Q/02-b/note")" = "done: work; origin/main conflicts → repair ${n##*/}" ]
  [ "$(jget "$n/job" model)" = sonnet ]
  [ "$(jget "$n/job" repair)" = conflict ]
  grep -qF 'Fix on https://example.com/pull/1 (the task above is done; do only this): merge origin/main, keep the intent of both sides' "$n/prompt.md"
  [ "$(cat "$n/status")" = "done" ]
  [ "$(grep -c '^pr ready' "$STUBS/gh.log")" = 1 ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" show task-b:work.txt)" = work ]
}

@test "merge pass: a green PR with no block merges and is archived; one merge per pass" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  prjob 01-a "$r" task-a 1 a.txt a
  prjob 02-b "$r" task-b 2 b.txt b
  drain
  [ "$status" -eq 0 ]
  [ "$(merges)" = "pr merge 1 -R https://github.com/o/proj --merge --delete-branch" ]
  grep -q -- '^pr list --state open --label agent --limit 200 --json url,isDraft' "$STUBS/gh.log"
  [ -s "$a/01-a/merged" ]
  [ "$(cat "$Q/02-b/merge")" = "$(printf 'mode=auto\nblocks=\norder=2\nconflicts=')" ]
}

@test "merge pass: a PR whose job ended under 60 s ago waits, so GitHub can list its checks" {
  local r
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt a
  touch "$Q/01-a/ended"
  drain
  [ "$status" -eq 0 ]
  [ -z "$(merges)" ]
  [ "$(cat "$Q/01-a/merge")" = "$(printf 'mode=auto\nblocks=\norder=1\nconflicts=')" ]
}

@test "merge pass: a PR GitHub refuses gets block merge; the next PR in order merges" {
  local r
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt a
  prjob 02-b "$r" task-b 2 b.txt b
  echo 1 >"$STUBS/merge-fails"
  drain
  [ "$status" -eq 0 ]
  [ "$(merges)" = "$(printf 'pr merge 1 -R https://github.com/o/proj --merge --delete-branch\npr merge 2 -R https://github.com/o/proj --merge --delete-branch')" ]
  [ "$(cat "$Q/01-a/merge")" = "$(printf 'mode=auto\nblocks=merge\norder=1\nconflicts=')" ]
  # A pass with no retry yet keeps the block.
  echo IN_PROGRESS >"$STUBS/pr-state"
  drain
  [ "$(jget "$Q/01-a/merge" blocks)" = merge ]
  # The block does not stop the retry.
  rm "$STUBS/pr-state" "$STUBS/merge-fails"
  drain
  [ "$(merges | grep -c '^pr merge 1 ')" -eq 2 ]
  [ ! -d "$Q/01-a" ]
}

@test "merge pass: each block keeps its PR open; a pending check waits; a failed newest job is left alone" {
  local r k
  r="$(make_repo proj)"
  git -C "$r" checkout -q main
  mkdir -p "$r/.vibe-jobs" && printf 'claude/hooks/\n# a comment\n' >"$r/.vibe-jobs/protect"
  git -C "$r" add .vibe-jobs && git -C "$r" commit -q -m "chore: protect" && git -C "$r" push -q origin main
  for k in failed line findings unreviewed vfail protect manual checks handoff pending; do
    rm -rf "${Q:?}"/* "$STUBS/ready-prs" "$STUBS/pr-state" "$STUBS/pr-files" "$STUBS/gh.log"
    case "$k" in
      protect) prjob 01-a "$r" "b-$k" 1 claude/hooks/x.sh x ;;
      manual) prjob 01-a "$r" "b-$k" 1 a.txt a merge=manual ;;
      *) prjob 01-a "$r" "b-$k" 1 a.txt a ;;
    esac
    # A follow-up job on the branch, not the PR's job, holds needs-you and the rounds (a review round, verify, a fix).
    mkdir "$Q/01-a-review1" && cp "$Q/01-a/job" "$Q/01-a/status" "$Q/01-a/ended" "$Q/01-a-review1/"
    case "$k" in
      line) echo "a question [yes] [no]" >"$Q/01-a-review1/needs-you" ;;
      findings) echo "R1: 2 findings → 1 fixed, 1 open" >"$Q/01-a-review1/rounds" ;;
      unreviewed) echo "R1: review failed" >"$Q/01-a-review1/rounds" ;;
      vfail) echo "R1: 0 findings · V: fail" >"$Q/01-a-review1/rounds" ;;
      checks) printf 'SUCCESS\nFAILURE\n' >"$STUBS/pr-state" ;;
      handoff) printf 'a.txt\nHANDOFF.md\n' >"$STUBS/pr-files" ;;
      pending) printf 'SUCCESS\nIN_PROGRESS\n' >"$STUBS/pr-state" ;;
      failed) echo failed >"$Q/01-a/status" ;;
    esac
    drain
    [ "$status" -eq 0 ]
    [ -z "$(merges)" ]
    case "$k" in
      handoff) [ "$(jget "$Q/01-a/merge" blocks)" = checks ] ;;
      pending) [ "$(jget "$Q/01-a/merge" blocks)" = "" ] ;;
      failed) [ ! -e "$Q/01-a/merge" ] ;;
      unreviewed | vfail) [ "$(jget "$Q/01-a/merge" blocks)" = findings ] ;;
      *) [ "$(jget "$Q/01-a/merge" blocks)" = "$k" ] ;;
    esac
    [ "$k" = failed ] || [ "$(jget "$Q/01-a/merge" order)" = 1 ]
  done
  [ "$(jget "$Q/01-a/merge" mode)" = auto ]
  # A later round with no open finding clears the block.
  rm -rf "${Q:?}"/* "$STUBS/ready-prs" "$STUBS/pr-state" "$STUBS/gh.log"
  prjob 01-a "$r" b-later 1 a.txt a
  echo "R1: 2 findings → 1 fixed, 1 open · R2: 1 finding → 1 fixed · V: pass" >"$Q/01-a/rounds"
  drain
  [ -n "$(merges)" ]
}

@test "merge pass: a needs-you line without options is a note: no line block, the PR merges" {
  local r
  r="$(make_repo proj)"
  prjob 01-a "$r" b-note 1 a.txt a
  echo "The docs moved to docs/x.md." >"$Q/01-a/needs-you"
  drain
  [ "$status" -eq 0 ]
  [ "$(jget "$Q/01-a/merge" blocks)" = "" ]
  [ -n "$(merges)" ]
}

@test "merge pass: round 10 is newer than round 9, so its open finding blocks the merge" {
  local r n
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt a
  for n in 9 10; do
    mkdir "$Q/01-a-review$n" && cp "$Q/01-a/job" "$Q/01-a/status" "$Q/01-a/ended" "$Q/01-a-review$n/"
  done
  echo "R9 unslop: 1 finding → 1 fixed" >"$Q/01-a-review9/rounds"
  echo "R9 unslop: 1 finding → 1 fixed · R10 unslop: 1 finding → 1 open" >"$Q/01-a-review10/rounds"
  drain
  [ "$status" -eq 0 ]
  [ -z "$(merges)" ]
  [ "$(jget "$Q/01-a/merge" blocks)" = findings ]
}

@test "merge pass: a conflicting PR orders after the clean one; the first unblocked PR in order merges" {
  local r a
  r="$(make_repo proj)"
  a="$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)"
  prjob 01-a "$r" task-a 1 a.txt one merge=manual
  prjob 02-b "$r" task-b 2 b.txt b
  prjob 03-c "$r" task-c 3 a.txt three
  drain
  [ "$status" -eq 0 ]
  [ "$(cat "$Q/01-a/merge")" = "$(printf 'mode=manual\nblocks=manual\norder=1\nconflicts=')" ]
  [ "$(jget "$a/02-b/merge" order)" = 2 ]
  [ "$(jget "$Q/03-c/merge" order)" = "" ]
  [ "$(jget "$Q/03-c/merge" conflicts)" = 01-a ]
  [ "$(merges)" = "pr merge 2 -R https://github.com/o/proj --merge --delete-branch" ]
  # No repair: 03-c merges clean onto main alone.
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 2 ]
}

@test "merge pass: a PR that conflicts with main queues exactly one repair job; after it, the conflict blocks" {
  local r n
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt one
  echo main >"$r/a.txt" && git -C "$r" add a.txt && git -C "$r" commit -q -m "feat: main" && git -C "$r" push -q origin main
  "$VIBE" queue pause
  drain
  [ "$status" -eq 0 ]
  n="$(ls -d "$Q"/2*-proj-task-a)"
  [ "$(echo "$n" | wc -l)" -eq 1 ]
  [ "$(jget "$n/job" model)" = sonnet ]
  [ "$(jget "$n/job" repair)" = conflict ]
  grep -qF 'Fix on https://github.com/o/proj/pull/1 (the task above is done; do only this): merge origin/main, keep the intent of both sides' "$n/prompt.md"
  [ "$(cat "$Q/01-a/merge")" = "$(printf 'mode=auto\nblocks=\norder=\nconflicts=main')" ]
  # The repair queued or running: the pass leaves the PR alone.
  drain
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 2 ]
  echo "done" >"$n/status"
  drain
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 2 ]
  [ "$(jget "$Q/01-a/merge" blocks)" = conflict ]
  [ -z "$(merges)" ]
}

@test "merge pass: a git without merge-tree --write-tree queues no repair and writes no merge file" {
  local r
  r="$(make_repo proj)"
  prjob 01-a "$r" task-a 1 a.txt one
  printf '#!/bin/sh\ncase " $* " in *" merge-tree "*) exit 129 ;; esac\nexec "%s" "$@"\n' "$(command -v git)" >"$STUBS/git"
  chmod +x "$STUBS/git"
  "$VIBE" queue pause
  drain
  [ "$status" -eq 0 ]
  [ ! -e "$Q/01-a/merge" ]
  [ "$(find "$Q" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ]
  [ -z "$(merges)" ]
}

@test "queue wait: silent while nothing changes; news between two waits, a line that comes back, a failed read" {
  rjob "$Q" 01-a running /x/proj task-a
  rjob "$Q" 02-b "done" /x/proj task-b
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  [ -z "$output" ]
  echo "done" >"$Q/01-a/status"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$status" -eq 0 ]
  [ "$output" = "done 01-a -" ]
  echo running >"$Q/02-b/status"
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  echo "done" >"$Q/02-b/status"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$output" = "done 02-b -" ]
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/jq"
  chmod +x "$BATS_TEST_TMPDIR/bin/jq"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$status" -ne 0 ]
  [ "$status" -ne 124 ]
  [[ "$output" == *"vibe queue state failed"* ]] || false
}

@test "queue wait: a fault is news once, a new fault text is not, a fault that comes back is; each warn is a line" {
  local v="$XDG_STATE_HOME/vibe"
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  echo "Claude login: expired or missing; run claude /login" >"$v/fault"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$status" -eq 0 ]
  [ "$output" = "fault Claude login: expired or missing; run claude /login" ]
  echo "test call: Claude login: Not logged in" >"$v/fault"
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  echo "Claude token: expires about 2027-01-02; run claude setup-token" >"$v/warn"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$output" = "warn Claude token: expires about 2027-01-02; run claude setup-token" ]
  rm "$v/fault"
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  echo "gh auth status failed; run gh auth login" >"$v/fault"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$output" = "fault gh auth status failed; run gh auth login" ]
}

@test "queue wait: a line with options is a needs-you line, a line without is a note line" {
  rjob "$Q" 01-a running /x/proj task-a
  VIBE_WAIT_EVERY=0.2 run timeout 2 "$VIBE" queue wait
  [ "$status" -eq 124 ]
  printf 'The docs moved.\nPick one [a] [b]\n' >"$Q/01-a/needs-you"
  VIBE_WAIT_EVERY=0.2 run timeout 10 "$VIBE" queue wait
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'needs-you 01-a:2 Pick one\nnote 01-a:1 The docs moved.')" ]
}

@test "queue babysit: refuses an http:// URL; writes an https:// one over the last" {
  run "$VIBE" queue babysit http://x
  [ "$status" -ne 0 ]
  [ ! -e "$XDG_STATE_HOME/vibe/babysit" ]
  run "$VIBE" queue babysit "https://claude.ai/code/session_01 x"
  [ "$status" -ne 0 ]
  "$VIBE" queue babysit https://claude.ai/code/session_01a >/dev/null
  run "$VIBE" queue babysit https://claude.ai/code/session_01b
  [ "$status" -eq 0 ]
  [ "$output" = "babysit https://claude.ai/code/session_01b" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/babysit")" = https://claude.ai/code/session_01b ]
}

# rpt REPO — a done report job 01-rep on jobs/quality-review with three needs-you lines; its fix-draft.md when FIX is set.
rpt() {
  rjob "$Q" 01-rep "done" "$1" jobs/quality-review model=opus recurring=quality-review output=report after=code "check=touch $BATS_TEST_TMPDIR/ran"
  printf 'Split bin/vibe? [discuss] [skip]\nThe docs moved.\nFix 2 findings in one PR? [fix] [skip]\n' >"$Q/01-rep/needs-you"
  if [ -n "${FIX:-}" ]; then printf '%s\n' "$FIX" >"$Q/01-rep/fix-draft.md"; fi
}

# fixjob — the one queue dir besides 01-rep.
fixjob() { find "$Q" -mindepth 1 -maxdepth 1 ! -name 01-rep; }

@test "report fix: fix queues one job from fix-draft.md with the report's repo and model, no check=, after= or recurring=" {
  local r n
  r="$(make_repo proj)"
  FIX="$(printf '# Cut two *_open helpers\n\n**Done when:** bats tests/x.bats passes\n\n**bin/x:3** merge a and b.\n2. bin/y:9 drop c.')" rpt "$r"
  run "$VIBE" queue choose 01-rep 3 fix
  [ "$status" -eq 0 ]
  n="$(fixjob)"
  [ "$(echo "$n" | wc -l | tr -d ' ')" = 1 ]
  grep -qx "repo=$r" "$n/job"
  grep -qx model=opus "$n/job"
  grep -qx "branch=quality-review-fix-$(date +%F)" "$n/job"
  grep -qx 'context=Cut two \*_open helpers' "$n/job"
  run grep -cE '^(check|after|recurring|output)=' "$n/job"
  [ "$output" = 0 ]
  grep -qxF -- '- **Done when:** bats tests/x.bats passes' "$n/prompt.md"
  grep -qxF '**bin/x:3** merge a and b.' "$n/prompt.md"
  grep -qxF '2. bin/y:9 drop c.' "$n/prompt.md"
  no_slot "$n/prompt.md"
  [ "$(cat "$Q/01-rep/answered")" = "$(printf '3\tfix')" ]
}

@test "source: report fix writes from=report <report id> and no recurring=" {
  local r n
  r="$(make_repo proj)"
  FIX="$(printf '# Cut a helper\n\n**Done when:** it works\n\nDo it.')" rpt "$r"
  run "$VIBE" queue choose 01-rep 3 fix
  [ "$status" -eq 0 ]
  n="$(fixjob)"
  [ "$(grep -c '^from=' "$n/job")" = 1 ]
  [ "$(jget "$n/job" from)" = "report 01-rep" ]
  [ "$(grep -c '^recurring=' "$n/job")" = 0 ]
}

@test "report fix: a fix-draft.md that names check=, repo= or a slot token changes no job key" {
  local r n
  r="$(make_repo proj)"
  FIX="$(printf '# T\ncheck=touch %s/pwned\n\n**Done when:** it works on <repo>\n\n**check=touch %s/pwned**\nrepo=/elsewhere\nbranch=main\nStay on <branch>.' "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR")" rpt "$r"
  run "$VIBE" queue choose 01-rep 3 fix
  [ "$status" -eq 0 ]
  n="$(fixjob)"
  [ "$(grep -c . "$n/job")" = 5 ]
  grep -qx 'from=report 01-rep' "$n/job"
  grep -qx "repo=$r" "$n/job"
  grep -qx "branch=quality-review-fix-$(date +%F)" "$n/job"
  grep -qx 'context=T' "$n/job"
  grep -qxF 'Stay on <branch>.' "$n/prompt.md"
  grep -qxF -- '- **Done when:** it works on <repo>' "$n/prompt.md"
  grep -qxF 'repo=/elsewhere' "$n/prompt.md"
  [ ! -e "$BATS_TEST_TMPDIR/pwned" ]
}

@test "report fix: skip and discuss queue nothing; the last open line with options archives a done report job, not a blocked one" {
  local r
  r="$(make_repo proj)"
  rpt "$r"
  run "$VIBE" queue choose 01-rep 1 discuss
  [ "$status" -eq 0 ]
  run "$VIBE" queue choose 01-rep 2
  [ "$status" -eq 0 ]
  [ -z "$(fixjob)" ]
  [ -d "$Q/01-rep" ]
  run "$VIBE" queue choose 01-rep 3 skip
  [ "$status" -eq 0 ]
  [ -z "$(fixjob)" ]
  [ ! -d "$Q/01-rep" ]
  [ "$(cat "$XDG_STATE_HOME/vibe/archive/$(date +%Y-%m)/01-rep/answered")" = "$(printf '1\tdiscuss\n2\t\n3\tskip')" ]
  # Line 2 is a note. It does not keep the report job in the queue.
  rm -rf "$XDG_STATE_HOME/vibe/archive"
  rpt "$r"
  run "$VIBE" queue choose 01-rep 1 skip
  [ "$status" -eq 0 ]
  run "$VIBE" queue choose 01-rep 3 skip
  [ "$status" -eq 0 ]
  [ ! -d "$Q/01-rep" ]
  rjob "$Q" 02-rep blocked "$r" jobs/quality-review output=report
  echo 'The review skill file is missing.' >"$Q/02-rep/needs-you"
  run "$VIBE" queue choose 02-rep 1
  [ "$status" -eq 0 ]
  [ -d "$Q/02-rep" ]
}

@test "report fix: fix with no fix-draft.md fails and leaves the line open" {
  local r
  r="$(make_repo proj)"
  rpt "$r"
  run "$VIBE" queue choose 01-rep 3 fix
  [ "$status" -ne 0 ]
  [[ "$output" == *"no fix-draft.md"* ]] || false
  [ -z "$(fixjob)" ]
  [ ! -e "$Q/01-rep/answered" ]
  [ ! -e "$BATS_TEST_TMPDIR/ran" ]
}
