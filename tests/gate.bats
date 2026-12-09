#!/usr/bin/env bats
#
# .vibe-jobs/gate — the merge gate of agent PRs, run the way the runner runs it (`bash -c`), in a throwaway repo.
# Commits before `job` land on main (the base); commits after it are the job's change.

load helper

setup() {
  git_env
  work="$(make_repo gate)"
}

# gate — the gate's text under `bash -c` in the repo, as `job_gate` in bin/vibe runs it.
gate() { (cd "$work" && bash -c "$(cat "$REPO_ROOT/.vibe-jobs/gate")"); }

# change FILE CONTENT — commit FILE on the current branch.
change() {
  mkdir -p "$work/$(dirname "$1")"
  printf '%s\n' "$2" >"$work/$1"
  git -C "$work" add "$1"
  git -C "$work" commit -q -m "change $1"
}

# job — push main, then branch the job off it.
job() {
  git -C "$work" push -q origin main
  git -C "$work" checkout -q -b job
}

# red_suite NAME BODY — a tests/NAME.bats on main with one red test; BODY is its first line.
red_suite() {
  change "tests/$1.bats" "$(printf '#!/usr/bin/env bats\n%s\n@test "red" { false; }' "$2")"
}

@test "a shellcheck error in a changed shell file fails the gate" {
  job
  change bin/tool $'#!/usr/bin/env bash\necho $1'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: shellcheck"* ]] || false
}

@test "a shfmt difference in a changed shell file fails the gate" {
  job
  change bin/tool $'#!/usr/bin/env bash\necho   "$1"'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: shfmt -d -i 2 -ci"* ]] || false
}

@test "a clean change passes the gate" {
  job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -eq 0 ]
  [[ "$output" == *"gate: ok"* ]] || false
}

@test "no change passes the gate" {
  job
  run gate
  [ "$status" -eq 0 ]
  [[ "$output" == *"gate: no changed files"* ]] || false
}

@test "a changed file that is not a shell file is not linted" {
  job
  change notes.txt $'echo $1\nif then'
  run gate
  [ "$status" -eq 0 ]
}

@test "a changed shell file with a non-ASCII name is linted" {
  job
  change 'bin/tëst' $'#!/usr/bin/env bash\necho $1'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: shellcheck"* ]] || false
}

@test "a name the gate cannot read fails the gate, never passes it" {
  job
  change 'bin/a"b' $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: shfmt -f"* ]] || false
}

@test "a changed .bats file runs, and fails the gate when red" {
  job
  red_suite new "# nothing"
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/new.bats"* ]] || false
}

@test "a red bats file that names a changed path fails the gate" {
  red_suite tool "# bin/tool"
  job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/tool.bats"* ]] || false
}

@test "a bats file that names only a longer path is not run" {
  red_suite tool "# bin/tool-extra"
  job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -eq 0 ]
}

@test "a deleted path still selects the bats files that name it" {
  change bin/old $'#!/usr/bin/env bash\necho "$1"'
  red_suite old "# bin/old"
  job
  git -C "$work" rm -q bin/old
  git -C "$work" commit -q -m "drop bin/old"
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/old.bats"* ]] || false
}

@test "a changed bats helper selects the bats files that load it" {
  change tests/helper.bash $'#!/usr/bin/env bash\ntrue'
  red_suite uses "load helper"
  job
  change tests/helper.bash $'#!/usr/bin/env bash\nfalse'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/uses.bats"* ]] || false
}

@test "a bats helper does not select a suite that loads a longer name" {
  change tests/helper.bash $'#!/usr/bin/env bash\ntrue'
  red_suite uses "load helper_extra"
  job
  change tests/helper.bash $'#!/usr/bin/env bash\ntrue # changed'
  run gate
  [ "$status" -eq 0 ]
}

@test "a changed test file runs tests/suite.bats, which scans tests/*.bats by glob" {
  red_suite suite "# \"\$REPO_ROOT\"/tests/*.bats"
  job
  change tests/other.bats $'#!/usr/bin/env bats\n@test "green" { true; }'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/suite.bats"* ]] || false
}

@test "a changed file selects the bats files that name its directory" {
  red_suite dir "# skills/dev-x"
  job
  change skills/dev-x/SKILL.md "# a skill"
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/dir.bats"* ]] || false
}

@test "a changed file selects the bats files that name a script that sources it" {
  change lib/lib.sh $'#!/usr/bin/env bash\ntrue'
  change bin/tool $'#!/usr/bin/env bash\n. "$(dirname "$0")/../lib/lib.sh"'
  red_suite tool "# bin/tool"
  job
  change lib/lib.sh $'#!/usr/bin/env bash\ntrue # changed'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/tool.bats"* ]] || false
}

@test "a bats file with a space in its name runs whole" {
  red_suite "my suite" "# bin/tool"
  job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/my suite.bats"* ]] || false
}
