#!/usr/bin/env bats
#
# vibe queue state — the read model (bin/vibe-state): one JSON document from queue/,
# checked against docs/queue-state.schema.json in every test.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_CONFIG_HOME="$HOME/.config"
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit" VIBE_ROOT="$BATS_TEST_TMPDIR"
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  Q="$XDG_STATE_HOME/vibe/queue"
  mkdir -p "$Q"
}

# state — run `vibe queue state` into $DOC; fail unless it exits 0 and matches the schema.
state() {
  DOC="$BATS_TEST_TMPDIR/state.json"
  "$VIBE" queue state >"$DOC"
  python3 "$REPO_ROOT/tests/schema_check.py" "$REPO_ROOT/docs/queue-state.schema.json" <"$DOC"
}

# q FILTER — jq FILTER of the document, raw, one line per value.
q() { jq -r "$1" "$DOC"; }

@test "an empty queue: no jobs, paused and the usage limit" {
  state
  [ "$(q '.jobs | length')" = 0 ]
  [ "$(q '.recurring | length')" = 0 ]
  [ "$(q '.paused')" = false ]
  [ "$(q '.limit')" = null ]
  touch "$XDG_STATE_HOME/vibe/paused"
  echo $(($(date +%s) + 600)) >"$XDG_STATE_HOME/vibe/limit"
  state
  [ "$(q '.machines[0].busy')" = 0 ]
  [ "$(q '.paused')" = true ]
  [ "$(q '.limit')" -gt "$(date +%s)" ]
  echo 1 >"$XDG_STATE_HOME/vibe/limit"
  state
  [ "$(q '.limit')" = null ]
}

@test "fault: the fault file's line, else null; warn: the warn file's lines, else none" {
  local v="$XDG_STATE_HOME/vibe"
  state
  [ "$(q '.fault')" = null ]
  [ "$(q '.warn | length')" = 0 ]
  echo "Claude login: expired or missing; run claude /login" >"$v/fault"
  printf 'Claude login: expires 2026-12-13; run claude /login\n\nClaude token: expires about 2027-01-02; run claude setup-token\n' >"$v/warn"
  state
  [ "$(q '.fault')" = "Claude login: expired or missing; run claude /login" ]
  [ "$(q '.warn | length')" = 2 ]
  [ "$(q '.warn[1]')" = "Claude token: expires about 2027-01-02; run claude setup-token" ]
}

@test "a job in each state; the ones that need you, with the dir to act on" {
  local s n=0
  for s in queued running "done" blocked failed skipped staged; do
    n=$((n + 1))
    rjob "$Q" "20261207-10000$n-proj-$s" "$s" /x/proj "$s" "context=ctx $s"
    echo "note $s" >"$Q/20261207-10000$n-proj-$s/note"
  done
  state
  [ "$(q '.jobs | length')" = 7 ]
  for s in queued running "done" blocked failed skipped staged; do
    [ "$(q ".jobs[] | select(.branch == \"$s\") | .state")" = "$s" ]
  done
  [ "$(q '.jobs[] | select(.branch == "queued") | "\(.title) \(.context) \(.group) \(.kind)"')" = "queued ctx queued null null" ]
  [ "$(q '.machines[0].busy')" = 1 ]
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"' | sort | tr '\n' ,)" = "failed note blocked,failed note failed,failed note skipped," ]
  [ "$(q '.needs_you[] | select(.text == "note failed") | .id')" = 20261207-100005-proj-failed ]
}

@test "a done job: a step per after= entry and check=, each with its dir; a missed PR needs you" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a after=review,app check=true
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1
  echo "R1: 2 fixed" >"$b-review1/note"
  rjob "$Q" "${b##*/}-review2" "done" /x/proj a review=2 step=code
  echo "R2: 0 findings" >"$b-review2/note"
  rjob "$Q" "${b##*/}-verify" "done" /x/proj a review=verify check=true
  echo pass >"$b-verify/verify"
  echo pass >"$b-verify/verify-verdict"
  echo 0 >"$b-verify/gate"
  echo 0 >"$b-verify/check"
  echo https://github.com/o/proj/pull/7 >"$b-verify/pr"
  printf 'feat: the a\n\n**Context:** from pr.md\n' >"$b-verify/pr.md"
  state
  [ "$(q '.jobs | length')" = 1 ]
  [ "$(q '.jobs[0].steps[] | "\(.name) \(.state) \(.text)"' | tr '\n' ,)" = "agent done ,code 1 done 2 fixed,code 2 done 0 findings,app done pass,gate done ,check done ,pr done https://github.com/o/proj/pull/7," ]
  [ "$(q '.jobs[0].steps | map(.dir | ltrimstr("20261207-100000-")) | join(",")')" = "proj-a,proj-a-review1,proj-a-review2,proj-a-verify,proj-a-verify,proj-a-verify,proj-a-verify" ]
  [ "$(q '.jobs[0].steps | map(.role) | join(",")')" = ",fix,fix,check,,," ]
  [ "$(q '.jobs[0] | "\(.title) · \(.pr)"')" = "feat: the a · https://github.com/o/proj/pull/7" ]
  [ "$(q '.needs_you | length')" = 0 ]
  echo 2 >"$b-verify/gate"
  state
  [ "$(q '.jobs[0].steps[4] | "\(.state) \(.text)"')" = "failed exit 2" ]
  echo dirty >"$b-verify/verify"
  echo fail >"$b-verify/verify-verdict"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "failed ${b##*/}-verify V: dirty" ]
  [ "$(q '.jobs[0].steps[3].state')" = failed ]
  # A pass verdict in a job that ended failed gives a done check step. vibe-state reads the verdict word, not the text.
  echo pass >"$b-verify/verify-verdict"
  echo failed >"$b-verify/status"
  state
  [ "$(q '.jobs[0].steps[3].state')" = "done" ]
  echo "done" >"$b-verify/status"
  echo pass >"$b-verify/verify"
  echo 0 >"$b-verify/gate"
  echo "push failed" >"$b-verify/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "failed ${b##*/}-verify push failed" ]
  rjob "$Q" 20261207-090000-proj-b queued /x/proj b after=code,blast-radius check=true
  rjob "$Q" 20261207-090000-proj-c running /x/proj c after=code
  rjob "$Q" 20261207-090000-proj-c-review1 running /x/proj c after=code review=1 step=code
  state
  [ "$(q '.jobs[] | select(.branch == "b") | .steps | map("\(.name) \(.state) \(.dir)") | join(",")')" = "agent todo 20261207-090000-proj-b,first-checks todo null,code todo null,blast-radius todo null,gate todo null,check todo null,pr todo null" ]
  [ "$(q '.jobs[] | select(.branch == "c") | .steps | map("\(.name) \(.state)") | join(",")')" = "agent running,code 1 running,gate todo,pr todo" ]
}

@test "verify-skip: app reads no verify skill while the verify step runs, and after a stop" {
  local b="$Q/20261207-100000-proj-a" checks='.jobs[0].steps | map(select(.name == "app" or .name == "blast-radius") | "\(.name) \(.state) \(.text)") | join(",")'
  rjob "$Q" "${b##*/}" "done" /x/proj a after=app,blast-radius
  rjob "$Q" "${b##*/}-verify" running /x/proj a review=verify
  echo "no verify skill" >"$b-verify/verify-skip"
  state
  [ "$(q "$checks")" = "app done no verify skill,blast-radius running " ]
  echo failed >"$b-verify/status"
  echo stopped >"$b-verify/note"
  state
  [ "$(q "$checks")" = "app done no verify skill,blast-radius failed stopped" ]
}

@test "cmd: what each step ran or will run; the gate's command once gate.log holds it" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a model=opus effort=high after=code,app "check=make test" review_model=haiku
  rjob "$Q" "${b##*/}-review1" running /x/proj a model=opus review=1 step=code "check=make test" review_model=haiku
  echo "review_level=max # deep" >"$HOME/.config/vibe/queue.conf"
  state
  [ "$(q '.jobs[0].steps | map("\(.name)=\(.cmd)") | join(",")')" = "agent=opus · high,code 1=/code-review max (haiku),app=verify-* skill,gate=.vibe-jobs/gate,check=make test,pr=gh pr create --draft" ]
  printf '$ bats tests/\nok 1\n' >"$b-review1/gate.log"
  rjob "$Q" 20261207-090000-proj-r running /x/proj r model=sonnet output=report
  state
  [ "$(q '.jobs[] | select(.branch == "a") | .steps[3] | "\(.state) \(.cmd)"')" = "running bats tests/" ]
  printf '$ .vibe-jobs/gate\ncd web\nnpm test\nok 1\n' >"$b-review1/gate.log"
  state
  [ "$(q '.jobs[] | select(.branch == "a") | .steps[3].cmd')" = ".vibe-jobs/gate" ]
  [ "$(q '.jobs[] | select(.branch == "r") | .steps | map("\(.name)=\(.cmd)") | join(",")')" = "agent=sonnet,report=report.md" ]
}

@test "archived jobs: ended, merged or closed in the last day stay in jobs[] with their times; none needs you" {
  local a="$XDG_STATE_HOME/vibe/archive/2026-12" old now
  rjob "$a" 20261207-100000-proj-m "done" /x/proj m
  echo https://github.com/o/proj/pull/3 >"$a/20261207-100000-proj-m/pr"
  printf '2026-12-07 10:00:00
' >"$a/20261207-100000-proj-m/started"
  date '+%F %T' >"$a/20261207-100000-proj-m/ended"
  echo 1797000000 >"$a/20261207-100000-proj-m/merged"
  rjob "$a" 20261207-100000-proj-x failed /x/proj x
  date '+%F %T' >"$a/20261207-100000-proj-x/ended"
  echo 1797000000 >"$a/20261207-100000-proj-x/closed"
  rjob "$a" 20261101-100000-proj-o "done" /x/proj o
  old="$(date -d '2 days ago' '+%F %T' 2>/dev/null || date -v-2d '+%F %T')"
  echo "$old" >"$a/20261101-100000-proj-o/ended"
  now="$(date +%s)"
  rjob "$a" 20261207-100000-proj-l "done" /x/proj l # ended 2 days ago, merged now: stays
  echo "$old" >"$a/20261207-100000-proj-l/ended"
  echo "$now" >"$a/20261207-100000-proj-l/merged"
  rjob "$a" 20261207-100000-proj-f failed /x/proj f
  date '+%F %T' >"$a/20261207-100000-proj-f/ended"
  state
  [ "$(q '.jobs[] | "\(.id) \(.state) \(.merged_at)"' | tr '\n' ,)" = "20261207-100000-proj-f failed null,20261207-100000-proj-l merged $now,20261207-100000-proj-m merged 1797000000,20261207-100000-proj-x closed null," ]
  [ "$(q '.jobs[] | select(.branch == "m") | .started_at')" = "$(date -d '2026-12-07 10:00:00' +%s 2>/dev/null || date -j -f '%Y-%m-%d %H:%M:%S' '2026-12-07 10:00:00' +%s)" ]
  [ "$(q '.jobs[] | select(.branch == "m") | .ended_at')" -le "$(date +%s)" ]
  [ "$(q '.needs_you | length')" = 0 ]
}

@test "archived: a job leaves jobs[] with its review and verify dirs" {
  local a="$XDG_STATE_HOME/vibe/archive/2026-12" b=20261207-100000-proj-a old recent d
  old="$(date -d '25 hours ago' '+%F %T' 2>/dev/null || date -v-25H '+%F %T')"
  recent="$(date -d '2 hours ago' '+%F %T' 2>/dev/null || date -v-2H '+%F %T')"
  rjob "$a" "$b" "done" /x/proj a after=code,app
  rjob "$a" "$b-review1" "done" /x/proj a review=1
  rjob "$a" "$b-verify" "done" /x/proj a review=verify
  echo "$old" >"$a/$b/ended"
  echo "$recent" >"$a/$b-review1/ended"
  echo "$recent" >"$a/$b-verify/ended"
  state
  [ "$(q '[.jobs[].id] | join(",")')" = "$b" ]
  [ "$(q '.jobs[0].steps | map(.name) | join(",")')" = "agent,code 1,app" ]
  for d in "$b-review1" "$b-verify"; do echo "$old" >"$a/$d/ended"; done
  state
  [ "$(q '.jobs | length')" = 0 ]
}

@test "archived: a job's dirs in two month folders are one job and leave together" {
  local a="$XDG_STATE_HOME/vibe/archive" b=20261130-100000-proj-a old recent
  old="$(date -d '25 hours ago' '+%F %T' 2>/dev/null || date -v-25H '+%F %T')"
  recent="$(date -d '2 hours ago' '+%F %T' 2>/dev/null || date -v-2H '+%F %T')"
  rjob "$a/2026-11" "$b" "done" /x/proj a after=app
  rjob "$a/2026-12" "$b-verify" "done" /x/proj a review=verify
  echo "$old" >"$a/2026-11/$b/ended"
  echo "$recent" >"$a/2026-12/$b-verify/ended"
  state
  [ "$(q '.jobs | map("\(.id) \(.steps | map(.name) | join("+"))") | join(",")')" = "$b agent+app" ]
  echo "$old" >"$a/2026-12/$b-verify/ended"
  state
  [ "$(q '.jobs | length')" = 0 ]
}

@test "a SPEC.md chain: one group, progress from the ticked milestones of its worktree" {
  local wt="$BATS_TEST_TMPDIR/wt"
  mkdir -p "$wt"
  printf '%s\n' '- [x] one' '- [ ] two' '- [ ] three' >"$wt/SPEC.md"
  rjob "$Q" 20261207-100000-proj-c "done" /x/proj c "context=the big one"
  rjob "$Q" 20261207-110000-proj-c running /x/proj c "context=the big one"
  echo 3 >"$Q/20261207-100000-proj-c/milestones"
  echo 2 >"$Q/20261207-110000-proj-c/milestones"
  echo "$wt" >"$Q/20261207-110000-proj-c/worktree"
  state
  [ "$(q '.groups[0] | "\(.group) \(.kind) \(.state) \(.progress.done)/\(.progress.total) \(.context)"')" = "/x/proj#c chain running 1/3 the big one" ]
  [ "$(q '[.jobs[].kind] | unique | join(",")')" = chain ]
  echo "$wt" >"$Q/20261207-100000-proj-c/worktree"
  rm "$Q/20261207-110000-proj-c/worktree"
  echo queued >"$Q/20261207-110000-proj-c/status"
  state
  [ "$(q '.groups[0] | "\(.state) \(.progress.done)/\(.progress.total)"')" = "queued 1/3" ]
}

@test "a chain whose first milestone merged and left for the archive counts it done" {
  local a="$XDG_STATE_HOME/vibe/archive/2026-12"
  rjob "$a" 20261207-100000-proj-c "done" /x/proj c
  date '+%F %T' >"$a/20261207-100000-proj-c/ended"
  echo 1797000000 >"$a/20261207-100000-proj-c/merged"
  rjob "$Q" 20261207-110000-proj-c running /x/proj c
  echo 2 >"$a/20261207-100000-proj-c/milestones"
  echo 2 >"$Q/20261207-110000-proj-c/milestones"
  state
  [ "$(q '.jobs | map(.state) | sort | join(",")')" = "merged,running" ]
  [ "$(q '.groups[0] | "\(.state) \(.progress.done)/\(.progress.total)"')" = "running 1/2" ]
}

@test "a review round whose base job left the queue is a job of its own and needs you" {
  rjob "$Q" 20261207-100000-proj-a-review1 failed /x/proj a review=1
  echo "R1: fix failed" >"$Q/20261207-100000-proj-a-review1/note"
  state
  [ "$(q '.jobs[] | "\(.id) \(.state)"')" = "20261207-100000-proj-a-review1 failed" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id)"')" = "failed 20261207-100000-proj-a-review1" ]
  rjob "$Q" 20261207-100000-proj-a-review2 running /x/proj a review=2
  echo "done" >"$Q/20261207-100000-proj-a-review1/status"
  state
  [ "$(q '.jobs | length')" = 1 ]
  [ "$(q '.jobs[0].steps | map("\(.name) \(.state)") | join(",")')" = "code 1 done,code 2 running,unslop todo,blast-radius todo,gate todo,pr todo" ]
}

@test "unslop: a step of the default list; its round shows the step, its result and the skill as cmd" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" queued /x/proj a
  state
  [ "$(q '.jobs[0].steps | map(.name) | join(",")')" = "agent,code,unslop,blast-radius,gate,pr" ]
  echo "done" >"$b/status"
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1 step=code
  rjob "$Q" "${b##*/}-review2" "done" /x/proj a review=2 step=unslop
  echo "R2 unslop: 2 findings → 2 fixed" >"$b-review2/note"
  state
  [ "$(q '.jobs[0].steps[2] | "\(.name) \(.state) \(.text) · \(.cmd)"')" = "unslop 2 done 2 fixed · unslop skill" ]
  # after= reordered during the code round: unslop has no round yet.
  rjob "$Q" 20261207-110000-proj-b "done" /x/proj b after=unslop,code
  rjob "$Q" 20261207-110000-proj-b-review1 running /x/proj b after=unslop,code review=1 step=code
  state
  [ "$(q '.jobs[] | select(.branch == "b") | .steps | map("\(.name) \(.state)") | join(",")')" = "agent done,code 1 running,unslop todo,gate todo,pr todo" ]
}

@test "after=: the job file's, else the queue-wide one bin/vibe passes (queue.conf's, else the default); empty means no step" {
  rjob "$Q" 20261207-100000-proj-a queued /x/proj a
  rjob "$Q" 20261207-100001-proj-b queued /x/proj b after=code
  echo "after=unslop # one step" >"$HOME/.config/vibe/queue.conf"
  state
  [ "$(q '.jobs | map(.steps | map(.name) | join(",")) | join(" ")')" = "agent,unslop,gate,pr agent,code,gate,pr" ]
  echo "after=" >"$HOME/.config/vibe/queue.conf"
  state
  [ "$(q '.jobs[0].steps | map(.name) | join(",")')" = "agent,gate,pr" ]
}

@test "the first checks get their own step" {
  local b="$Q/20261207-100000-proj-a" s='.jobs[0].steps | map("\(.name) \(.state) \(.text)") | join(",")'
  rjob "$Q" "${b##*/}" queued /x/proj a after=code check=true
  state
  [ "$(q "$s")" = "agent todo ,first-checks todo ,code todo ,gate todo ,check todo ,pr todo " ]
  echo running >"$b/status"
  echo '$ make gate' >"$b/gate-agent.log"
  state
  [ "$(q "$s")" = "agent done ,first-checks running ,code todo ,gate todo ,check todo ,pr todo " ]
  [ "$(q '.jobs[0].steps[1] | "\(.dir) \(.cmd)"')" = "${b##*/} make gate && true" ]
  # A green gate before check= started: still running.
  echo 0 >"$b/gate-agent"
  state
  [ "$(q '.jobs[0].steps[1].state')" = running ]
  # A red check=, and the repair session runs.
  : >"$b/check-agent.log"
  echo 1 >"$b/check-agent"
  echo true >"$b/check-repair"
  : >"$b/repairing"
  state
  [ "$(q "$s")" = "agent running ,first-checks failed check exit 1,code todo ,gate todo ,check todo ,pr todo " ]
  rm "$b/repairing"
  echo failed >"$b/status"
  state
  [ "$(q "$s")" = "agent failed ,first-checks failed check exit 1 after a repair" ]
  # Repaired: the review round's final run has its own files and leaves the step as it is.
  echo "done" >"$b/status"
  echo 0 >"$b/check-agent"
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1 check=true
  echo 2 >"$b-review1/gate"
  state
  [ "$(q "$s")" = "agent done ,first-checks done repaired,code 1 done ,gate failed exit 2" ]
  [ "$(q '.jobs[0].steps[1].dir')" = "${b##*/}" ]
  # A repo with no gate writes no gate-agent.log, so cmd is the check= line alone.
  rm "$b/gate-agent" "$b/gate-agent.log"
  state
  [ "$(q '.jobs[0].steps[1] | "\(.state) \(.cmd)"')" = "done true" ]
  # No review step: the run after the agent is the final one.
  rjob "$Q" 20261207-110000-proj-b running /x/proj b after=
  echo '$ make gate' >"$Q/20261207-110000-proj-b/gate.log"
  state
  [ "$(q '.jobs[] | select(.branch == "b") | .steps | map(.name) | join(",")')" = "agent,gate,pr" ]
  # No check= and no gate file in the repo: no to-do box, because nothing will run.
  local r="$BATS_TEST_TMPDIR/repo" names='.jobs[] | select(.branch == "c") | .steps | map(.name) | join(",")'
  mkdir -p "$r/.vibe-jobs"
  rjob "$Q" 20261207-120000-repo-c queued "$r" c after=code
  state
  [ "$(q "$names")" = "agent,code,gate,pr" ]
  : >"$r/.vibe-jobs/gate"
  state
  [ "$(q "$names")" = "agent,first-checks,code,gate,pr" ]
}

@test "step marks: a running round with check.log and no gate.log is done, the gate step is skipped and check runs" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a after=code check=true
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1
  echo "R1: 1 fixed" >"$b-review1/note"
  rjob "$Q" "${b##*/}-review2" running /x/proj a review=2 step=code check=true
  state
  [ "$(q '.jobs[0].steps | map("\(.name) \(.state)") | join(",")')" = "agent done,code 1 done,code 2 running,gate todo,check todo,pr todo" ]
  echo "ok" >"$b-review2/check.log"
  state
  [ "$(q '.jobs[0].steps | map("\(.name) \(.state)") | join(",")')" = "agent done,code 1 done,code 2 done,check running,pr todo" ]
  echo "$ make test" >"$b-review2/gate.log"
  state
  [ "$(q '.jobs[0].steps | map("\(.name) \(.state)") | join(",")')" = "agent done,code 1 done,code 2 done,gate running,check running,pr todo" ]
}

@test "step marks: each review round is named <step> <n>, its cmd stays the step's" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a model=opus after=code review_model=haiku
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1 step=code review_model=haiku
  echo "R1: 2 fixed" >"$b-review1/note"
  rjob "$Q" "${b##*/}-review2" "done" /x/proj a review=2 step=code review_model=haiku
  echo "R2: 0 findings" >"$b-review2/note"
  state
  [ "$(q '.jobs[0].steps | map(.name) | join(",")')" = "agent,code 1,code 2" ]
  [ "$(q '.jobs[0].steps | map(.cmd) | join(",")')" = "opus,/code-review high (haiku),/code-review high (haiku)" ]
}

@test "archived review round 1: round 2 stays a step of its job and needs you" {
  rjob "$Q" 20261207-100000-proj-a "done" /x/proj a
  rjob "$Q" 20261207-100000-proj-a-review2 failed /x/proj a review=2
  state
  [ "$(q '.jobs | length')" = 1 ]
  [ "$(q '.jobs[0] | "\(.state) \(.steps | map("\(.name) \(.state)") | join(","))"')" = "failed agent done,code 2 failed" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id)"')" = "failed 20261207-100000-proj-a-review2" ]
}

@test "a staged job beside a done job with a PR: the job is staged; the PR's merge blocks need you" {
  rjob "$Q" 20261207-100000-proj-l "done" /x/proj l
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100000-proj-l/pr"
  printf 'mode=manual\nblocks=manual\norder=1\nconflicts=\n' >"$Q/20261207-100000-proj-l/merge"
  rjob "$Q" 20261207-100001-proj-l staged /x/proj l
  state
  [ "$(q '.jobs[] | "\(.id) \(.state)"' | tr '\n' ,)" = "20261207-100000-proj-l done,20261207-100001-proj-l staged," ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "merge 20261207-100000-proj-l PR #9 waits: manual" ]
}

@test "a SPEC.md that is no regular file is skipped" {
  local wt="$BATS_TEST_TMPDIR/wt"
  rjob "$Q" 20261207-100000-proj-c running /x/proj c
  echo 3 >"$Q/20261207-100000-proj-c/milestones"
  mkdir -p "$wt" && mkfifo "$wt/SPEC.md"
  echo "$wt" >"$Q/20261207-100000-proj-c/worktree"
  command -v timeout >/dev/null || skip "no timeout(1): a hang would not end"
  timeout 10 "$VIBE" queue state >/dev/null
}

@test "a failed push needs you only while no later job on the branch holds a PR" {
  rjob "$Q" 20261207-100000-proj-l "done" /x/proj l
  echo "push failed" >"$Q/20261207-100000-proj-l/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"')" = "failed push failed" ]
  rjob "$Q" 20261207-100001-proj-l "done" /x/proj l
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100001-proj-l/pr"
  state
  [ "$(q '.needs_you | length')" = 0 ]
}

@test "needs-you: a line with options is one line entry with its options; a line without is a note; a blank or answered line is none" {
  local d="$Q/20261207-100000-proj-a"
  rjob "$Q" "${d##*/}" blocked /x/proj a
  printf 'Pick a plan for the parser [plan a] [b]\n\nThe docs moved to docs/x.md.\n' >"$d/needs-you"
  state
  [ "$(q '.needs_you[] | select(.kind == "line") | "\(.id)|\(.text)|\(.options | join(","))"')" = "${d##*/}:1|Pick a plan for the parser|plan a,b" ]
  [ "$(q '.notes[] | "\(.id)|\(.text)"')" = "${d##*/}:3|The docs moved to docs/x.md." ]
  [ "$(q '.needs_you[] | select(.kind == "failed") | .id')" = "${d##*/}" ]
  printf '1\tb\n' >"$d/answered"
  state
  [ "$(q '[.needs_you[] | select(.kind == "line")] | length')" = 0 ]
  [ "$(q '.notes | length')" = 1 ]
  printf '3\t\n' >>"$d/answered"
  state
  [ "$(q '.notes | length')" = 0 ]
}

@test "needs-you: a chain whose only open line is a note does not need you" {
  local d="$Q/20261207-100000-proj-a"
  rjob "$Q" "${d##*/}" "done" /x/proj a
  echo 2 >"$d/milestones"
  echo "The docs moved to docs/x.md." >"$d/needs-you"
  state
  [ "$(q '.groups[0].state')" = "done" ]
  echo "Keep the old page? [yes] [no]" >>"$d/needs-you"
  state
  [ "$(q '.groups[0].state')" = "needs_you" ]
}

@test "needs-you: a failed job is one failed entry; a merge file's blocks but line are one merge entry; a used repair is conflict" {
  local d="$Q/20261207-100000-proj-a"
  rjob "$Q" "${d##*/}" failed /x/proj a
  echo "check failed after repair: true" >"$d/note"
  state
  [ "$(q '.needs_you | map("\(.kind) \(.id) \(.text) \(.options | length)") | join(",")')" = "failed ${d##*/} check failed after repair: true 0" ]
  echo "done" >"$d/status"
  echo https://github.com/o/proj/pull/7 >"$d/pr"
  printf 'mode=auto\nblocks=line\norder=1\nconflicts=\n' >"$d/merge"
  state
  [ "$(q '.needs_you | length')" = 0 ]
  printf 'mode=manual\nblocks=line manual checks\norder=1\nconflicts=\n' >"$d/merge"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "merge ${d##*/} PR #7 waits: manual, checks" ]
  printf 'mode=auto\nblocks=conflict\norder=\nconflicts=main\n' >"$d/merge"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"')" = "conflict PR #7: its conflict repair failed; merge it by hand" ]
  rm "$d/merge"
  echo "done: x; origin/main conflicts; the repair is used — merge it by hand" >"$d/note"
  state
  [ "$(q '.needs_you[] | .kind')" = conflict ]
  rjob "$Q" 20261207-100001-proj-a queued /x/proj a
  state
  [ "$(q '.needs_you | length')" = 0 ]
}

@test "needs-you: round 10 is newer than round 9, so its used repair is conflict" {
  local d="$Q/20261207-100000-proj-a"
  rjob "$Q" "${d##*/}" "done" /x/proj a
  rjob "$Q" "${d##*/}-review9" "done" /x/proj a review=9
  rjob "$Q" "${d##*/}-review10" "done" /x/proj a review=10
  echo "done: x; origin/main conflicts; the repair is used — merge it by hand" >"$d-review10/note"
  echo https://github.com/o/proj/pull/7 >"$d-review10/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id)"')" = "conflict ${d##*/}-review10" ]
}

@test "the schema check fails on a key the schema lacks, a key the document lacks and a wrong state" {
  local s="$REPO_ROOT/docs/queue-state.schema.json" c="$REPO_ROOT/tests/schema_check.py"
  rjob "$Q" 20261207-100000-proj-a queued /x/proj a
  state
  run python3 "$c" "$s" < <(jq '.extra = 1' "$DOC")
  [ "$status" -eq 1 ]
  run python3 "$c" "$s" < <(jq 'del(.jobs[0].pr)' "$DOC")
  [ "$status" -eq 1 ]
  run python3 "$c" "$s" < <(jq '.jobs[0].state = "nosuch"' "$DOC")
  [ "$status" -eq 1 ]
  [[ "$output" == *"nosuch"* ]] || false
}

@test "recurring: one object per opted-in job; a catalogue name runs the catalogue entry, last and next run, invalid" {
  local r="$BATS_TEST_TMPDIR/proj" today
  today="$(date +%F)"
  mkdir -p "$r/.vibe-jobs" "$XDG_STATE_HOME/vibe/jobs/proj/vendor-check"
  echo "ignored" >"$r/.vibe-jobs/vendor-check.md"
  printf -- '---\nschedule: daily\noutput: report\n---\n\nCheck it.\n' >"$r/.vibe-jobs/mine.md"
  printf -- '---\nschedule: hourly\n---\n\nCheck it.\n' >"$r/.vibe-jobs/bad.md"
  date +%s >"$XDG_STATE_HOME/vibe/jobs/proj/vendor-check/last-run"
  state
  [ "$(q '.recurring | length')" = 3 ]
  [ "$(q '.recurring[] | select(.job == "mine") | "\(.repo) \(.schedule) \(.day) \(.output) \(.last_run) \(.next_run) \(.state)"')" = "$r daily null report null $today due" ]
  [ "$(q '.recurring[] | select(.job == "vendor-check") | "\(.schedule) \(.day) \(.output) \(.last_run) \(.state)"')" = "weekly sat report $today not due" ]
  [ "$(q '.recurring[] | select(.job == "vendor-check") | .next_run')" \> "$today" ]
  [ "$(q '.recurring[] | select(.job == "bad") | "\(.next_run) \(.state)"')" = "null invalid" ]
}

@test "vibe queue state takes no argument" {
  run "$VIBE" queue state extra
  [ "$status" -eq 1 ]
  [[ "$output" == *"usage: vibe queue state"* ]] || false
}

@test "merge: the merge file of a job's last dir; before one, its merge= key and no order" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a after=review merge=manual
  rjob "$Q" 20261207-100001-proj-b "done" /x/proj b
  state
  [ "$(q '.jobs[] | select(.branch == "a") | .merge | "\(.mode) \(.blocks) \(.order) \(.conflicts)"')" = 'manual [] null []' ]
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1
  printf 'mode=manual\nblocks=line manual\norder=\nconflicts=main\n' >"$b-review1/merge"
  printf 'mode=auto\nblocks=\norder=1\nconflicts=\n' >"$Q/20261207-100001-proj-b/merge"
  state
  [ "$(q '.jobs[] | select(.branch == "a") | .merge | "\(.mode) \(.blocks | join(",")) \(.order) \(.conflicts | join(","))"')" = 'manual line,manual null main' ]
  [ "$(q '.jobs[] | select(.branch == "b") | .merge | "\(.mode) \(.blocks | length) \(.order)"')" = 'auto 0 1' ]
}

@test "archived: true for a job whose last dir is in the archive, false for a queued one; no last_visit, no link" {
  local a="$XDG_STATE_HOME/vibe/archive/2026-12"
  rjob "$Q" 20261207-100000-proj-a queued /x/proj a
  rjob "$a" 20261207-100001-proj-b "done" /x/proj b
  date '+%F %T' >"$a/20261207-100001-proj-b/ended"
  state
  [ "$(q '.jobs[] | "\(.branch) \(.state) \(.archived)"' | tr '\n' ,)" = "a queued false,b done true," ]
  [ "$(q 'has("last_visit")')" = false ]
  [ "$(q '.jobs[0] | has("link")')" = false ]
}

@test "wait: wait= of the job file, else null; waits_for: the runner's waits-for answer while queued" {
  rjob "$Q" 20261207-100000-proj-a queued /x/proj a wait=20261207-090000-proj-z
  rjob "$Q" 20261207-100001-proj-b queued /x/proj b
  state
  [ "$(q '.jobs[] | select(.branch == "a") | .wait')" = 20261207-090000-proj-z ]
  [ "$(q '.jobs[] | select(.branch == "b") | .wait')" = null ]
  [ "$(q '[.jobs[].waits_for] | join(",")')" = "," ]
  echo merge >"$Q/20261207-100000-proj-a/waits-for"
  echo slot >"$Q/20261207-100001-proj-b/waits-for"
  state
  [ "$(q '[.jobs[].waits_for] | join(",")')" = "merge,slot" ]
  echo running >"$Q/20261207-100001-proj-b/status"
  state
  [ "$(q '.jobs[] | select(.branch == "b") | .waits_for')" = null ]
}

@test "wait: an archived job over a day old stays in jobs[] while a queued job waits for it" {
  local a="$XDG_STATE_HOME/vibe/archive/2026-12" z=20261101-090000-proj-z w="$Q/20261207-100000-proj-a" old
  old="$(date -d '2 days ago' '+%F %T' 2>/dev/null || date -v-2d '+%F %T')"
  rjob "$a" "$z" "done" /x/proj z
  echo "$old" >"$a/$z/ended"
  rjob "$Q" "${w##*/}" queued /x/proj a "wait=$z"
  state
  [ "$(q '.jobs[] | "\(.branch) \(.archived)"' | sort | tr '\n' ,)" = "a false,z true," ]
  echo blocked >"$w/status"
  state
  [ "$(q '[.jobs[].branch] | join(",")')" = a ]
}

@test "source: each kind of from= and recurring= gives {kind, ref}; a job a session added gives null; from= wins over recurring=" {
  local pr=https://github.com/o/proj/pull/62
  rjob "$Q" 20261207-100000-proj-fix queued /x/proj fix "from=fix $pr"
  rjob "$Q" 20261207-100001-proj-repair queued /x/proj repair "from=repair $pr" repair=conflict
  rjob "$Q" 20261207-100002-proj-retry queued /x/proj retry "from=retry 20261207-090000-proj-old"
  rjob "$Q" 20261207-100003-proj-report queued /x/proj report "from=report 20261207-090001-proj-rep"
  rjob "$Q" 20261207-100004-proj-rec queued /x/proj jobs/rec recurring=rec
  rjob "$Q" 20261207-100005-proj-both queued /x/proj both recurring=rec "from=fix $pr"
  rjob "$Q" 20261207-100006-proj-native queued /x/proj native
  rjob "$Q" 20261207-100007-proj-bogus queued /x/proj bogus "from=nonsense x" model=sonnet
  rjob "$Q" 20261207-100008-proj-noref queued /x/proj noref "from=fix"
  state
  [ "$(q '.jobs[] | select(.branch == "fix") | .source | "\(.kind) \(.ref)"')" = "fix $pr" ]
  [ "$(q '.jobs[] | select(.branch == "repair") | .source | "\(.kind) \(.ref)"')" = "repair $pr" ]
  [ "$(q '.jobs[] | select(.branch == "retry") | .source | "\(.kind) \(.ref)"')" = "retry 20261207-090000-proj-old" ]
  [ "$(q '.jobs[] | select(.branch == "report") | .source | "\(.kind) \(.ref)"')" = "report 20261207-090001-proj-rep" ]
  [ "$(q '.jobs[] | select(.branch == "jobs/rec") | .source | "\(.kind) \(.ref)"')" = "recurring rec" ]
  [ "$(q '.jobs[] | select(.branch == "both") | .source | "\(.kind) \(.ref)"')" = "fix $pr" ]
  for b in native bogus noref; do
    [ "$(q ".jobs[] | select(.branch == \"$b\") | .source")" = null ]
  done
}

@test "babysit: none is null; a URL without session_ is unknown, an unknown id gone, a live pid idle" {
  local c="$BATS_TEST_TMPDIR/claude" start
  export CLAUDE_CONFIG_DIR="$c"
  state
  [ "$(q '.babysit')" = null ]
  echo https://example.com/x >"$XDG_STATE_HOME/vibe/babysit"
  state
  [ "$(q '.babysit | "\(.url) \(.state)"')" = "https://example.com/x unknown" ]
  mkdir -p "$c/sessions"
  if [ ! -d /proc ]; then
    echo https://claude.ai/code/session_01abc >"$XDG_STATE_HOME/vibe/babysit"
    state
    [ "$(q '.babysit.state')" = unknown ]
    skip "no /proc: the state is unknown"
  fi
  echo https://claude.ai/code/session_01abc >"$XDG_STATE_HOME/vibe/babysit"
  printf '{"pid": %d, "procStart": "1", "status": "idle", "bridgeSessionId": "session_other"}\n' $$ >"$c/sessions/1.json"
  state
  [ "$(q '.babysit.state')" = gone ]
  start="$(sed 's/.*) //' /proc/$$/stat | awk '{ print $20 }')"
  printf '{"pid": %d, "procStart": "%s", "status": "idle", "bridgeSessionId": "session_01abc"}\n' $$ "$start" >"$c/sessions/2.json"
  state
  [ "$(q '.babysit.state')" = idle ]
  printf '{"pid": %d, "procStart": "%s", "status": "idle", "bridgeSessionId": "session_01abc"}\n' $$ 99 >"$c/sessions/2.json"
  state
  [ "$(q '.babysit.state')" = gone ]
}
