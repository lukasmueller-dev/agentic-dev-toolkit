#!/usr/bin/env bats
#
# bin/agentic-dev — update, in throwaway repos with a bare origin.
# A stub `systemctl` records its calls under $STUBS.

load helper

DEV="$REPO_ROOT/bin/agentic-dev"

setup() {
  git_env
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  PATH="$STUBS:$PATH"
  # Never the real toolkit checkout; tests that want one set their own.
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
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

@test "update: pulls, then runs install and doctor" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  git -C "$o" commit -q --allow-empty -m "newer toolkit"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ "$(git -C "$t" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
  [ "$(cat "$STUBS/install.log")" = "$(printf 'install \ninstall doctor')" ]
}

@test "update: refuses a dirty or off-main checkout and changes nothing" {
  local t
  t="$(make_kit)"
  echo x >>"$t/install.sh"
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  git -C "$t" checkout -q -- install.sh
  git -C "$t" switch -q -c side
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  [ ! -e "$STUBS/install.log" ]
}

@test "update: a changed unit reloads systemd on a server only" {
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
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  echo "[Unit] changed" >"$o/claude/systemd/claude-rc@.service"
  git -C "$o" commit -q -am "unit again"
  git -C "$o" push -q origin main
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  VIBE_TOOLKIT="$t" run "$DEV" update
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
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "$(printf -- '--user daemon-reload\n--user try-restart vibe-web.service')" ]
}

@test "update: a server with vibe-triage.timer linked stops and disables it once" {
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
  VIBE_TOOLKIT="$t" run "$DEV" update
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
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ ! -f "$STUBS/systemctl.log" ]
}

@test "update: a changed runner or endpoint restarts its unit on a server only" {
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
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  echo two >"$o/bin/vibe"
  git -C "$o" commit -q -am "vibe changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  [[ "$output" == *"runner restarted"* ]] || false
  rm "$STUBS/systemctl.log"
  echo two >"$o/skills/_lib/lib.sh"
  git -C "$o" commit -q -am "lib changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  rm "$STUBS/systemctl.log"
  git -C "$o" commit -q --allow-empty -m "other"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ ! -e "$STUBS/systemctl.log" ]
  echo two >"$o/bin/vibe-web"
  git -C "$o" add bin
  git -C "$o" commit -q -m "endpoint changed"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user try-restart vibe-web.service" ]
}

@test "update: a failed install or doctor still reloads and restarts what changed, then fails" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  printf '#!/bin/sh\necho "$@" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  # As with a failed page build, the install fails and doctor passes.
  # shellcheck disable=SC2016 # the fake installer's own $1
  printf '#!/bin/sh\n[ "$1" = doctor ]\n' >"$o/install.sh"
  mkdir -p "$o/bin" "$o/claude/systemd"
  echo one >"$o/bin/vibe"
  echo one >"$o/bin/vibe-web"
  echo "[Unit]" >"$o/claude/systemd/vibe-queue.service"
  git -C "$o" add install.sh bin claude
  git -C "$o" commit -q -m "runner, endpoint, unit and a failing install"
  git -C "$o" push -q origin main
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "$(printf -- '--user daemon-reload\n--user restart vibe-queue.service\n--user try-restart vibe-web.service')" ]
  [[ "$output" == *"agentic-dev: install.sh failed" ]] || false
  # Both fail. The message names the install.
  rm "$STUBS/systemctl.log"
  printf '#!/bin/sh\nexit 1\n' >"$o/install.sh"
  echo two >"$o/bin/vibe"
  git -C "$o" commit -q -am "doctor fails too"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  [[ "$output" == *"agentic-dev: install.sh failed" ]] || false
  # Only doctor fails.
  rm "$STUBS/systemctl.log"
  # shellcheck disable=SC2016 # the fake installer's own $1
  printf '#!/bin/sh\n[ "$1" != doctor ]\n' >"$o/install.sh"
  echo three >"$o/bin/vibe"
  git -C "$o" commit -q -am "only doctor fails"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue.service" ]
  [[ "$output" == *"agentic-dev: doctor reports problems" ]] || false
}

@test "update: on a server, a failed page build fails the update" {
  local t
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  # Run the real installer in a separate toolkit checkout.
  t="$(make_repo kit)"
  git -C "$REPO_ROOT" ls-files | tar -C "$REPO_ROOT" -cf - -T - | tar -C "$t" -xf -
  git -C "$t" add -A
  git -C "$t" commit -q -m "toolkit"
  git -C "$t" push -q origin main
  printf '#!/bin/sh\nexit 1\n' >"$STUBS/npm"
  printf '#!/bin/sh\n' >"$STUBS/claude"
  printf '#!/bin/sh\n' >"$STUBS/systemctl"
  chmod +x "$STUBS/npm" "$STUBS/claude" "$STUBS/systemctl"
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  VIBE_TOOLKIT="$t" run "$DEV" update
  [ "$status" -ne 0 ]
  [[ "$output" == *"the queue page build failed"*"agentic-dev: install.sh failed"* ]] || false
}

@test "an unknown command, or none, prints one line that lists the commands" {
  run "$DEV" upgrade
  [ "$status" -ne 0 ]
  [ "$output" = "agentic-dev: unknown command 'upgrade' — usage: agentic-dev update" ]
  run "$DEV"
  [ "$status" -ne 0 ]
  [ "$output" = "agentic-dev: unknown command '' — usage: agentic-dev update" ]
  run "$DEV" update --help
  [ "$status" -ne 0 ]
  [ "$output" = "agentic-dev: usage: agentic-dev update" ]
}
