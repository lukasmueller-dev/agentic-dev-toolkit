#!/usr/bin/env bats
#
# bin/vibe — start, sync and status in throwaway repos with a bare origin.
# Stubs for `code`, `gh` and `systemctl` record their calls under $STUBS.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  git_env
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  printf '#!/bin/sh\necho "$@" >>"%s/code.log"\n' "$STUBS" >"$STUBS/code"
  printf '#!/bin/sh\ncat "%s/gh.out" 2>/dev/null\n' "$STUBS" >"$STUBS/gh"
  chmod +x "$STUBS/code" "$STUBS/gh"
  PATH="$STUBS:$PATH"
  # No toolkit check against the real origin; tests that want it set their own.
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
  export VIBE_ROOT="$BATS_TEST_TMPDIR"
}

@test "start: a new task branches from origin/main, untracked, and opens VS Code" {
  local r o
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" commit -q --allow-empty -m "newer main"
  git -C "$o" push -q origin main
  cd "$r"
  run "$VIBE" start "My Task"
  [ "$status" -eq 0 ]
  [ -d "$r/.claude/worktrees/my-task" ]
  [ "$(git -C "$r/.claude/worktrees/my-task" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
  run git -C "$r/.claude/worktrees/my-task" rev-parse --abbrev-ref '@{u}'
  [ "$status" -ne 0 ]
  grep -qx "$r/.claude/worktrees/my-task" "$STUBS/code.log"
  [ "$(grep -cxF '.claude/worktrees/' "$r/.git/info/exclude")" -eq 1 ]
  [ -z "$(git -C "$r" status --porcelain)" ]
}

@test "start: adopts a branch pushed from another machine" {
  local r o
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c feat
  git -C "$o" commit -q --allow-empty -m "work elsewhere"
  git -C "$o" push -q -u origin feat
  run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  [ "$(git -C "$r/.claude/worktrees/feat" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
}

@test "start: reopens an existing worktree and fast-forwards it" {
  local r o
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c feat
  git -C "$o" push -q -u origin feat
  "$VIBE" start -C "$r" feat
  git -C "$o" commit -q --allow-empty -m "later work"
  git -C "$o" push -q origin feat
  run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  [ "$(git -C "$r" worktree list | wc -l | tr -d ' ')" -eq 2 ]
  [ "$(git -C "$r/.claude/worktrees/feat" rev-parse HEAD)" = "$(git -C "$o" rev-parse HEAD)" ]
}

@test "start: prints the open PR of the branch" {
  local r
  r="$(make_repo proj)"
  printf 'feat\thttps://example.com/pull/7\nother\thttps://example.com/pull/8\n' >"$STUBS/gh.out"
  run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  [[ "$output" == *"PR:       https://example.com/pull/7"* ]] || false
  [[ "$output" != *"pull/8"* ]] || false
}

@test "start: without code, prints the path and succeeds" {
  local r
  r="$(make_repo proj)"
  rm "$STUBS/code"
  PATH="$(path_without code)" run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  [[ "$output" == *"worktree: $r/.claude/worktrees/feat"* ]] || false
}

@test "start: names app sessions <repo>-<task> and keeps the setting out of git" {
  local r f
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" feat
  f="$r/.claude/worktrees/feat/.claude/settings.local.json"
  [ "$(jq -r '.env.CLAUDE_REMOTE_CONTROL_SESSION_NAME_PREFIX' "$f")" = proj-feat ]
  grep -qxF '.claude/settings.local.json' "$r/.git/info/exclude"
  [ -z "$(git -C "$r/.claude/worktrees/feat" status --porcelain)" ]
  jq '.permissions = {"allow": ["Bash(ls)"]}' "$f" >"$f.tmp" && mv "$f.tmp" "$f"
  "$VIBE" start -C "$r" feat
  [ "$(jq -r '.permissions.allow[0]' "$f")" = "Bash(ls)" ]
  [ "$(grep -cxF '.claude/settings.local.json' "$r/.git/info/exclude")" -eq 1 ]
}

@test "start: without jq, writes a new name file but leaves an existing one alone" {
  local r f
  r="$(make_repo proj)"
  PATH="$(path_without jq)" run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  f="$r/.claude/worktrees/feat/.claude/settings.local.json"
  grep -q '"CLAUDE_REMOTE_CONTROL_SESSION_NAME_PREFIX": "proj-feat"' "$f"
  echo '{"other": 1}' >"$f"
  PATH="$(path_without jq)" run "$VIBE" start -C "$r" feat
  [ "$status" -eq 0 ]
  [[ "$output" == *"no jq; session name not set"* ]] || false
  [ "$(cat "$f")" = '{"other": 1}' ]
}

@test "start: refuses the default branch and a missing task" {
  local r
  r="$(make_repo proj)"
  run "$VIBE" start -C "$r" main
  [ "$status" -ne 0 ]
  run "$VIBE" start -C "$r"
  [ "$status" -ne 0 ]
}

@test "sync: pushes new and ahead branches, skips a branch without commits" {
  local r
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" new-work
  "$VIBE" start -C "$r" nothing-yet
  git -C "$r/.claude/worktrees/new-work" commit -q --allow-empty -m "work"
  cd "$r"
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"pushed"*"proj/new-work"* ]] || false
  [[ "$output" == *"empty"*"proj/nothing-yet"* ]] || false
  git -C "$r" show-ref --verify --quiet refs/remotes/origin/new-work
  run git -C "$r" ls-remote --heads origin nothing-yet
  [ -z "$output" ]
  git -C "$r/.claude/worktrees/new-work" commit -q --allow-empty -m "more"
  run "$VIBE" sync
  [[ "$output" == *"pushed"*"proj/new-work"* ]] || false
  [ "$(git -C "$r" rev-parse origin/new-work)" = "$(git -C "$r/.claude/worktrees/new-work" rev-parse HEAD)" ]
}

@test "sync: marks a main checkout that is not on the default branch" {
  local r
  r="$(make_repo proj)"
  cd "$r"
  run "$VIBE" sync
  [[ "$output" != *"off main"* ]] || false
  git -C "$r" switch -q -c side
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"proj "*"side"*"off main"* ]] || false
}

@test "sync: a branch whose upstream was deleted is gone, not merged, and never pushed again" {
  local r
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" done-task
  git -C "$r/.claude/worktrees/done-task" commit -q --allow-empty -m "work"
  cd "$r"
  "$VIBE" sync
  git -C "$r" push -q origin --delete done-task
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"gone"*"proj/done-task"*"/worktree-cleanup"* ]] || false
  run grep -q '^merged ' <<<"$output"
  [ "$status" -ne 0 ]
  run git -C "$r" ls-remote --heads origin done-task
  [ -z "$output" ]
}

@test "toolkit check: sync ignores the fetch cache" {
  local t o r
  t="$(make_repo kit)"
  o="$(clone_repo kit kit-other)"
  r="$(make_repo proj)"
  cd "$r"
  VIBE_TOOLKIT="$t" VIBE_FETCH_INTERVAL=3600 "$VIBE" sync
  git -C "$o" commit -q --allow-empty -m "merged a minute ago"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" VIBE_FETCH_INTERVAL=3600 run "$VIBE" status --claude
  [[ "$output" != *"behind origin/main"* ]] || false
  VIBE_TOOLKIT="$t" VIBE_FETCH_INTERVAL=3600 run "$VIBE" sync
  [[ "$output" == *"toolkit is 1 commits behind origin/main"* ]] || false
}

@test "sync: never pushes an app session branch that has no upstream" {
  local r
  r="$(make_repo proj)"
  git -C "$r" worktree add -q -b worktree-snug "$r/.claude/worktrees/snug"
  git -C "$r/.claude/worktrees/snug" commit -q --allow-empty -m "session work"
  cd "$r"
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"local"*"proj/snug"* ]] || false
  run git -C "$r" ls-remote --heads origin worktree-snug
  [ -z "$output" ]
}

@test "sync: fast-forwards a clean branch, reports dirty and diverged ones" {
  local r o
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  for b in clean dirty split; do
    git -C "$o" switch -q -c "$b" main
    git -C "$o" push -q -u origin "$b"
    "$VIBE" start -C "$r" "$b"
    git -C "$o" commit -q --allow-empty -m "remote $b"
    git -C "$o" push -q origin "$b"
  done
  echo x >"$r/.claude/worktrees/dirty/x.txt"
  git -C "$r/.claude/worktrees/split" commit -q --allow-empty -m "local split"
  cd "$r"
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"pulled"*"proj/clean"* ]] || false
  [[ "$output" == *"behind"*"proj/dirty"*"dirty"* ]] || false
  [[ "$output" == *"diverged"*"proj/split"* ]] || false
  [ -f "$r/.claude/worktrees/dirty/x.txt" ]
  [ "$(git -C "$r/.claude/worktrees/clean" rev-parse HEAD)" = "$(git -C "$o" rev-parse clean)" ]
}

@test "sync --wip: commits and pushes a dirty task branch, never main" {
  local r
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" feat
  echo x >"$r/.claude/worktrees/feat/x.txt"
  echo y >"$r/main-edit.txt"
  cd "$r"
  run "$VIBE" sync --wip
  [ "$status" -eq 0 ]
  [[ "$output" == *"pushed"*"proj/feat"*"wip committed"* ]] || false
  [ "$(git -C "$r" log -1 --format=%s origin/feat | cut -c1-4)" = "wip:" ]
  [ -f "$r/main-edit.txt" ]
  [ -n "$(git -C "$r" status --porcelain)" ]
  [ "$(git -C "$r" rev-list --count main)" -eq 1 ]
}

@test "sync: a relative core.hooksPath runs no hook of the worktrees it commits, pushes and fast-forwards" {
  local r o m="$BATS_TEST_TMPDIR/hooked"
  r="$(make_repo proj)"
  hook_files "$r" "$m" pre-push post-commit post-merge
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c clean main
  git -C "$o" push -q -u origin clean
  for b in clean ahead dirty; do "$VIBE" start -C "$r" "$b"; done
  git -C "$o" commit -q --allow-empty -m "remote clean"
  git -C "$o" push -q origin clean
  git -C "$r/.claude/worktrees/ahead" commit -q --allow-empty -m "work"
  echo x >"$r/.claude/worktrees/dirty/x.txt"
  git -C "$r" config core.hooksPath .githooks
  cd "$r"
  run "$VIBE" sync --wip
  [ "$status" -eq 0 ]
  [[ "$output" == *"pulled"*"proj/clean"* ]] || false
  [[ "$output" == *"pushed"*"proj/ahead"* ]] || false
  [[ "$output" == *"pushed"*"proj/dirty"*"wip committed"* ]] || false
  [ ! -e "$m" ]
}

@test "sync: a git-lfs branch is not pushed with hooks off; without git-lfs installed it is" {
  local r w="" lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" big
  w="$r/.claude/worktrees/big"
  echo '*.bin filter=lfs diff=lfs merge=lfs -text' >"$w/.gitattributes"
  echo x >"$w/big.bin"
  git -C "$w" add .gitattributes big.bin && git -C "$w" commit -q -m "feat: lfs"
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  cd "$r"
  PATH="$lfs:$PATH" run "$VIBE" sync
  [ "$status" -ne 0 ]
  [[ "$output" == *"error"*"proj/big"*"git-lfs: push by hand"* ]] || false
  [ -z "$(git -C "$r" ls-remote origin refs/heads/big)" ]
  PATH="$(path_without git-lfs)" run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"pushed"*"proj/big"* ]] || false
  [ -n "$(git -C "$r" ls-remote origin refs/heads/big)" ]
}

@test "sync: a git-lfs branch is pushed while its new commits change no LFS path; one that adds an LFS file is refused" {
  local r w="" lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" big
  w="$r/.claude/worktrees/big"
  echo '*.bin filter=lfs diff=lfs merge=lfs -text' >"$w/.gitattributes"
  echo x >"$w/notes.txt"
  git -C "$w" add .gitattributes notes.txt && git -C "$w" commit -q -m "feat: lfs"
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  cd "$r"
  PATH="$lfs:$PATH" run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"pushed"*"proj/big"* ]] || false
  [ -n "$(git -C "$r" ls-remote origin refs/heads/big)" ]
  echo x >"$w/big.bin"
  git -C "$w" add big.bin && git -C "$w" commit -q -m "feat: add an LFS file"
  PATH="$lfs:$PATH" run "$VIBE" sync
  [ "$status" -ne 0 ]
  [[ "$output" == *"error"*"proj/big"*"git-lfs: push by hand"* ]] || false
  [ "$(git -C "$r" ls-remote origin refs/heads/big | cut -f1)" != "$(git -C "$w" rev-parse HEAD)" ]
}

@test "sync: an LFS mapping in .git/info/attributes, with no committed .gitattributes, also stops the push" {
  local r w lfs="$BATS_TEST_TMPDIR/lfs"
  r="$(make_repo proj)"
  "$VIBE" start -C "$r" big
  w="$r/.claude/worktrees/big"
  echo x >"$w/big.bin"
  git -C "$w" add big.bin && git -C "$w" commit -q -m "work"
  printf '*.bin filter=lfs diff=lfs merge=lfs -text\n' >>"$r/.git/info/attributes"
  mkdir -p "$lfs" && printf '#!/bin/sh\n' >"$lfs/git-lfs" && chmod +x "$lfs/git-lfs"
  cd "$r"
  PATH="$lfs:$PATH" run "$VIBE" sync
  [ "$status" -ne 0 ]
  [[ "$output" == *"error"*"proj/big"*"git-lfs: push by hand"* ]] || false
  [ -z "$(git -C "$r" ls-remote origin refs/heads/big)" ]
}

@test "sync: the default branch is never pushed, also from a linked worktree (no hook guards it)" {
  local r w="$BATS_TEST_TMPDIR/onmain"
  r="$(make_repo proj)"
  git -C "$r" switch -q -c feat
  git -C "$r" worktree add -q "$w" main
  git -C "$w" commit -q --allow-empty -m "local on main"
  cd "$r"
  run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"ahead"*"proj/onmain"*"main"*"the default branch is never pushed"* ]] || false
  [ "$(git -C "$r" ls-remote origin refs/heads/main | cut -f1)" != "$(git -C "$w" rev-parse HEAD)" ]
}

@test "sync: a locked worktree is pushed but not fast-forwarded" {
  local r o
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" switch -q -c held
  git -C "$o" push -q -u origin held
  "$VIBE" start -C "$r" held
  git -C "$r" worktree lock "$r/.claude/worktrees/held"
  git -C "$o" commit -q --allow-empty -m "remote work"
  git -C "$o" push -q origin held
  cd "$r"
  run "$VIBE" sync
  [[ "$output" == *"behind"*"proj/held"*"locked"* ]] || false
  [ "$(git -C "$r/.claude/worktrees/held" rev-parse HEAD)" != "$(git -C "$o" rev-parse held)" ]
}

@test "sync --all: covers every repo under VIBE_ROOT" {
  local a b
  a="$(make_repo alpha)"
  b="$(make_repo beta)"
  "$VIBE" start -C "$a" one
  git -C "$a/.claude/worktrees/one" commit -q --allow-empty -m "work"
  "$VIBE" start -C "$b" two
  git -C "$b/.claude/worktrees/two" commit -q --allow-empty -m "work"
  cd "$BATS_TEST_TMPDIR"
  run "$VIBE" sync --all
  [ "$status" -eq 0 ]
  [[ "$output" == *"pushed"*"alpha/one"* ]] || false
  [[ "$output" == *"pushed"*"beta/two"* ]] || false
}

@test "toolkit check: warns when the toolkit is behind, silent when current" {
  local t o
  t="$(make_repo kit)"
  o="$(clone_repo kit kit-other)"
  export VIBE_TOOLKIT="$t" VIBE_FETCH_INTERVAL=0
  run "$VIBE" status --claude
  [[ "$output" != *"warning: toolkit"* ]] || false
  git -C "$o" commit -q --allow-empty -m "newer toolkit"
  git -C "$o" push -q origin main
  run "$VIBE" status --claude
  [[ "$output" == *"toolkit is 1 commits behind origin/main"* ]] || false
  git -C "$t" switch -q -c side
  run "$VIBE" status --claude
  [[ "$output" == *"is on 'side', not main"* ]] || false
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

@test "update-toolkit: a server with vibe-jobs.timer enabled gets vibe-triage.timer linked and enabled once, with or without a unit change; a disabled one stays off" {
  local t o ud="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  printf '#!/bin/sh\necho "$@" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  mkdir -p "$HOME/.config/vibe" "$ud/timers.target.wants" "$o/claude/systemd"
  echo server >"$HOME/.config/vibe/role"
  ln -s "$ud/vibe-jobs.timer" "$ud/timers.target.wants/vibe-jobs.timer"
  # No unit change: the update that shipped the timer ran the old bin/vibe, so the next one links it.
  echo two >"$o/README.md"
  git -C "$o" add README.md
  git -C "$o" commit -q -m "no unit change"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "$(printf -- '--user link %s/.claude/systemd/vibe-triage.service %s/.claude/systemd/vibe-triage.timer\n--user enable --now vibe-triage.timer' "$HOME" "$HOME")" ]
  [[ "$output" == *"triage timer enabled: vibe-triage.timer"* ]] || false
  # Linked once (the stub links nothing, so the test does): a later unit change leaves it, disabled or not.
  ln -s "$HOME/.claude/systemd/vibe-triage.timer" "$ud/vibe-triage.timer"
  rm "$STUBS/systemctl.log"
  echo "[Timer]" >"$o/claude/systemd/vibe-triage.timer"
  git -C "$o" add claude
  git -C "$o" commit -q -m "triage timer"
  git -C "$o" push -q origin main
  VIBE_TOOLKIT="$t" run "$VIBE" update-toolkit
  [ "$status" -eq 0 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user daemon-reload" ]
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

@test "sync: leaves a behind toolkit checkout to update-toolkit" {
  local t o
  t="$(make_kit)"
  o="$(clone_repo kit kit-other)"
  git -C "$o" commit -q --allow-empty -m "newer toolkit"
  git -C "$o" push -q origin main
  cd "$t"
  VIBE_TOOLKIT="$t" run "$VIBE" sync
  [ "$status" -eq 0 ]
  [[ "$output" == *"toolkit is 1 commits behind origin/main — run: vibe update-toolkit"* ]] || false
  [[ "$output" == *"behind"*"kit "*"run: vibe update-toolkit"* ]] || false
  [ "$(git -C "$t" rev-parse HEAD)" != "$(git -C "$o" rev-parse HEAD)" ]
}

@test "status: --claude lists claude-rc units and the role; other flags fail" {
  cat >"$STUBS/systemctl" <<'EOF'
#!/bin/sh
case "$2" in
  list-units) echo "claude-rc@proj.service loaded active running x" ;;
  show) printf 'ActiveState=active\nSubState=running\nNRestarts=2\nActiveEnterTimestamp=Sun\n' ;;
esac
EOF
  chmod +x "$STUBS/systemctl"
  run "$VIBE" status --claude
  [ "$status" -eq 0 ]
  [[ "$output" == *"role: client"* ]] || false
  [[ "$output" == *"proj"*"active/running"*"2"* ]] || false
  [[ "$output" == *"role is not 'server'"* ]] || false
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  run "$VIBE" status --claude
  [[ "$output" != *"role is not"* ]] || false
  run "$VIBE" status --nope
  [ "$status" -ne 0 ]
  run "$VIBE" status
  [ "$status" -ne 0 ]
}

@test "--help prints the whole header, through the last job line" {
  run "$VIBE" --help
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == *"vibe start "* ]] || false
  [[ "${lines[${#lines[@]} - 1]}" == *"vibe job triage "* ]] || false
}

@test "an unknown command names itself in one line, not the whole help" {
  run "$VIBE" jobs --all
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown command 'jobs'"* ]] || false
  [ "${#lines[@]}" -eq 1 ]
}

# complete WORD... — COMPREPLY of the bash completion for "vibe WORD...".
complete_vibe() {
  # shellcheck disable=SC1091
  . "$REPO_ROOT/completions/vibe.bash"
  COMP_WORDS=(vibe "$@")
  COMP_CWORD=$(($#))
  _vibe
  printf '%s\n' "${COMPREPLY[@]+"${COMPREPLY[@]}"}"
}

# demo_ext — a stub extension in the vibe config: its command and help lines feed the completion.
demo_ext() {
  local f="$BATS_TEST_TMPDIR/ext/demo/demo" c="${XDG_CONFIG_HOME:-$HOME/.config}/vibe"
  mkdir -p "${f%/*}" "$c"
  cat >"$f" <<'EOF'
#!/bin/sh
[ "$1" = describe ] || exit 0
cat <<'LINES'
command demo
command queue stop --topic
command queue worker
help   vibe demo list
help   vibe demo status [<i>]
help   vibe demo start <name>
help   vibe demo stop <i>      its stop script
LINES
EOF
  chmod +x "$f"
  echo "$f" >"$c/extensions"
}

@test "completion: verbs, sync flags, agents and task branches" {
  local r o
  [ "$(complete_vibe u)" = update-toolkit ]
  [ "$(complete_vibe sync --w)" = --wip ]
  ln -s "$REPO_ROOT/bin/vibe" "$STUBS/vibe"
  [ "$(complete_vibe status --)" = --claude ]
  [ "$(complete_vibe queue st | tr '\n' ' ')" = "status stop steer " ]
  [ "$(complete_vibe queue r | tr '\n' ' ')" = "roadmap report resume run retry ready " ]
  [ "$(complete_vibe queue m)" = merge-order ]
  [ "$(complete_vibe queue a | tr '\n' ' ')" = "add archive answer " ]
  [ "$(complete_vibe queue add --n)" = --now ]
  [ "$(complete_vibe queue add --a)" = --at ]
  [ "$(complete_vibe queue run --c)" = --claude ]
  [ "$(complete_vibe job l)" = list ]
  [ "$(complete_vibe f)" = feature ]
  [ "$(complete_vibe feature r)" = ready ]
  [ "$(complete_vibe e)" = ext ]
  [ "$(complete_vibe ext l | tr '\n' ' ')" = "list lines " ]
  # The extension words come from `vibe ext lines`: its command and help lines.
  demo_ext
  [ "$(complete_vibe d)" = demo ]
  [ "$(complete_vibe demo st | tr '\n' ' ')" = "status start stop " ]
  [ "$(complete_vibe queue stop --to)" = --topic ]
  [ "$(complete_vibe queue w)" = worker ]
  r="$(make_repo proj)"
  o="$(clone_repo proj other)"
  git -C "$o" push -q origin main:remote-task
  git -C "$r" branch local-task
  git -C "$r" branch worktree-snug
  git -C "$r" fetch -q origin
  cd "$r"
  [ "$(complete_vibe start '')" = "$(printf 'local-task\nremote-task')" ]
}

@test "unit: the server starts only with role 'server'" {
  local unit="$REPO_ROOT/claude/systemd/claude-rc@.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$unit"
}

# zcomplete WORD... — candidates the zsh completion offers for "vibe WORD...".
# compadd/_describe/_files are stubbed to print, so no compinit is needed.
zcomplete_vibe() {
  zsh -f -c '
    compadd() { [[ $1 == -a ]] && print -rl -- "${(@P)2}" || print -rl -- "${@:#--}"; }
    _describe() { print -rl -- "${(@)${(@P)4}%%:*}"; }
    _files() { print "files $*"; }
    source "$1"; shift
    words=(vibe "$@"); CURRENT=$#words; _vibe
  ' _ "$REPO_ROOT/completions/_vibe" "$@"
}

@test "completion: zsh verbs, flags, agents and task branches" {
  command -v zsh >/dev/null || skip "zsh not installed"
  zcomplete_vibe '' | grep -qx update-toolkit
  [ "$(zcomplete_vibe sync '' | sort | tr '\n' ' ')" = "--all --wip " ]
  [ "$(zcomplete_vibe start -C '')" = "files -/" ]
  ln -s "$REPO_ROOT/bin/vibe" "$STUBS/vibe"
  [ "$(zcomplete_vibe status '')" = --claude ]
  demo_ext
  [ "$(zcomplete_vibe demo '' | tr '\n' ' ')" = "list status start stop " ]
  zcomplete_vibe '' | grep -qx ext
  [ "$(zcomplete_vibe queue stop '')" = --topic ]
  local r
  r="$(make_repo zproj)"
  git -C "$r" branch zsh-task
  git -C "$r" branch worktree-snug
  cd "$r"
  [ "$(zcomplete_vibe start '')" = zsh-task ]
}

@test "client: queue status, report and job list run on the server over ssh" {
  printf '#!/bin/sh\necho "$@" >>"%s/ssh.log"\necho "from server"\n' "$STUBS" >"$STUBS/ssh"
  chmod +x "$STUBS/ssh"
  mkdir -p "$HOME/.config/vibe"
  echo "client turing" >"$HOME/.config/vibe/role"
  run "$VIBE" queue status
  [ "$status" -eq 0 ]
  [ "$output" = "from server" ]
  "$VIBE" queue report
  "$VIBE" job list --all proj
  [ "$(sed -n 1p "$STUBS/ssh.log")" = "turing \$HOME/bin/vibe queue status" ]
  [ "$(sed -n 3p "$STUBS/ssh.log")" = "turing \$HOME/bin/vibe job list --all proj" ]
}

@test "client: queue and job commands that change state stop, ssh not called" {
  printf '#!/bin/sh\necho "$@" >>"%s/ssh.log"\n' "$STUBS" >"$STUBS/ssh"
  chmod +x "$STUBS/ssh"
  mkdir -p "$HOME/.config/vibe"
  echo "client turing" >"$HOME/.config/vibe/role"
  for c in "queue add x" "queue pause" "queue run --claude" "job due" "job add proj health"; do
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
  run "$VIBE" job list
  [ "$status" -ne 0 ]
  [[ "$output" == *"no server configured"* ]] || false
}
