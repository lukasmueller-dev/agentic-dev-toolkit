#!/usr/bin/env bats
#
# bin/vibe — update-toolkit, the client role and the unknown command, in throwaway repos with a bare origin.
# Stubs for `systemctl` and `ssh` record their calls under $STUBS.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  git_env
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  PATH="$STUBS:$PATH"
  # Never the real toolkit checkout; tests that want one set their own.
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
  export VIBE_ROOT="$BATS_TEST_TMPDIR"
}

# make_kit — a fake toolkit checkout whose install.sh logs its arguments.
make_kit() {
  local t
  t="$(make_repo kit)"
  printf '#!/bin/sh\necho "install $*" >>"%s/install.log"\n' "$STUBS" >"$t/install.sh"
  chmod +x "$t/install.sh"
  git -C "$t" add install.sh
  git -C "$t" commit -q -m "installer"
  git -C "$t" push -q origin main
  printf '%s' "$t"
}

@test "update-toolkit: pulls, then runs install and doctor" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  git -C "$o" commit -q --allow-empty -m "newer toolkit"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(git -C "$t" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
  [ "$(cat "$STUBS/install.log")" = "$(printf 'install \ninstall doctor')" ]
}

@test "update-toolkit: refuses a dirty or off-main checkout and changes nothing" {
  local t
  t="$(make_kit)"
  echo x >>"$t/install.sh"
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -ne 0 ]
  git -C "$t" checkout -q -- install.sh
  git -C "$t" switch -q -c side
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -ne 0 ]
  [ ! -e "$STUBS/install.log" ]
}

@test "update-toolkit: a changed unit reloads systemd on a server only" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  printf '#!/bin/sh\necho "$@" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  mkdir -p "$o/claude/systemd"
  echo "[Unit]" >"$o/claude/systemd/claude-rc@.service"
  git -C "$o" add claude
  git -C "$o" commit -q -m "unit"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  echo "[Unit] changed" >"$o/claude/systemd/claude-rc@.service"
  git -C "$o" commit -q -am "unit again"
  git -C "$o" push -q origin main
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  grep -qx -- "--user daemon-reload" "$STUBS/systemctl.log"
  [[ "$output" == *"restart 'claude-rc@*'"* ]] || false
  # Another unit changes with its program: the reload comes before the restart, so the restart uses the new unit.
  rm "$STUBS/systemctl.log"
  echo "[Service] KillMode=process" >"$o/claude/systemd/vibe-web.service"
  mkdir -p "$o/bin"
  echo two >"$o/bin/vibe-web"
  git -C "$o" add claude bin
  git -C "$o" commit -q -m "endpoint and its unit"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "$(printf -- '--user daemon-reload\n--user try-restart vibe-web.service')" ]
}

@test "update-toolkit: a server with vibe-triage.timer linked stops and disables it once" {
  local t o ud="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  printf '#!/bin/sh\necho "$@" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  mkdir -p "$HOME/.config/vibe" "$ud/timers.target.wants"
  echo server >"$HOME/.config/vibe/role"
  ln -s "$HOME/.claude/systemd/vibe-triage.timer" "$ud/vibe-triage.timer"
  ln -s "$ud/vibe-triage.timer" "$ud/timers.target.wants/vibe-triage.timer"
  echo two >"$o/README.md"
  git -C "$o" add README.md
  git -C "$o" commit -q -m "no unit change"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "$(printf -- '--user disable --now vibe-triage.timer vibe-triage.service\n--user daemon-reload')" ]
  [[ "$output" == *"triage timer stopped and disabled"* ]] || false
  [ ! -L "$ud/vibe-triage.timer" ]
  [ ! -L "$ud/timers.target.wants/vibe-triage.timer" ]
  # Once: the next update finds no link.
  rm "$STUBS/systemctl.log"
  echo three >"$o/README.md"
  git -C "$o" commit -q -am "again"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ ! -f "$STUBS/systemctl.log" ]
}

@test "update-toolkit: a changed runner or endpoint restarts its unit on a server only" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  printf '#!/bin/sh\necho "$@" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  mkdir -p "$o/bin" "$o/skills/_lib"
  echo one >"$o/bin/vibe"
  echo one >"$o/skills/_lib/lib.sh"
  git -C "$o" add bin skills
  git -C "$o" commit -q -m "runner"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  echo two >"$o/bin/vibe"
  git -C "$o" commit -q -am "vibe changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  [[ "$output" == *"runner restarted"* ]] || false
  rm "$STUBS/systemctl.log"
  echo two >"$o/skills/_lib/lib.sh"
  git -C "$o" commit -q -am "lib changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  rm "$STUBS/systemctl.log"
  git -C "$o" commit -q --allow-empty -m "other"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  echo two >"$o/bin/vibe-web"
  git -C "$o" add bin
  git -C "$o" commit -q -m "endpoint changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user try-restart vibe-web.service" ]
  # vibe-web reads its extension routes at its start: an extension change restarts it too.
  rm "$STUBS/systemctl.log"
  mkdir -p "$o/extensions/x" && echo one >"$o/extensions/x/x"
  git -C "$o" add extensions
  git -C "$o" commit -q -m "extension changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user try-restart vibe-web.service" ]
}

@test "an unknown command, or none, prints one line that lists the commands" {
  run "$VIBE" jobs --all
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown command 'jobs'"*"vibe ext|queue|job|update-toolkit|server-remove" ]] || false
  [ "${#lines[@]}" -eq 1 ]
  run "$VIBE"
  [ "$status" -ne 0 ]
  [[ "$output" == "vibe: unknown command ''"*"vibe ext|queue|job|update-toolkit|server-remove" ]] || false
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

@test "queue settings: the toolkit commit, its state lines, one line per claude-rc@ server, the conf dir with ~" {
  local t d="$HOME/.config/systemd/user"
  t="$(make_kit)"
  mkdir -p "$HOME/.config/vibe" "$d/default.target.wants"
  echo server >"$HOME/.config/vibe/role"
  touch "$d/claude-rc@box.service" "$d/default.target.wants/claude-rc@kit.service"
  echo dirty >>"$t/install.sh"
  VIBE_TOOLKIT="$t" run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  [ "$output" = "commit	$(git -C "$t" rev-parse --short HEAD)
toolkit	toolkit checkout $t has uncommitted changes
server	box
server	kit
conf	~/.config/vibe" ]
}

@test "unit: the server starts only with role 'server'" {
  local unit="$REPO_ROOT/claude/systemd/claude-rc@.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$unit"
}

@test "client: queue status, state and report run on the server over ssh" {
  printf '#!/bin/sh\necho "$@" >>"%s/ssh.log"\necho "from server"\n' "$STUBS" >"$STUBS/ssh"
  chmod +x "$STUBS/ssh"
  mkdir -p "$HOME/.config/vibe"
  echo "client turing" >"$HOME/.config/vibe/role"
  run "$VIBE" queue status
  [ "$status" -eq 0 ]
  [ "$output" = "from server" ]
  "$VIBE" queue report
  "$VIBE" queue state
  [ "$(sed -n 1p "$STUBS/ssh.log")" = "turing \$HOME/bin/vibe queue status" ]
  [ "$(sed -n 3p "$STUBS/ssh.log")" = "turing \$HOME/bin/vibe queue state" ]
}

@test "client: queue and job commands that change state stop, ssh not called" {
  printf '#!/bin/sh\necho "$@" >>"%s/ssh.log"\n' "$STUBS" >"$STUBS/ssh"
  chmod +x "$STUBS/ssh"
  mkdir -p "$HOME/.config/vibe"
  echo "client turing" >"$HOME/.config/vibe/role"
  for c in "queue add x" "queue pause" "queue run --claude" "job due" "job run proj health"; do
    # shellcheck disable=SC2086  # split the subcommand words
    run "$VIBE" $c
    [ "$status" -ne 0 ]
    [[ "$output" == *"the queue runs on the server — ssh turing"* ]] || false
  done
  [ ! -e "$STUBS/ssh.log" ]
}

@test "client: no server configured stops every queue command" {
  run "$VIBE" queue status
  [ "$status" -ne 0 ]
  [[ "$output" == *"no server configured"* ]] || false
  mkdir -p "$HOME/.config/vibe"
  echo client >"$HOME/.config/vibe/role"
  run "$VIBE" job due
  [ "$status" -ne 0 ]
  [[ "$output" == *"no server configured"* ]] || false
}
