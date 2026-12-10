#!/usr/bin/env bats
#
# bin/vibe — queue settings and the unknown command, in throwaway repos with a bare origin.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  git_env
  # Never the real toolkit checkout; tests that want one set their own.
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
  export VIBE_ROOT="$BATS_TEST_TMPDIR"
}

# make_kit — a fake toolkit checkout with one tracked file, install.sh.
make_kit() {
  local t
  t="$(make_repo kit)"
  echo "#!/bin/sh" >"$t/install.sh"
  git -C "$t" add install.sh
  git -C "$t" commit -q -m "installer"
  git -C "$t" push -q origin main
  printf '%s' "$t"
}

@test "an unknown command, or none, prints one line that lists the commands" {
  run "$VIBE" jobs --all
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown command 'jobs'"*"vibe queue|job|server-remove" ]] || false
  [ "${#lines[@]}" -eq 1 ]
  run "$VIBE"
  [ "$status" -ne 0 ]
  [[ "$output" == "vibe: unknown command ''"*"vibe queue|job|server-remove" ]] || false
}

@test "--help stops with the usage line of its own command" {
  local c
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  for c in "queue add:[--now] <dir>..." "queue run:--<agent> [--drain], e.g. --claude" "job due:[--dry]" "job run:<repo> <job>"; do
    # shellcheck disable=SC2086  # split the subcommand words
    run "$VIBE" ${c%%:*} --help
    [ "$status" -eq 1 ]
    [ "$output" = "vibe: usage: vibe ${c%%:*} ${c#*:}" ]
  done
}

@test "queue settings: JSON with the toolkit commit, its state lines, each claude-rc@ server, the conf dir with ~" {
  local t d="$HOME/.config/systemd/user"
  t="$(make_kit)"
  mkdir -p "$HOME/.config/vibe" "$d/default.target.wants"
  echo server >"$HOME/.config/vibe/role"
  touch "$d/claude-rc@box.service" "$d/default.target.wants/claude-rc@kit.service"
  echo dirty >>"$t/install.sh"
  VIBE_TOOLKIT="$t" run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  jq -e --arg c "$(git -C "$t" rev-parse --short HEAD)" --arg l "toolkit checkout $t has uncommitted changes" \
    '. == {commit: $c, toolkit: [$l], servers: ["box", "kit"], conf: "~/.config/vibe"}' <<<"$output"
}

@test "unit: the server starts only with role 'server'" {
  local unit="$REPO_ROOT/claude/systemd/claude-rc@.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$unit"
}

@test "bin/vibe, bin/vibe-web, bin/vibe-state and web/ name no research, workspace, tool job or tool run term" {
  run grep -rliE --exclude-dir=node_modules 'research|workspace|tool[- ](job|run)' "$REPO_ROOT/bin/vibe" "$REPO_ROOT/bin/vibe-web" "$REPO_ROOT/bin/vibe-state" "$REPO_ROOT/web"
  [ "$status" -eq 1 ]
}
