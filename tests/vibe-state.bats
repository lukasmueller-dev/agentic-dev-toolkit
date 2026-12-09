#!/usr/bin/env bats
#
# vibe queue state — the read model (bin/vibe-state): one JSON document from queue/ and features/,
# checked against docs/queue-state.schema.json in every test.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_CONFIG_HOME="$HOME/.config"
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit" VIBE_ROOT="$BATS_TEST_TMPDIR"
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  Q="$XDG_STATE_HOME/vibe/queue"
  F="$XDG_STATE_HOME/vibe/features"
  mkdir -p "$Q" "$F"
}

# state — run `vibe queue state` into $DOC; fail unless it exits 0 and matches the schema.
state() {
  DOC="$BATS_TEST_TMPDIR/state.json"
  "$VIBE" queue state >"$DOC"
  python3 "$REPO_ROOT/tests/schema_check.py" "$REPO_ROOT/docs/queue-state.schema.json" <"$DOC"
}

# q FILTER — jq FILTER of the document, raw, one line per value.
q() { jq -r "$1" "$DOC"; }

@test "an empty queue: no jobs, the slots of queue.conf, paused and the usage limit" {
  state
  [ "$(q '.jobs | length')" = 0 ]
  [ "$(q '.recurring | length')" = 0 ]
  [ "$(q '.slots')" = 4 ]
  [ "$(q '.paused')" = false ]
  [ "$(q '.limit')" = null ]
  echo 'slots=2   # two' >"$HOME/.config/vibe/queue.conf"
  touch "$XDG_STATE_HOME/vibe/paused"
  echo $(($(date +%s) + 600)) >"$XDG_STATE_HOME/vibe/limit"
  state
  [ "$(q '.slots')" = 2 ]
  [ "$(q '.machines[0] | "\(.slots) \(.busy)"')" = "2 0" ]
  [ "$(q '.paused')" = true ]
  [ "$(q '.limit')" -gt "$(date +%s)" ]
  echo 1 >"$XDG_STATE_HOME/vibe/limit"
  state
  [ "$(q '.limit')" = null ]
}

@test "a job in each state; the ones that need you, with the dir to act on" {
  local s n=0
  for s in queued running gpu "done" blocked failed timeout skipped staged; do
    n=$((n + 1))
    rjob "$Q" "20261207-10000$n-proj-$s" "$s" /x/proj "$s" "context=ctx $s"
    echo "note $s" >"$Q/20261207-10000$n-proj-$s/note"
  done
  rjob "$Q" 20261207-110000-proj-hold failed /x/proj hold
  echo "wait for me" >"$Q/20261207-110000-proj-hold/held"
  state
  [ "$(q '.jobs | length')" = 10 ]
  for s in queued running gpu "done" blocked failed timeout skipped staged; do
    [ "$(q ".jobs[] | select(.branch == \"$s\") | .state")" = "$s" ]
  done
  [ "$(q '.jobs[] | select(.branch == "hold") | .state')" = held ]
  [ "$(q '.jobs[] | select(.branch == "queued") | "\(.title) \(.context) \(.group) \(.kind)"')" = "queued ctx queued null null" ]
  [ "$(q '.machines[0].busy')" = 1 ]
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"' | sort | tr '\n' ,)" = "blocked note blocked,failed note failed,skipped note skipped,timeout note timeout," ]
  [ "$(q '.needs_you[] | select(.kind == "failed") | .id')" = 20261207-100006-proj-failed ]
}

@test "a done job: a step per after= entry, each with its dir; checks, a missed PR and a PR to review need you" {
  local b="$Q/20261207-100000-proj-a"
  rjob "$Q" "${b##*/}" "done" /x/proj a after=review,lean,app
  rjob "$Q" "${b##*/}-review1" "done" /x/proj a review=1
  echo "R1: 2 fixed" >"$b-review1/note"
  rjob "$Q" "${b##*/}-review2" "done" /x/proj a review=2 step=lean
  echo "R2 lean: 0 findings" >"$b-review2/note"
  rjob "$Q" "${b##*/}-verify" "done" /x/proj a review=verify
  echo pass >"$b-verify/verify"
  echo 0 >"$b-verify/gate"
  echo https://github.com/o/proj/pull/7 >"$b-verify/pr"
  printf 'feat: the a\n\n**Context:** from pr.md\n' >"$b-verify/pr.md"
  state
  [ "$(q '.jobs | length')" = 1 ]
  [ "$(q '.jobs[0].steps[] | "\(.name) \(.state) \(.text)"' | tr '\n' ,)" = "agent done ,code done 2 fixed,lean done 0 findings,app done pass,gate done ,pr done https://github.com/o/proj/pull/7," ]
  [ "$(q '.jobs[0].steps | map(.dir | ltrimstr("20261207-100000-")) | join(",")')" = "proj-a,proj-a-review1,proj-a-review2,proj-a-verify,proj-a-verify,proj-a-verify" ]
  [ "$(q '.jobs[0] | "\(.title) · \(.pr)"')" = "feat: the a · https://github.com/o/proj/pull/7" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "review ${b##*/} PR #7 to review" ]
  echo 2 >"$b-verify/gate"
  state
  [ "$(q '.jobs[0].steps[4] | "\(.state) \(.text)"')" = "failed exit 2" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "checks ${b##*/}-verify Checks failed (exit 2)" ]
  echo 0 >"$b-verify/gate"
  echo "push failed" >"$b-verify/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"')" = "no_pr push failed" ]
  rjob "$Q" 20261207-090000-proj-b queued /x/proj b after=code,lean,blast-radius
  rjob "$Q" 20261207-090000-proj-c running /x/proj c after=code,lean
  rjob "$Q" 20261207-090000-proj-c-review1 running /x/proj c after=code,lean review=1 step=code
  state
  [ "$(q '.jobs[] | select(.branch == "b") | .steps | map("\(.name) \(.state) \(.dir)") | join(",")')" = "agent todo 20261207-090000-proj-b,code todo null,lean todo null,blast-radius todo null,gate todo null,pr todo null" ]
  [ "$(q '.jobs[] | select(.branch == "c") | .steps | map("\(.name) \(.state)") | join(",")')" = "agent running,code running,lean todo,gate todo,pr todo" ]
}

@test "a job with the old verify key: its check steps and its verify dir are steps" {
  local b="$Q/20261207-100000-proj-v"
  rjob "$Q" "${b##*/}" "done" /x/proj v after=code verify=app
  rjob "$Q" "${b##*/}-review1" "done" /x/proj v review=1
  rjob "$Q" "${b##*/}-verify" "done" /x/proj v review=verify
  echo dirty >"$b-verify/verify"
  state
  [ "$(q '.jobs[0].steps | map("\(.name) \(.dir | ltrimstr("20261207-100000-"))") | join(",")')" = "agent proj-v,code proj-v-review1,app proj-v-verify" ]
}

@test "a lane: one group of its items, its progress and state; a PR to review once no item runs" {
  rjob "$Q" 20261207-100000-proj-l "done" /x/proj l "lane=two light items" item=one
  rjob "$Q" 20261207-100001-proj-l running /x/proj l "lane=two light items" item=two
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100000-proj-l/pr"
  state
  [ "$(q '.groups | length')" = 1 ]
  [ "$(q '.groups[0] | "\(.group) \(.kind) \(.state) \(.progress.done)/\(.progress.total) \(.context) \(.jobs | join(","))"')" = \
    "/x/proj#l lane running 1/2 two light items 20261207-100000-proj-l,20261207-100001-proj-l" ]
  [ "$(q '.jobs[] | "\(.title) \(.group) \(.kind)"' | tr '\n' ,)" = "one /x/proj#l lane,two /x/proj#l lane," ]
  [ "$(q '.needs_you | length')" = 0 ]
  echo "done" >"$Q/20261207-100001-proj-l/status"
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100001-proj-l/pr"
  state
  [ "$(q '.groups[0] | "\(.state) \(.progress.done)/\(.progress.total) \(.pr)"')" = "done 2/2 https://github.com/o/proj/pull/9" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "review /x/proj#l PR #9 to review" ]
  rjob "$Q" 20261207-100002-proj-l failed /x/proj l "lane=two light items" item=three
  echo "later" >"$Q/20261207-100002-proj-l/held"
  state
  [ "$(q '.groups[0].state')" = held ]
  [ "$(q '[.needs_you[] | select(.kind == "review")] | length')" = 0 ]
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
  [ "$(q '.jobs[0].steps | map("\(.name) \(.state)") | join(",")')" = "code done,code running,gate todo,pr todo" ]
}

@test "archived review round 1: round 2 stays a step of its job and needs you" {
  rjob "$Q" 20261207-100000-proj-a "done" /x/proj a
  rjob "$Q" 20261207-100000-proj-a-review2 failed /x/proj a review=2
  state
  [ "$(q '.jobs | length')" = 1 ]
  [ "$(q '.jobs[0] | "\(.state) \(.steps | map("\(.name) \(.state)") | join(","))"')" = "failed agent done,code failed" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id)"')" = "failed 20261207-100000-proj-a-review2" ]
}

@test "a staged lane item: the job and the lane are staged; the done item's PR needs review" {
  rjob "$Q" 20261207-100000-proj-l "done" /x/proj l lane=x item=one
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100000-proj-l/pr"
  rjob "$Q" 20261207-100001-proj-l staged /x/proj l lane=x item=two
  state
  [ "$(q '.jobs[] | "\(.title) \(.state)"' | tr '\n' ,)" = "one done,two staged," ]
  [ "$(q '.groups[0].state')" = staged ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "review /x/proj#l PR #9 to review" ]
}

@test "a feature with a staged member: the member and the feature are staged" {
  printf '%s\n' '# Feature — f' '' '## Members' '' '- /x/proj fa' >"$F/f.md"
  rjob "$Q" 20261207-100000-proj-fa staged /x/proj fa
  state
  [ "$(q '.features[0] | "\(.state) \(.members[0].state)"')" = "staged staged" ]
  [ "$(q '.needs_you | length')" = 0 ]
}

@test "a feature member's failed push needs you although a later job on its branch is staged" {
  printf '%s\n' '# Feature — f' '' '## Members' '' '- /x/proj fa' >"$F/f.md"
  rjob "$Q" 20261207-100000-proj-fa "done" /x/proj fa
  echo "push failed" >"$Q/20261207-100000-proj-fa/pr"
  rjob "$Q" 20261207-100001-proj-fa staged /x/proj fa
  state
  [ "$(q '.features[0].members[0].state')" = no_pr ]
  [ "$(q '.needs_you | length')" = 1 ]
}

@test "a lane item that left its lane names its side branch; a SPEC.md that is no regular file is skipped" {
  local wt="$BATS_TEST_TMPDIR/wt"
  rjob "$Q" 20261207-100000-proj-l blocked /x/proj l lane=x item=one
  echo "blocked: need a key" >"$Q/20261207-100000-proj-l/note"
  echo l-one >"$Q/20261207-100000-proj-l/side"
  state
  [ "$(q '.needs_you[] | .text')" = "blocked: need a key → l-one" ]
  rjob "$Q" 20261207-100000-proj-c running /x/proj c
  echo 3 >"$Q/20261207-100000-proj-c/milestones"
  mkdir -p "$wt" && mkfifo "$wt/SPEC.md"
  echo "$wt" >"$Q/20261207-100000-proj-c/worktree"
  command -v timeout >/dev/null || skip "no timeout(1): a hang would not end"
  timeout 10 "$VIBE" queue state >/dev/null
}

@test "an item's failed push needs you only while no later job on the branch holds a PR" {
  rjob "$Q" 20261207-100000-proj-l "done" /x/proj l lane=x item=one
  echo "push failed" >"$Q/20261207-100000-proj-l/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"')" = "no_pr push failed" ]
  rjob "$Q" 20261207-100001-proj-l "done" /x/proj l lane=x item=two
  echo https://github.com/o/proj/pull/9 >"$Q/20261207-100001-proj-l/pr"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.text)"')" = "review PR #9 to review" ]
}

@test "a feature: its members, its state, the member with no job and no PR; then the human test and the merge" {
  printf '%s\n' '# Feature — f' '' '**Context:** two repos at once' '' '## Members' '' '- /x/proj fa' '- /x/other fb' '' '## Goal' '- /x/no not-a-member' >"$F/f.md"
  rjob "$Q" 20261207-100000-proj-fa "done" /x/proj fa
  echo https://github.com/o/proj/pull/3 >"$Q/20261207-100000-proj-fa/pr"
  state
  [ "$(q '.features[0] | "\(.group) \(.state) \(.progress.done)/\(.progress.total) \(.context)"')" = "f needs_you 1/2 two repos at once" ]
  [ "$(q '.features[0].members[] | "\(.repo) \(.branch) \(.state) \(.pr)"' | tr '\n' ,)" = "/x/proj fa done https://github.com/o/proj/pull/3,/x/other fb no_pr null," ]
  [ "$(q '.jobs[0] | "\(.group) \(.kind)"')" = "f feature" ]
  [ "$(q '.groups | length')" = 0 ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "no_pr f other · fb: no job runs and no PR is open" ]
  sed -i.bak 's|^- /x/other fb$|- /x/other fb https://github.com/o/other/pull/4|' "$F/f.md"
  state
  [ "$(q '.features[0] | "\(.state) \(.progress.done)/\(.progress.total)"')" = "your_test 2/2" ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "test f two repos at once" ]
  touch "$F/f.ready"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id)"')" = "merge f" ]
  echo "push failed" >"$Q/20261207-100000-proj-fa/pr"
  printf '%s\n' '- ' >>"$F/f.md"
  sed -i.bak 's|^- /x/proj fa.*|- /x/proj fa|' "$F/f.md"
  state
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "no_pr f proj · fa: push failed" ]
  echo https://github.com/o/proj/pull/3 >"$Q/20261207-100000-proj-fa/pr"
  echo "wait for me" >"$Q/20261207-100000-proj-fa/held"
  state
  [ "$(q '.features[0].state')" = needs_you ]
  [ "$(q '.needs_you[] | "\(.kind) \(.id) \(.text)"')" = "held f proj · fa: wait for me" ]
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
  mkdir -p "$r/.vibe-jobs" "$XDG_STATE_HOME/vibe/jobs/proj/toolkit-check"
  echo "ignored" >"$r/.vibe-jobs/toolkit-check.md"
  printf -- '---\nschedule: daily\noutput: report\n---\n\nCheck it.\n' >"$r/.vibe-jobs/mine.md"
  printf -- '---\nschedule: hourly\n---\n\nCheck it.\n' >"$r/.vibe-jobs/bad.md"
  date +%s >"$XDG_STATE_HOME/vibe/jobs/proj/toolkit-check/last-run"
  state
  [ "$(q '.recurring | length')" = 3 ]
  [ "$(q '.recurring[] | select(.job == "mine") | "\(.repo) \(.schedule) \(.day) \(.output) \(.last_run) \(.next_run) \(.state)"')" = "$r daily null report null $today due" ]
  [ "$(q '.recurring[] | select(.job == "toolkit-check") | "\(.schedule) \(.day) \(.output) \(.last_run) \(.state)"')" = "weekly sat report $today not due" ]
  [ "$(q '.recurring[] | select(.job == "toolkit-check") | .next_run')" \> "$today" ]
  [ "$(q '.recurring[] | select(.job == "bad") | "\(.next_run) \(.state)"')" = "null invalid" ]
}

@test "vibe queue state takes no argument" {
  run "$VIBE" queue state extra
  [ "$status" -eq 1 ]
  [[ "$output" == *"usage: vibe queue state"* ]] || false
}
