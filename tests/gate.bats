#!/usr/bin/env bats
#
# .vibe-jobs/gate — the merge gate of agent PRs, run the way the runner runs it (`bash -c`), in a throwaway repo.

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

@test "a shellcheck error in a changed shell file fails the gate" {
  git -C "$work" checkout -q -b job
  change bin/tool $'#!/usr/bin/env bash\necho $1'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: shellcheck"* ]] || false
}

@test "a clean change passes the gate" {
  git -C "$work" checkout -q -b job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -eq 0 ]
  [[ "$output" == *"gate: ok"* ]] || false
}

@test "a red bats file that names a changed path fails the gate" {
  change tests/tool.bats $'#!/usr/bin/env bats\n# bin/tool\n@test "red" { false; }'
  git -C "$work" push -q origin main
  git -C "$work" checkout -q -b job
  change bin/tool $'#!/usr/bin/env bash\necho "$1"'
  run gate
  [ "$status" -ne 0 ]
  [[ "$output" == *"gate: FAILED: bats tests/tool.bats"* ]] || false
}
