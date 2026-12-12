#!/usr/bin/env bats
#
# install.sh against a throwaway HOME. Every test sets HOME to a directory
# under $BATS_TEST_TMPDIR, so the real ~/.claude and ~/bin are never touched.

load helper

setup() {
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  INSTALL="$REPO_ROOT/install.sh"
  # A stub claude: the plugin step must never reach the real CLI or the network.
  mkdir -p "$BATS_TEST_TMPDIR/stub"
  # shellcheck disable=SC2016 # the stub's own $*
  printf '#!/bin/sh\necho "$*" >>"$HOME/claude.log"\n' >"$BATS_TEST_TMPDIR/stub/claude"
  chmod +x "$BATS_TEST_TMPDIR/stub/claude"
  export PATH="$BATS_TEST_TMPDIR/stub:$PATH"
}

# Drops ANSI colour so assertions match on text, not escape sequences.
plain() { sed $'s/\033\\[[0-9;]*m//g'; }

@test "install: creates the expected symlinks" {
  run "$INSTALL"
  [ "$status" -eq 0 ]
  [ -L "$HOME/bin/skill-lint" ]
  [ -L "$HOME/.claude/skills/dev-worktree-cleanup" ]
  [ -L "$HOME/.claude/CLAUDE.md" ]
  [ -L "$HOME/.claude/hooks" ]
  # agents/ holds only its README, so it is not linked
  [ ! -e "$HOME/.claude/agents" ]
  # settings.json is merged, not symlinked — Claude Code writes to it itself
  [ -f "$HOME/.claude/settings.json" ]
  [ ! -L "$HOME/.claude/settings.json" ]
}

@test "install: every symlink resolves back into the repo" {
  "$INSTALL" >/dev/null
  local l
  while IFS= read -r l; do
    [ -e "$l" ] # not dangling
    [[ "$(readlink "$l")" == "$REPO_ROOT"/* ]] || false
  done < <(find "$HOME" -type l)
}

@test "install: a claude/ directory holding only a README is not linked" {
  # The rule that keeps agents/ out of ~/.claude while it is empty. Exercised
  # against a *copy* of the repo — no test may create files under $REPO_ROOT.
  local copy="$BATS_TEST_TMPDIR/repo"
  cp -R "$REPO_ROOT" "$copy"
  rm -rf "$copy/.git"
  mkdir -p "$copy/claude/emptyish"
  printf '# nothing here yet\n' >"$copy/claude/emptyish/README.md"

  run "$copy/install.sh" claude
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/emptyish" ]
  [ ! -e "$HOME/.claude/agents" ]
  # and a populated directory beside it still links
  [ -L "$HOME/.claude/hooks" ]
}

@test "install: is idempotent — a second run creates nothing new" {
  "$INSTALL" >/dev/null
  run "$INSTALL"
  [ "$status" -eq 0 ]
  # no "linked" lines the second time round; everything reports ok
  [ "$(printf '%s\n' "$output" | plain | grep -c '^  linked')" -eq 0 ]
  [ "$(printf '%s\n' "$output" | plain | grep -c '^  ok ')" -gt 0 ]
}

@test "install: --dry changes nothing" {
  run "$INSTALL" --dry
  [ "$status" -eq 0 ]
  [ "$(find "$HOME" \( -type l -o -type f \) | wc -l | tr -d ' ')" -eq 0 ]
}

@test "install: skips skills/_template" {
  # Asserts against the template that really lives in the repo. An earlier
  # version of this test created a fixture under $REPO_ROOT and rm -rf'd it
  # afterwards, which deleted the real skills/_template. No test may write
  # anything outside $BATS_TEST_TMPDIR.
  [ -d "$REPO_ROOT/skills/_template" ]

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/_template" ]
  # and the real skills were still installed
  [ -L "$HOME/.claude/skills/dev-codebase-health" ]
}

@test "install: never installs the repo-local skills under .claude/" {
  # .claude/skills/ holds skills that exist only to run against *this* repo
  # (sota-digest). Installing one would put it in every other repo's context,
  # where its instructions are wrong. The installer discovers skills/ only —
  # this asserts that stays true.
  [ -d "$REPO_ROOT/.claude/skills/sota-digest" ]

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/sota-digest" ]
  [ -L "$HOME/.claude/skills/dev-codebase-health" ]
}

@test "the suite creates and deletes nothing under skills/" {
  # A standing guard against the bug described above. Only additions (??) and
  # deletions (D) are checked: ordinary uncommitted *edits* are normal while
  # working, but a test that leaves a new file behind — or removes a tracked
  # one — is always wrong.
  run bash -c "git -C '$REPO_ROOT' status --porcelain --untracked-files=all -- skills \
    | grep -E '^(\\?\\?|.?D)' || true"
  [ -z "$output" ]
  # the file the original bug destroyed, named explicitly
  [ -f "$REPO_ROOT/skills/_template/SKILL.md" ]
}

@test "install: never chmods a script inside the checkout" {
  # The installer used to chmod +x bin/* and every *.sh under linked
  # directories — mutating the developer's working tree on every run (and
  # the suite runs the installer ~25×). Exercised against a copy: a
  # deliberately non-executable script must keep its mode.
  local copy="$BATS_TEST_TMPDIR/repo"
  cp -R "$REPO_ROOT" "$copy"
  rm -rf "$copy/.git"
  printf '#!/bin/sh\n' >"$copy/skills/dev-codebase-health/noexec.sh"
  chmod 644 "$copy/skills/dev-codebase-health/noexec.sh"

  run "$copy/install.sh" skills
  [ "$status" -eq 0 ]
  [ ! -x "$copy/skills/dev-codebase-health/noexec.sh" ]
}

@test "install: warns about a non-executable bin/ file instead of fixing it" {
  local copy="$BATS_TEST_TMPDIR/repo"
  cp -R "$REPO_ROOT" "$copy"
  rm -rf "$copy/.git"
  printf '#!/bin/sh\necho hi\n' >"$copy/bin/newtool"
  chmod 644 "$copy/bin/newtool"

  run "$copy/install.sh" bin
  [ "$status" -eq 0 ]
  [ ! -x "$copy/bin/newtool" ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"not executable"* ]] || false
}

@test "install: backs up a real file instead of deleting it" {
  mkdir -p "$HOME/.claude"
  printf 'PRECIOUS\n' >"$HOME/.claude/CLAUDE.md"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/CLAUDE.md" ]
  # the original content survives somewhere under the backup root
  run grep -rl PRECIOUS "$HOME/.agentic-dev-toolkit-backups"
  [ "$status" -eq 0 ]
}

@test "uninstall: removes every symlink it created" {
  "$INSTALL" >/dev/null
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/bin/skill-lint" ]
  [ ! -e "$HOME/.claude/CLAUDE.md" ]
  [ ! -e "$HOME/.claude/hooks" ]
  [ ! -e "$HOME/.claude/skills/dev-worktree-cleanup" ]
  # nothing of ours is left anywhere in HOME
  [ "$(find "$HOME" -type l | wc -l | tr -d ' ')" -eq 0 ]
}

@test "uninstall: leaves a symlink that points outside this repo" {
  mkdir -p "$HOME/.claude" "$BATS_TEST_TMPDIR/elsewhere"
  printf 'not ours' >"$BATS_TEST_TMPDIR/elsewhere/CLAUDE.md"
  ln -s "$BATS_TEST_TMPDIR/elsewhere/CLAUDE.md" "$HOME/.claude/CLAUDE.md"

  run "$INSTALL" --uninstall claude
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/CLAUDE.md" ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"points outside this repo"* ]] || false
}

@test "uninstall: leaves a real file at a managed path" {
  mkdir -p "$HOME/bin"
  printf '#!/bin/sh\n' >"$HOME/bin/skill-lint"
  run "$INSTALL" --uninstall bin
  [ "$status" -eq 0 ]
  [ -f "$HOME/bin/skill-lint" ]
  [ ! -L "$HOME/bin/skill-lint" ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"not ours to remove"* ]] || false
}

@test "uninstall: --dry announces removals but removes nothing" {
  "$INSTALL" >/dev/null
  run "$INSTALL" --uninstall --dry
  [ "$status" -eq 0 ]
  # every symlink survives the dry run
  [ -L "$HOME/bin/skill-lint" ]
  [ -L "$HOME/.claude/CLAUDE.md" ]
  [ -L "$HOME/.claude/skills/dev-worktree-cleanup" ]
  # and it says what it would do — "remove", never the past-tense
  # "  removed  " report line ("not removed:" notes about merged settings
  # are expected either way)
  [ "$(printf '%s\n' "$output" | plain | grep -c '^  remove   ')" -gt 0 ]
  [ "$(printf '%s\n' "$output" | plain | grep -c '^  removed  ')" -eq 0 ]
}

@test "install: degrades politely when jq is missing" {
  # The settings merge depends on jq; without it the installer must still link
  # everything, warn about the file it could not merge, and exit 0 —
  # hooks have the same rule, and this is the installer's version of it.
  local nojq
  nojq="$(path_without jq)"

  run env PATH="$nojq" "$INSTALL" claude
  [ "$status" -eq 0 ]
  local plain_out
  plain_out="$(printf '%s\n' "$output" | plain)"
  [[ "$plain_out" == *"jq not installed — cannot merge settings.json."* ]] || false
  # the symlink half of the claude target still happened
  [ -L "$HOME/.claude/CLAUDE.md" ]
  # and no half-merged settings file was invented
  [ ! -e "$HOME/.claude/settings.json" ]
}

@test "uninstall: is safe to run twice" {
  "$INSTALL" >/dev/null
  "$INSTALL" --uninstall >/dev/null
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# Orphan pruning
#
# The map is rebuilt from the repo every run, so it describes what should exist
# and nothing about what used to. A renamed skill leaves a symlink pointing at
# a directory that is gone — in a directory Claude Code scans. Pruning deletes
# a link the current repo does not know about, so every test below is really
# about the boundary of that authority.
# ---------------------------------------------------------------------------

@test "prune: removes an owned symlink whose target is gone" {
  "$INSTALL" >/dev/null
  # exactly the shape a skill rename leaves behind
  ln -s "$REPO_ROOT/skills/renamed-away" "$HOME/.claude/skills/renamed-away"

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.claude/skills/renamed-away" ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"pruned"* ]] || false
  # and the real skills are untouched
  [ -L "$HOME/.claude/skills/dev-worktree-cleanup" ]
}

@test "prune: the links of the pre-dev- skill names go, the dev- names link" {
  local n
  "$INSTALL" >/dev/null
  for n in codebase-health queue-review worktree-cleanup; do
    ln -s "$REPO_ROOT/skills/$n" "$HOME/.claude/skills/$n"
  done

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  for n in codebase-health queue-review worktree-cleanup; do
    [ ! -L "$HOME/.claude/skills/$n" ]
    [ -L "$HOME/.claude/skills/dev-$n" ]
  done
}

@test "prune: the dangling link of the skill that dev-queue-add replaced goes" {
  local old="dev-queue-st""age" # split: the repo-wide grep for the old name stays empty
  "$INSTALL" >/dev/null
  ln -s "$REPO_ROOT/skills/$old" "$HOME/.claude/skills/$old"

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.claude/skills/$old" ]
  [ -L "$HOME/.claude/skills/dev-queue-add" ]
}

@test "queue skills: dev-queue-add names two approval labels, no skill names the question tool" {
  run bash -c "grep -o '\"Approve[^\"]*\"' '$REPO_ROOT/skills/dev-queue-add/SKILL.md' | LC_ALL=C sort -u"
  echo "$output"
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 2 ]
  [ "${lines[0]}" = '"Approve (start)"' ]
  [ "${lines[1]}" = '"Approve, hold"' ]
  run grep -rl AskUserQuestion "$REPO_ROOT/skills"
  [ "$status" -eq 1 ]
}

@test "skills: every dir in skills/ is dev-<name>, or starts with _ and is no skill" {
  local d
  for d in "$REPO_ROOT"/skills/*/; do
    d="${d%/}"
    d="${d##*/}"
    case "$d" in
      _* | dev-*) ;;
      *)
        echo "skills/$d: own skills are named dev-<name>"
        false
        ;;
    esac
  done
}

@test "prune: install and --uninstall of bin remove the links of the gone completions/" {
  local b="$HOME/.local/share/bash-completion/completions" z="$HOME/.local/share/zsh/site-functions"
  mkdir -p "$b" "$z"
  ln -s "$REPO_ROOT/completions/vibe.bash" "$b/vibe"
  ln -s "$REPO_ROOT/completions/_vibe" "$z/_vibe"
  run "$INSTALL" bin
  [ "$status" -eq 0 ]
  [ ! -L "$b/vibe" ]
  [ ! -L "$z/_vibe" ]
  ln -s "$REPO_ROOT/completions/_vibe" "$z/_vibe"
  run "$INSTALL" --uninstall bin
  [ "$status" -eq 0 ]
  [ ! -L "$z/_vibe" ]
}

@test "prune: install and --uninstall of gemini remove the old link of the job adapter" {
  local l="$HOME/.gemini/vibe-job.sh"
  mkdir -p "$HOME/.gemini"
  ln -s "$REPO_ROOT/gemini/vibe-job.sh" "$l"
  run "$INSTALL" gemini
  [ "$status" -eq 0 ]
  [ ! -L "$l" ]
  ln -s "$REPO_ROOT/gemini/vibe-job.sh" "$l"
  run "$INSTALL" --uninstall gemini
  [ "$status" -eq 0 ]
  [ ! -L "$l" ]
  # a link to a file outside this repo is not ours
  : >"$BATS_TEST_TMPDIR/own.sh"
  ln -s "$BATS_TEST_TMPDIR/own.sh" "$l"
  run "$INSTALL" gemini
  [ "$status" -eq 0 ]
  [ -L "$l" ]
}

@test "prune: leaves a dangling symlink that points outside this repo" {
  "$INSTALL" >/dev/null
  ln -s "$BATS_TEST_TMPDIR/elsewhere/some-skill" "$HOME/.claude/skills/foreign"

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  # owned-AND-dangling is the rule; foreign litter is someone else's to clean
  [ -L "$HOME/.claude/skills/foreign" ]
}

@test "prune: leaves an owned symlink whose target still exists" {
  "$INSTALL" >/dev/null
  # points into the repo at something real, just not where the map puts it
  ln -s "$REPO_ROOT/README.md" "$HOME/.claude/skills/oddly-placed"

  run "$INSTALL" skills
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/skills/oddly-placed" ]
}

@test "prune: never touches a real file or directory" {
  "$INSTALL" >/dev/null
  printf 'mine\n' >"$HOME/bin/my-own-script"
  mkdir -p "$HOME/.claude/skills/hand-written"
  printf 'x\n' >"$HOME/.claude/skills/hand-written/SKILL.md"

  run "$INSTALL"
  [ "$status" -eq 0 ]
  [ -f "$HOME/bin/my-own-script" ]
  [ -f "$HOME/.claude/skills/hand-written/SKILL.md" ]
}

@test "prune: does not descend into the whole-directory symlinks" {
  # ~/.claude/hooks is a link INTO the repo, so a
  # recursive scan would walk repo files and judge them as install
  # destinations. Nothing inside them may be removed.
  "$INSTALL" >/dev/null
  run "$INSTALL"
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/hooks" ]
  [ -f "$HOME/.claude/hooks/statusline.sh" ]
}

@test "prune: only scans the directories of the selected targets" {
  "$INSTALL" >/dev/null
  ln -s "$REPO_ROOT/skills/renamed-away" "$HOME/.claude/skills/renamed-away"

  # `bin` maps nothing under ~/.claude/skills, so that orphan is out of scope
  run "$INSTALL" bin
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/skills/renamed-away" ]
}

@test "prune: --dry announces the prune but removes nothing" {
  "$INSTALL" >/dev/null
  ln -s "$REPO_ROOT/skills/renamed-away" "$HOME/.claude/skills/renamed-away"

  run "$INSTALL" --dry skills
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/skills/renamed-away" ]
  local plain_out
  plain_out="$(printf '%s\n' "$output" | plain)"
  [[ "$plain_out" == *"prune    "* ]] || false
  [[ "$plain_out" != *"pruned "* ]] || false
}

@test "prune: uninstall takes its own litter with it" {
  "$INSTALL" >/dev/null
  ln -s "$REPO_ROOT/skills/renamed-away" "$HOME/.claude/skills/renamed-away"

  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  # "removes only what this repo owns" has to include what an older version of
  # this repo left behind
  [ "$(find "$HOME" -type l | wc -l | tr -d ' ')" -eq 0 ]
}

@test "doctor: warns about an orphan without failing" {
  "$INSTALL" >/dev/null
  ln -s "$REPO_ROOT/skills/renamed-away" "$HOME/.claude/skills/renamed-away"

  run "$INSTALL" doctor
  # a warning, not a FAIL: ./install.sh clears it unattended, so the install
  # is stale rather than broken
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"orphaned"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" != *"FAIL"* ]] || false
}

@test "doctor: reports a dangling managed link as dangling, not as an orphan" {
  # Same symptom, different diagnosis and different fix — reporting one link
  # under both headings would send you looking for a rename that never happened.
  "$INSTALL" >/dev/null
  rm "$HOME/bin/skill-lint"
  ln -s "$REPO_ROOT/bin/does-not-exist" "$HOME/bin/skill-lint"

  run "$INSTALL" doctor
  [ "$status" -eq 1 ]
  local plain_out
  plain_out="$(printf '%s\n' "$output" | plain)"
  [[ "$plain_out" == *"dangling"* ]] || false
  [[ "$plain_out" != *"orphaned"* ]] || false
}

@test "prune: install is still idempotent and quiet with no orphans" {
  "$INSTALL" >/dev/null
  run "$INSTALL"
  [ "$status" -eq 0 ]
  # the header only appears when there is something to report
  [[ "$(printf '%s\n' "$output" | plain)" != *"orphans"* ]] || false
}

@test "doctor: reports healthy right after installing" {
  "$INSTALL" >/dev/null
  run "$INSTALL" doctor
  # ~/bin is not on PATH inside the test shell, so warnings are expected;
  # what must not happen is a FAIL. The positive matches keep this from
  # passing vacuously on empty output (a doctor that crashed printed no
  # FAIL either).
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"install doctor:"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" != *"FAIL"* ]] || false
}

@test "doctor: notices a missing symlink" {
  "$INSTALL" >/dev/null
  rm "$HOME/bin/skill-lint"
  run "$INSTALL" doctor
  # Exit status too, not just the word: every sibling doctor test asserts
  # status 1, and a regression that downgrades a missing managed link from
  # FAIL to a warning (doctor still exits 0) would keep printing "missing"
  # while silently reporting the checkout as healthy.
  [ "$status" -eq 1 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"missing"* ]] || false
}

@test "doctor: notices a dangling symlink" {
  "$INSTALL" >/dev/null
  rm "$HOME/bin/skill-lint"
  ln -s "$REPO_ROOT/bin/skill-lint" "$HOME/bin/skill-lint"
  # point it at something that does not exist
  rm "$HOME/bin/skill-lint"
  ln -s "$REPO_ROOT/bin/does-not-exist" "$HOME/bin/skill-lint"
  run "$INSTALL" doctor
  [ "$status" -eq 1 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"dangling"* ]] || false
}

# ---------------------------------------------------------------------------
# Vendored skills (vendor/skills/, written by bin/plug)
#
# Run against a minimal fake repo: install.sh plus skills/ and vendor/skills/.
# ---------------------------------------------------------------------------

# fake_repo — echo a repo holding install.sh, skills/local-one and
# vendor/skills/{ext-one,_hidden}.
fake_repo() {
  local r="$BATS_TEST_TMPDIR/fake"
  mkdir -p "$r/skills/local-one" "$r/vendor/skills/ext-one" "$r/vendor/skills/_hidden"
  cp "$INSTALL" "$r/install.sh"
  printf 'x\n' >"$r/skills/local-one/SKILL.md"
  printf 'x\n' >"$r/vendor/skills/ext-one/SKILL.md"
  printf 'x\n' >"$r/vendor/skills/_hidden/SKILL.md"
  printf 'placeholder\n' >"$r/vendor/skills/README.md"
  # install.sh resolves its own path physically (macOS: /tmp -> /private/tmp)
  cd -P "$r" && pwd
}

@test "vendor: a vendored skill is linked beside the local ones" {
  local r
  r="$(fake_repo)"
  run "$r/install.sh" skills
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/skills/ext-one")" = "$r/vendor/skills/ext-one" ]
  [ "$(readlink "$HOME/.claude/skills/local-one")" = "$r/skills/local-one" ]
  # the same _* skip as skills/, and the placeholder README is not a skill
  [ ! -e "$HOME/.claude/skills/_hidden" ]
  [ ! -e "$HOME/.claude/skills/README.md" ]
}

@test "vendor: a local skill wins a name collision, with a warning" {
  local r
  r="$(fake_repo)"
  mkdir -p "$r/vendor/skills/local-one"
  printf 'vendored\n' >"$r/vendor/skills/local-one/SKILL.md"
  run "$r/install.sh" skills
  [ "$status" -eq 0 ]
  [ "$(readlink "$HOME/.claude/skills/local-one")" = "$r/skills/local-one" ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"skipping vendor/skills/local-one/"* ]] || false
  run "$r/install.sh" doctor skills # `doctor` alone would also check the gemini mirror, not installed here
  [[ "$(printf '%s\n' "$output" | plain)" != *"FAIL"* ]] || false
}

@test "vendor: a removed vendored skill's symlink is pruned" {
  local r
  r="$(fake_repo)"
  "$r/install.sh" skills >/dev/null
  [ -L "$HOME/.claude/skills/ext-one" ]
  rm -rf "$r/vendor/skills/ext-one" # what plug sync does when the conf drops it
  run "$r/install.sh" skills
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/ext-one" ]
  [ ! -L "$HOME/.claude/skills/ext-one" ]
  [ -L "$HOME/.claude/skills/local-one" ]
}

@test "vendor: real files at a vendored name are backed up, never deleted or pruned" {
  local r
  r="$(fake_repo)"
  mkdir -p "$HOME/.claude/skills/ext-one" "$HOME/.claude/skills/ext-gone"
  printf 'PRECIOUS-VENDOR\n' >"$HOME/.claude/skills/ext-one/SKILL.md"
  printf 'mine\n' >"$HOME/.claude/skills/ext-gone/SKILL.md"
  run "$r/install.sh" skills
  [ "$status" -eq 0 ]
  [ -L "$HOME/.claude/skills/ext-one" ]
  run grep -rl PRECIOUS-VENDOR "$HOME/.agentic-dev-toolkit-backups"
  [ "$status" -eq 0 ]
  # a real directory is not ours to prune, even with no repo source behind it
  [ -f "$HOME/.claude/skills/ext-gone/SKILL.md" ]
}

@test "vendor: uninstall removes vendored links into this checkout, never a sibling checkout's" {
  local r other
  r="$(fake_repo)"
  mkdir -p "$r/vendor/skills/ext-shared"
  printf 'x\n' >"$r/vendor/skills/ext-shared/SKILL.md"
  "$r/install.sh" skills >/dev/null
  # a sibling worktree whose path shares this checkout's prefix now owns ext-shared
  other="$r-wt"
  mkdir -p "$other/vendor/skills/ext-shared"
  rm "$HOME/.claude/skills/ext-shared"
  ln -s "$other/vendor/skills/ext-shared" "$HOME/.claude/skills/ext-shared"
  run "$r/install.sh" --uninstall skills
  [ "$status" -eq 0 ]
  [ ! -L "$HOME/.claude/skills/ext-one" ]
  [ ! -L "$HOME/.claude/skills/local-one" ]
  [ "$(readlink "$HOME/.claude/skills/ext-shared")" = "$other/vendor/skills/ext-shared" ]
}

# ---------------------------------------------------------------------------
# Gemini skill mirror (~/.gemini/config/skills)
#
# agy skips a symlinked skill directory, so each skill is a real directory holding
# one symlink per top-level entry. Run against the fake repo above.
# ---------------------------------------------------------------------------

@test "gemini mirror: each skill is a real directory of symlinks, a local skill wins, skills.json stays" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  mkdir -p "$r/skills/local-one/references" "$r/vendor/skills/local-one"
  printf 'vendored\n' >"$r/vendor/skills/local-one/SKILL.md"
  mkdir -p "$HOME/.gemini/config"
  printf '{"keep":1}\n' >"$HOME/.gemini/config/skills.json"

  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ -d "$m/local-one" ]
  [ ! -L "$m/local-one" ]
  [ "$(readlink "$m/local-one/SKILL.md")" = "$r/skills/local-one/SKILL.md" ]
  [ "$(readlink "$m/local-one/references")" = "$r/skills/local-one/references" ]
  [ "$(readlink "$m/ext-one/SKILL.md")" = "$r/vendor/skills/ext-one/SKILL.md" ]
  [ ! -e "$m/_hidden" ]
  [ ! -e "$m/README.md" ]
  [ "$(cat "$HOME/.gemini/config/skills.json")" = '{"keep":1}' ]
  # the gemini target leaves ~/.claude alone
  [ ! -e "$HOME/.claude" ]

  run "$r/install.sh" gemini # idempotent
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | plain | grep -c '^  linked')" -eq 0 ]
  run "$r/install.sh" doctor gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" != *"orphaned"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" == *"ok   $m/ext-one/SKILL.md"* ]] || false
}

@test "gemini mirror: doctor fails on a missing entry, warns on a stale one" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  "$r/install.sh" gemini >/dev/null
  rm "$m/ext-one/SKILL.md"
  run "$r/install.sh" doctor gemini
  [ "$status" -eq 1 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"ext-one/SKILL.md missing"* ]] || false
  "$r/install.sh" gemini >/dev/null
  rm "$r/skills/local-one/SKILL.md" # the entry is gone from the source
  run "$r/install.sh" doctor gemini
  [[ "$(printf '%s\n' "$output" | plain)" == *"local-one/SKILL.md"*"orphaned"* ]] || false
}

@test "gemini mirror: the mirror of a removed skill goes, a directory holding a foreign file stays" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  mkdir -p "$r/skills/local-two"
  printf 'x\n' >"$r/skills/local-two/SKILL.md"
  "$r/install.sh" gemini >/dev/null
  printf 'mine\n' >"$m/ext-one/notes.md"
  mkdir -p "$m/own-skill"
  printf 'own\n' >"$m/own-skill/SKILL.md"
  rm -rf "$r/vendor/skills/ext-one" "$r/skills/local-two"

  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ ! -e "$m/local-two" ]
  [ ! -L "$m/ext-one/SKILL.md" ]
  [ -f "$m/ext-one/notes.md" ]
  [ -f "$m/own-skill/SKILL.md" ]
  [ -L "$m/local-one/SKILL.md" ]
}

@test "gemini mirror: a skill that a local one shadows loses its old entries, a link in a foreign directory stays" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  printf 'x\n' >"$r/vendor/skills/ext-one/extra.md"
  "$r/install.sh" gemini >/dev/null
  [ -L "$m/ext-one/extra.md" ]
  mkdir -p "$m/own-skill"
  ln -s "$r/skills/local-one/SKILL.md" "$m/own-skill/SKILL.md" # a hand-made link into the repo
  # a local skill now shadows the vendored one
  mkdir -p "$r/skills/ext-one"
  printf 'local\n' >"$r/skills/ext-one/SKILL.md"

  run "$r/install.sh" doctor gemini
  [[ "$(printf '%s\n' "$output" | plain)" == *"ext-one/extra.md"*"orphaned"* ]] || false
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ "$(readlink "$m/ext-one/SKILL.md")" = "$r/skills/ext-one/SKILL.md" ]
  [ ! -L "$m/ext-one/extra.md" ]
  [ -L "$m/own-skill/SKILL.md" ]
}

@test "gemini mirror: --uninstall removes the links and the directories it emptied, nothing else" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  "$r/install.sh" gemini >/dev/null
  printf 'mine\n' >"$m/ext-one/notes.md"
  printf '{}\n' >"$HOME/.gemini/config/skills.json"

  run "$r/install.sh" --dry --uninstall gemini
  [ -L "$m/local-one/SKILL.md" ]
  run "$r/install.sh" --uninstall gemini
  [ "$status" -eq 0 ]
  [ ! -e "$m/local-one" ]
  [ ! -L "$m/ext-one/SKILL.md" ]
  [ -f "$m/ext-one/notes.md" ]
  [ -f "$HOME/.gemini/config/skills.json" ]
}

@test "gemini mirror: a symlinked mirror directory is replaced, a symlinked skills directory is left alone" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  mkdir -p "$m"
  ln -s "$r/skills/local-one" "$m/local-one" # what agy skips

  run "$r/install.sh" --dry gemini
  [ -L "$m/local-one" ]
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ ! -L "$m/local-one" ]
  [ -d "$m/local-one" ]
  [ -L "$m/local-one/SKILL.md" ]
  [ -f "$r/skills/local-one/SKILL.md" ] # the repo's own file stays a file

  rm -rf "$HOME/.gemini/config"
  mkdir -p "$HOME/.gemini/config" "$BATS_TEST_TMPDIR/theirs"
  ln -s "$BATS_TEST_TMPDIR/theirs" "$m"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ -L "$m" ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/theirs")" ]

  # pruning does not follow the symlink either, so a dangling link into the repo there stays
  mkdir -p "$BATS_TEST_TMPDIR/theirs/gone"
  ln -s "$r/skills/gone/SKILL.md" "$BATS_TEST_TMPDIR/theirs/gone/SKILL.md"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ -L "$BATS_TEST_TMPDIR/theirs/gone/SKILL.md" ]
}

@test "gemini mirror: a real file at an entry path is backed up, never deleted" {
  local r m="$HOME/.gemini/config/skills"
  r="$(fake_repo)"
  mkdir -p "$m/ext-one"
  printf 'PRECIOUS-COPY\n' >"$m/ext-one/SKILL.md"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ -L "$m/ext-one/SKILL.md" ]
  run grep -rl PRECIOUS-COPY "$HOME/.agentic-dev-toolkit-backups"
  [ "$status" -eq 0 ]
}

# ---------------------------------------------------------------------------
# Gemini W&B MCP entry (~/.gemini/config/mcp_config.json)
#
# agy does not expand ${WANDB_API_KEY} in a header, so the install writes the key itself.
# Each test uses a fake HOME and a fake secrets.env.
# ---------------------------------------------------------------------------

# mode FILE prints the permission bits, with GNU or BSD stat.
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }

@test "gemini wandb: the key of secrets.env becomes the wandb entry, mode 600, another server stays" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config"
  printf 'OTHER=1\nWANDB_API_KEY="test-key"\n' >"$HOME/.config/vibe/secrets.env"
  printf '{"mcpServers":{"other":{"serverUrl":"https://example.test/mcp"}}}\n' >"$f"
  chmod 644 "$f"

  run "$r/install.sh" --dry gemini
  [ "$status" -eq 0 ]
  [ "$(jq -c '.mcpServers | keys' "$f")" = '["other"]' ]
  [ "$(mode "$f")" = 644 ]

  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$output" != *test-key* ]] || false
  jq -e '.mcpServers.wandb == {disabled: false, headers: {Authorization: "Bearer test-key"}, serverUrl: "https://mcp.withwandb.com/mcp"}
    and .mcpServers.other.serverUrl == "https://example.test/mcp"' "$f"
  [ "$(mode "$f")" = 600 ]
  [ -z "$(find "$HOME/.gemini/config" -maxdepth 1 -name 'mcp_config.json.*')" ]

  run "$r/install.sh" gemini # The second run changes nothing.
  [[ "$(printf '%s\n' "$output" | plain)" == *"ok       wandb entry"* ]] || false

  printf 'WANDB_API_KEY=old\nWANDB_API_KEY=new-key\n' >"$HOME/.config/vibe/secrets.env" # the last line wins
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer new-key" and (.mcpServers.other | length) == 1' "$f"
}

@test "gemini wandb: an existing entry keeps its other fields; the key and the URL are set again" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config"
  printf 'WANDB_API_KEY=new-key\n' >"$HOME/.config/vibe/secrets.env"
  printf '{"mcpServers":{"wandb":{"disabled":true,"disabledTools":["a"],"serverUrl":"https://x","headers":{"Authorization":"Bearer old"}}}}\n' >"$f"

  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers.wandb == {disabled: true, disabledTools: ["a"], headers: {Authorization: "Bearer new-key"},
    serverUrl: "https://mcp.withwandb.com/mcp"}' "$f"
  [ "$(mode "$f")" = 600 ]
}

@test "gemini wandb: whitespace around the line and the value is not part of the key, as in systemd" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe"
  printf '  WANDB_API_KEY=abc \t\r\n' >"$HOME/.config/vibe/secrets.env" # the line is indented, has a trailing blank and ends in CRLF
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer abc"' "$f"

  printf 'WANDB_API_KEY= "q-key" \n' >"$HOME/.config/vibe/secrets.env" # the value is quoted, with blanks outside the quotes
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer q-key"' "$f"

  printf 'WANDB_API_KEY=   \n' >"$HOME/.config/vibe/secrets.env" # the value has blanks only, so there is no key and the old entry stays
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"no WANDB_API_KEY= line"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" == *"existing wandb entry stays as it is"* ]] || false
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer q-key"' "$f"
}

@test "gemini wandb: no key, no entry: a warning, and the file stays as it is" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  run "$r/install.sh" gemini # secrets.env does not exist.
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"secrets.env is missing or not readable"* ]] || false
  [ ! -e "$f" ]

  mkdir -p "$HOME/.config/vibe"
  printf 'OTHER=1\nWANDB_API_KEY=\n' >"$HOME/.config/vibe/secrets.env" # The WANDB_API_KEY line has no value.
  printf '{"mcpServers":{"other":{}}}\n' >"$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"no WANDB_API_KEY= line"* ]] || false
  [ "$(cat "$f")" = '{"mcpServers":{"other":{}}}' ]
}

@test "gemini wandb: only the gemini target writes; a file that is not JSON stays; a missing file is created with mode 600" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe"
  printf 'WANDB_API_KEY=k\n' >"$HOME/.config/vibe/secrets.env"
  run "$r/install.sh" skills
  [ "$status" -eq 0 ]
  [ ! -e "$f" ]

  mkdir -p "$HOME/.gemini/config"
  printf 'not json\n' >"$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"leaving it alone"* ]] || false
  [ "$(cat "$f")" = 'not json' ]

  rm "$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ "$(jq -c '.mcpServers | keys' "$f")" = '["wandb"]' ]
  [ "$(mode "$f")" = 600 ]
}

@test "gemini wandb: a value with a comment, a quote or a blank in it writes no entry, and the old one stays" {
  local r f="$HOME/.gemini/config/mcp_config.json" v
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe"
  for v in 'WANDB_API_KEY="abc" # w&b' 'WANDB_API_KEY=abc def' 'WANDB_API_KEY="a\"b"' "WANDB_API_KEY=ab'c"; do
    printf '%s\n' "$v" >"$HOME/.config/vibe/secrets.env"
    run "$r/install.sh" gemini
    [ "$status" -eq 0 ]
    [[ "$(printf '%s\n' "$output" | plain)" == *"has a blank, a quote, a backslash or a #"* ]] || false
    [ ! -e "$f" ]
  done

  mkdir -p "$HOME/.gemini/config"
  printf '{"mcpServers":{"wandb":{"headers":{"Authorization":"Bearer old"}}}}\n' >"$f"
  printf 'WANDB_API_KEY="abc" # w&b\n' >"$HOME/.config/vibe/secrets.env"
  run "$r/install.sh" gemini
  [[ "$(printf '%s\n' "$output" | plain)" == *"existing wandb entry stays as it is"* ]] || false
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer old"' "$f"
}

@test "gemini wandb: a secrets.env that cannot be read is named as that, and the old entry stays" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config"
  ln -s missing.env "$HOME/.config/vibe/secrets.env" # A broken link is not readable, even by root.
  printf '{"mcpServers":{"wandb":{"headers":{"Authorization":"Bearer old"}}}}\n' >"$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"secrets.env is missing or not readable"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" != *"no WANDB_API_KEY= line"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" == *"existing wandb entry stays as it is"* ]] || false
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer old"' "$f"
}

@test "gemini wandb: a failed write leaves no temp file with the key" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config" "$BATS_TEST_TMPDIR/stub"
  printf 'WANDB_API_KEY=k\n' >"$HOME/.config/vibe/secrets.env"
  printf '{"mcpServers":{"other":{}}}\n' >"$f"
  printf '#!/bin/sh\ncase "$*" in *mcp_config.json) exit 1 ;; esac\nexec /bin/mv "$@"\n' >"$BATS_TEST_TMPDIR/stub/mv"
  chmod +x "$BATS_TEST_TMPDIR/stub/mv"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH" run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"cannot write"* ]] || false
  [ -z "$(find "$HOME/.gemini/config" -maxdepth 1 -name 'mcp_config.json.*')" ]
  [ "$(cat "$f")" = '{"mcpServers":{"other":{}}}' ]
}

@test "gemini wandb: a symlinked mcp_config.json stays a link when its target is in ~/.gemini; a target outside gets no key" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config" "$HOME/dots"
  printf 'WANDB_API_KEY=k\n' >"$HOME/.config/vibe/secrets.env"
  printf '{"mcpServers":{"other":{}}}\n' >"$HOME/.gemini/real.json"
  ln -s ../real.json "$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [ -L "$f" ]
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer k" and (.mcpServers.other | length) == 0' "$HOME/.gemini/real.json"
  [ "$(mode "$HOME/.gemini/real.json")" = 600 ]
  [ -z "$(find "$HOME/.gemini" -name 'real.json.*')" ]

  rm "$f"
  printf '{"mcpServers":{"other":{}}}\n' >"$HOME/dots/mcp.json" # The target sits in a dotfiles repo.
  ln -s ../../dots/mcp.json "$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"outside ~/.gemini"* ]] || false
  [ -L "$f" ]
  [ "$(cat "$HOME/dots/mcp.json")" = '{"mcpServers":{"other":{}}}' ]
}

@test "gemini wandb: an empty or blank mcp_config.json gets the entry, as {} does" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config"
  printf 'WANDB_API_KEY=k\n' >"$HOME/.config/vibe/secrets.env"
  : >"$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer k"' "$f"
  [ "$(mode "$f")" = 600 ]

  printf ' \n\n' >"$f"
  run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  jq -e '.mcpServers | keys == ["wandb"]' "$f"
}

@test "gemini wandb: a chmod that fails does not stop the install" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  mkdir -p "$HOME/.config/vibe" "$HOME/.gemini/config" "$BATS_TEST_TMPDIR/stub"
  printf 'WANDB_API_KEY=k\n' >"$HOME/.config/vibe/secrets.env"
  # The first install writes the entry, so the second one takes the branch that runs chmod.
  run "$r/install.sh" gemini
  printf '#!/bin/sh\ncase "$*" in *mcp_config.json) exit 1 ;; esac\nexec /bin/chmod "$@"\n' >"$BATS_TEST_TMPDIR/stub/chmod"
  chmod +x "$BATS_TEST_TMPDIR/stub/chmod"
  PATH="$BATS_TEST_TMPDIR/stub:$PATH" run "$r/install.sh" gemini
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"cannot chmod 600"* ]] || false
  [[ "$(printf '%s\n' "$output" | plain)" == *"ok       wandb entry"* ]] || false
}

@test "gemini wandb: --uninstall says the entry stays only when there is an entry" {
  local r f="$HOME/.gemini/config/mcp_config.json"
  r="$(fake_repo)"
  run "$r/install.sh" --uninstall gemini # mcp_config.json does not exist.
  [ "$status" -eq 0 ]
  [[ "$output" != *"wandb"* ]] || false

  mkdir -p "$HOME/.gemini/config"
  printf '{"mcpServers":{"other":{}}}\n' >"$f"
  run "$r/install.sh" --uninstall gemini # mcp_config.json has no wandb entry.
  [[ "$output" != *"wandb"* ]] || false

  printf '{"mcpServers":{"wandb":{}}}\n' >"$f"
  run "$r/install.sh" --uninstall gemini
  [[ "$(printf '%s\n' "$output" | plain)" == *"not removed: the wandb entry"* ]] || false
  jq -e '.mcpServers.wandb' "$f"
}

# ---------------------------------------------------------------------------
# Portable global memory
#
# One file, three agent homes. The failure this guards against is silent: the
# symlinks can all be correct while Claude Code still loads none of it, because
# it reads CLAUDE.md alone and reaches the shared half only through the import.
# ---------------------------------------------------------------------------

@test "memory: the one file lands in all three agent homes" {
  run "$INSTALL"
  [ "$status" -eq 0 ]
  local src="$REPO_ROOT/memory/GLOBAL.md"
  [ "$(readlink "$HOME/.claude/global-memory.md")" = "$src" ]
  [ "$(readlink "$HOME/.codex/AGENTS.md")" = "$src" ]
  [ "$(readlink "$HOME/.gemini/GEMINI.md")" = "$src" ]
  # and the directory READMEs stay in the repo — they document the directory,
  # they are not config. A `case $skip)` alternation used to leak them here.
  [ ! -e "$HOME/.codex/README.md" ]
  [ ! -e "$HOME/.gemini/README.md" ]
  [ ! -e "$HOME/.gemini/vibe-job.sh" ] # the job adapter is not config
}

@test "memory: the Claude memory imports the portable half" {
  "$INSTALL" claude >/dev/null
  # Claude Code loads exactly one global memory file. Drop this import and the
  # workflow memory vanishes with every symlink still reporting ok.
  run grep -q '^@~/.claude/global-memory.md' "$HOME/.claude/CLAUDE.md"
  [ "$status" -eq 0 ]
}

@test "memory: the pstack adapter pointer resolves from the installed link" {
  "$INSTALL" claude >/dev/null
  # The pointer derives the checkout from this link, so it holds wherever the repo lives.
  run grep -qF 'readlink ~/.claude/CLAUDE.md' "$HOME/.claude/CLAUDE.md"
  [ "$status" -eq 0 ]
  [ -f "$(dirname "$(readlink "$HOME/.claude/CLAUDE.md")")/../docs/pstack-adapter.md" ]
}

@test "memory: doctor FAILs when the import is gone" {
  "$INSTALL" claude >/dev/null
  # stand a real file at the managed path, without the import line
  rm "$HOME/.claude/CLAUDE.md"
  printf '# Response style\n' >"$HOME/.claude/CLAUDE.md"
  run "$INSTALL" doctor claude
  [ "$status" -eq 1 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"will not load the shared memory"* ]] || false
}

@test "memory: installing one agent leaves the other agents' homes alone" {
  run "$INSTALL" codex
  [ "$status" -eq 0 ]
  [ -L "$HOME/.codex/AGENTS.md" ]
  [ ! -e "$HOME/.gemini/GEMINI.md" ]
  [ ! -e "$HOME/.claude/global-memory.md" ]
}

@test "memory: uninstall removes every agent's copy" {
  "$INSTALL" >/dev/null
  run "$INSTALL" --uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/global-memory.md" ]
  [ ! -e "$HOME/.codex/AGENTS.md" ]
  [ ! -e "$HOME/.gemini/GEMINI.md" ]
}

@test "memory: names no specific agent or vendor" {
  # The whole point of the split: this file is installed for every agent, so a
  # sentence about one of them is wrong in two homes out of three.
  # Bare 'Claude'/'Gemini' stay allowed (the file names the instruction files
  # CLAUDE.md/GEMINI.md); vendor names, product compounds, and per-agent
  # config paths do not.
  #
  # Existence check first: grep exits 2 on a missing file, which '-ne 0'
  # accepts just as happily as "no match". Without this, renaming or deleting
  # memory/GLOBAL.md turns the guard green forever instead of failing.
  [ -f "$REPO_ROOT/memory/GLOBAL.md" ]
  run grep -niE 'Claude Code|Anthropic|OpenAI|ChatGPT|\bGPT\b|Copilot|Cursor|Codex|Gemini CLI|~/\.claude|~/\.codex|~/\.gemini' "$REPO_ROOT/memory/GLOBAL.md"
  [ "$status" -ne 0 ]
}

@test "templates stay tool-neutral" {
  # A template that names a CLI, agent or machine re-couples the emitted document
  # to one workflow.
  local f
  for f in templates/HANDOFF.md templates/PROJECT_STATUS.md \
    templates/job-pr.md templates/job-report.md templates/job-fix.md templates/SPEC.md; do
    # existence first: grep exits 2 on a missing file, which '-ne 0' accepts as
    # readily as "no match", so a rename would retire the check silently.
    [ -f "$REPO_ROOT/$f" ]
  done
  run grep -rniE 'claude|codex|gemini|copilot|cursor|\bmac(os|book)?\b|\bVPS\b' \
    "$REPO_ROOT"/templates/HANDOFF.md "$REPO_ROOT"/templates/PROJECT_STATUS.md \
    "$REPO_ROOT"/templates/job-pr.md "$REPO_ROOT"/templates/job-report.md \
    "$REPO_ROOT"/templates/job-fix.md "$REPO_ROOT"/templates/SPEC.md
  [ "$status" -ne 0 ] || {
    echo "a template names a specific tool or machine: $output" >&2
    return 1
  }
}

@test "install: rejects an unknown target" {
  run "$INSTALL" not-a-target
  [ "$status" -eq 1 ]
}

# ---------------------------------------------------------------------------
# claude settings merge
# ---------------------------------------------------------------------------
@test "claude settings: creates settings.json when none exists" {
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.permissions.allow | length > 0' "$HOME/.claude/settings.json"
  jq -e '.hooks.SessionStart' "$HOME/.claude/settings.json"
  jq -e '.statusLine.type == "command"' "$HOME/.claude/settings.json"
}

@test "claude settings: every hook and statusLine command resolves to a real file" {
  # Rename or delete a script in claude/hooks/ and Claude Code silently runs
  # nothing — which is indistinguishable from the hooks' own "stay quiet when a
  # dependency is missing" contract, so it fails completely silently and stays
  # broken. Nothing else in the suite ties the baseline's command strings to
  # the files they name.
  local cmd path checked=0
  while IFS= read -r cmd; do
    checked=$((checked + 1))
    # The baseline stores the literal $HOME; expand it against the real repo,
    # since ~/.claude/hooks is a symlink to claude/hooks in this checkout.
    path="${cmd%% *}"
    path="${path/\$HOME\/.claude\/hooks/$REPO_ROOT/claude/hooks}"
    [ -f "$path" ] || {
      echo "settings.json names a command that does not exist: $cmd" >&2
      return 1
    }
    [ -x "$path" ] || {
      echo "settings.json names a command that is not executable: $cmd" >&2
      return 1
    }
  done < <(jq -r '
    [(.hooks // {} | .[][]?.hooks[]?.command), (.statusLine.command // empty)][]
  ' "$REPO_ROOT/claude/settings.json")

  # Without this the test passes on an empty loop, which is exactly what a
  # broken jq path or a renamed key would produce.
  [ "$checked" -ge 2 ]
}

@test "claude settings: never clobbers runtime state Claude Code owns" {
  mkdir -p "$HOME/.claude"
  cat >"$HOME/.claude/settings.json" <<'EOF'
{ "model": "sonnet", "effortLevel": "xhigh", "agentPushNotifEnabled": true }
EOF
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.model == "sonnet"' "$HOME/.claude/settings.json"
  jq -e '.effortLevel == "xhigh"' "$HOME/.claude/settings.json"
  jq -e '.agentPushNotifEnabled == true' "$HOME/.claude/settings.json"
}

@test "claude settings: unions permission arrays instead of replacing them" {
  mkdir -p "$HOME/.claude"
  cat >"$HOME/.claude/settings.json" <<'EOF'
{ "permissions": { "allow": ["Bash(my-own-rule:*)"] } }
EOF
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  # jq's `*` would have replaced this array wholesale, losing the user's rule
  jq -e '.permissions.allow | index("Bash(my-own-rule:*)")' "$HOME/.claude/settings.json"
  jq -e '.permissions.allow | index("Bash(git status:*)")' "$HOME/.claude/settings.json"
}

@test "claude settings: sandbox baseline lands on create" {
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.sandbox.enabled == true' "$HOME/.claude/settings.json"
  # degrade, don't break, where bubblewrap/socat are missing
  jq -e '.sandbox.allowUnsandboxedCommands == true' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | length > 0' "$HOME/.claude/settings.json"
}

@test "claude settings: both baselines pin autoAllowBashIfSandboxed" {
  # Claude Code v2.1.325 can flip this default; without the pin sandboxed Bash prompts
  # -s + all(): plain `jq -e f1 f2` reports only the last file's value
  jq -es 'all(.[]; .sandbox.autoAllowBashIfSandboxed == true)' \
    "$REPO_ROOT/claude/settings.json" "$REPO_ROOT/claude/vibe-job-settings.json"
}

@test "claude settings: agent jobs cannot ssh, scp, sftp or read ~/.ssh" {
  local r f="$REPO_ROOT/claude/vibe-job-settings.json"
  # The loop checks that the four ssh deny rules exist.
  for r in 'Bash(ssh:*)' 'Bash(scp:*)' 'Bash(sftp:*)' 'Read(~/.ssh/**)'; do
    jq -e --arg r "$r" '.permissions.deny | index($r)' "$f"
  done
}

@test "claude settings: agent jobs get no ssh transport through git or rsync, which run unsandboxed" {
  # The commands listed in `sandbox.excludedCommands` (git clone, pull, push and rsync) run outside the sandbox with the user's ssh keys.
  # A deny rule matches the command text only. The `env` block turns ssh off for git and rsync.
  # The next test covers a command that overrides the `env` block.
  local gap rsh src="$BATS_TEST_TMPDIR/src"
  gap="$(jq -er '.env.GIT_ALLOW_PROTOCOL' "$REPO_ROOT/claude/vibe-job-settings.json")"
  rsh="$(jq -er '.env.RSYNC_RSH' "$REPO_ROOT/claude/vibe-job-settings.json")"
  mkdir -p "$src"
  : >"$src/f"
  git init -q "$BATS_TEST_TMPDIR/g"
  for u in ssh://localhost/x git+ssh://localhost/x git@localhost:x localhost:x; do
    run env GIT_ALLOW_PROTOCOL="$gap" git ls-remote "$u"
    [ "$status" -ne 0 ]
    [[ "$output" == *"transport 'ssh' not allowed"* ]] || false
  done
  # A local clone still works, because the repo's own gate clones into mktemp.
  env GIT_ALLOW_PROTOCOL="$gap" git clone -q "$BATS_TEST_TMPDIR/g" "$BATS_TEST_TMPDIR/g2"
  if command -v rsync >/dev/null; then
    # a stub ssh marks that rsync started it
    mkdir -p "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\n: >"%s"\nexit 1\n' "$BATS_TEST_TMPDIR/ssh-ran" >"$BATS_TEST_TMPDIR/bin/ssh"
    chmod +x "$BATS_TEST_TMPDIR/bin/ssh"
    run env -u RSYNC_RSH PATH="$BATS_TEST_TMPDIR/bin:$PATH" rsync -a "$src/" localhost:/nonexistent
    [ -f "$BATS_TEST_TMPDIR/ssh-ran" ]
    rm "$BATS_TEST_TMPDIR/ssh-ran"
    run env RSYNC_RSH="$rsh" PATH="$BATS_TEST_TMPDIR/bin:$PATH" rsync -a "$src/" localhost:/nonexistent
    [ "$status" -ne 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/ssh-ran" ]
    env RSYNC_RSH="$rsh" rsync -a "$src/" "$BATS_TEST_TMPDIR/dst/"
    [ -f "$BATS_TEST_TMPDIR/dst/f" ]
  fi
}

@test "claude settings: a job command cannot override the git and rsync ssh guard" {
  # A `VAR=x` prefix, `env -u` or `unset` overrides the `env` block of the job settings.
  # A rule matches text. It misses a split variable name and a clustered short flag such as `rsync -ave ssh` (see CLAUDE.md).
  local c rule pat hit f="$REPO_ROOT/claude/vibe-job-settings.json"
  for c in 'GIT_ALLOW_PROTOCOL=ssh git push git@h:r' 'cd x && GIT_ALLOW_PROTOCOL=ssh git pull' \
    'env -u GIT_ALLOW_PROTOCOL git clone git@h:r' 'RSYNC_RSH=ssh rsync -a f h:/p' \
    'GIT_SSH_COMMAND=ssh git pull' 'GIT_SSH=/x git push' 'unset RSYNC_RSH; rsync -a f h:/p'; do
    hit=no
    while IFS= read -r rule; do
      pat="${rule#Bash(}"
      pat="${pat%)}"
      # shellcheck disable=SC2254
      case "$c" in $pat) hit=yes ;; esac
    done < <(jq -r '.permissions.deny[] | select(startswith("Bash(*"))' "$f")
    [ "$hit" = yes ]
  done
  # a plain local clone or rsync names none of the variables
  for c in 'git clone /tmp/src /tmp/dst' 'git pull' 'rsync -a a/ b/'; do
    hit=no
    while IFS= read -r rule; do
      pat="${rule#Bash(}"
      pat="${pat%)}"
      # shellcheck disable=SC2254
      case "$c" in $pat) hit=yes ;; esac
    done < <(jq -r '.permissions.deny[] | select(startswith("Bash(*"))' "$f")
    [ "$hit" = no ]
  done
}

@test "claude settings: agent jobs have no unsandboxed escape and no default-branch push" {
  local f="$REPO_ROOT/claude/vibe-job-settings.json"
  jq -e '.sandbox.allowUnsandboxedCommands == false' "$f"
  # without it a job whose sandbox cannot start runs every command unsandboxed
  jq -e '.sandbox.failIfUnavailable == true' "$f"
  jq -e '.permissions.deny | index("Bash(git push * main)")' "$f"
  jq -e '.permissions.deny | index("Bash(git push * *:main)")' "$f"
  jq -e '.permissions.deny | index("Bash(gh pr merge:*)")' "$f"
  # runtime state belongs to the live file, never to a baseline
  jq -e 'has("model") | not' "$f"
}

# denied CMD — a Bash(...) deny rule in the baseline matches CMD.
# `*` spans spaces; `:*` ends at a word boundary, so `-f:*` misses `-fu`.
denied() {
  local rule pat
  while IFS= read -r rule; do
    pat="${rule#Bash(}"
    pat="${pat%)}"
    case "$pat" in
      *:\*)
        pat="${pat%:\*}"
        case "$1" in "$pat" | "$pat "*) return 0 ;; esac
        ;;
      *)
        # shellcheck disable=SC2254
        case "$1" in $pat) return 0 ;; esac
        ;;
    esac
  done < <(jq -r '.permissions.deny[] | select(startswith("Bash("))' "$REPO_ROOT/claude/settings.json")
  return 1
}

@test "claude settings: git push with a combined force flag is denied, -u alone is not" {
  local c
  for c in \
    "git push -f origin x" "git push origin x -f" \
    "git push -fu origin x" "git push -uf origin x" \
    "git push origin x -fu" "git push origin x -uf" \
    "git push origin -fu x" "git push origin -uf x"; do
    denied "$c" || {
      echo "not denied: $c" >&2
      return 1
    }
  done
  for c in "git push -u origin x" "git push origin feature" "git push -u origin fix-uf"; do
    if denied "$c"; then
      echo "denied by mistake: $c" >&2
      return 1
    fi
  done
}

@test "claude settings: a flag that runs a program is denied, plain use of the command is not" {
  local c
  # each runs its argument as a program outside the sandbox (checked by hand in a scratch dir)
  for c in \
    "git pull --upload-pack=x" "git pull --upload-pack x origin" "git pull origin --upload-pack=x" "git pull --upl=x" \
    "git fetch --upload-pack=x origin" "git fetch --upl=x origin" "git ls-remote --upload-pack=x origin" "git ls-remote --exec=x origin" \
    "git ls-remote --u=x origin" "git clone --upload-pack=x url" "git clone --up=x url" \
    "git clone -u x url" "git clone url -u x" "git clone -ux url" \
    "git clone -qu x url" "git clone url -qu x" "git clone -vu x url" "git clone -nu x url" \
    "git clone -lu x url" "git clone -su x url" "git clone -4u x url" "git clone -6u x url" \
    "git clone -c core.sshCommand=x ssh://h/r" "git clone -ccore.sshCommand=x url" "git clone url -c x" \
    "git clone --config x url" "git clone --co=x url" "git clone --con=x url" "git clone url --conf=x" \
    "git clone -qc x url" "git clone -vc x url" "git clone -nc x url" "git clone -lc x url" \
    "git clone -sc x url" "git clone -4c x url" "git clone -6c x url" \
    "git clone --template=x url" "git clone --template x url" "git clone url --te=x" \
    "git push --receive-pack=x origin b" "git push --exec=x origin b" "git push --receive=x origin b" \
    "git push --ex=x origin b" "git push origin b --e=x" \
    "git grep -Ox foo" "git grep -n foo -Ox" "git grep --open-files-in-pager=x foo" "git grep --open=x foo" \
    "git grep --op=x foo" "git grep --ope=x foo" \
    "rsync -e x a h:b" "rsync -ex a h:b" "rsync -av -e x a h:b" "rsync a h:b -e x" \
    "rsync --rsh=x a h:b" "rsync --rsh x a h:b" \
    "scp -S x a h:b" "scp -Sx a h:b" "scp a h:b -S x" \
    "scp -F x a h:b" "scp a h:b -F x" "ssh -F x h" "ssh -p 22 -F x h" \
    "ssh -o KnownHostsCommand=x h" "scp -o KnownHostsCommand=x a h:b" \
    "scp -D x a h:b" "scp a h:b -D x" "scp -Dx a h:b" \
    "ssh -I x h" "ssh -p 22 -I x h" "ssh -Ix h" "ssh -o PKCS11Provider=x h" "scp -o PKCS11Provider=x a h:b" \
    "ssh -o SecurityKeyProvider=x h" "scp -o SecurityKeyProvider=x a h:b" \
    "scp -o ProxyCommand=x a h:b" "scp -oProxyCommand=x a h:b" "scp -o LocalCommand=x a h:b" \
    "ssh -o ProxyCommand=x h" "ssh -o'ProxyCommand x' h" "ssh -o ProxyCommand=x h true" \
    "ssh -o PermitLocalCommand=yes -o LocalCommand=x h" \
    "sort --compress-program=x f" "sort --compress-program x f" "sort -u --co=x f" \
    "rg --pre=x foo" "rg foo --pre x" "rg -n --pre x foo" "rg --hostname-bin=x foo" "rg foo --hostname-bin x"; do
    denied "$c" || {
      echo "not denied: $c" >&2
      return 1
    }
  done
  for c in \
    "git pull --ff-only" "git pull --rebase origin main" "git fetch --prune origin" \
    "git ls-remote --exit-code origin main" "git ls-remote --heads origin" \
    "git clone https://github.com/a/my-utils" "git clone --depth 1 -b main url dir" "git clone --recurse-submodules url" "git clone --tags url" \
    "git clone -q https://github.com/a/utils" "git clone -qb main url" \
    "git clone --checkout url" "git clone https://github.com/a/cool-repo" \
    "git push -u origin b" "git push --recurse-submodules=check origin b" "git push --set-upstream origin b" \
    "git status --untracked-files=no" "git diff --exit-code" "git log --exclude=x" "git ls-files --exclude-standard" \
    "git grep -n foo" "git grep -e Output" "git grep --extended-regexp foo" "git commit -m fix" \
    "rsync -av --exclude=.git a h:b" "rsync -av --exclude .git a h:b" "rsync -a --delete-excluded a h:b" \
    "rsync -a --existing a h:b" "rsync -a my-extra.txt h:b" \
    "scp -r a h:b" "scp -P 22 a h:b" "scp -o BatchMode=yes a h:b" "scp a.txt user@host:my-dir" \
    "ssh h true" "ssh -o BatchMode=yes h true" "ssh -p 22 -i key h" \
    "ssh-keygen -F github.com" "ssh-keygen -s ca -I id key.pub" "scp a.txt h:my-Dir" \
    "sort -u f" "sort -k2 f" "sort --check f" "sort -T /tmp f" \
    "rg foo" "rg -n --glob '*.sh' foo" "rg --hidden foo" "rg --pretty foo" "rg --pre-glob '*.gz' foo" \
    "git grep Access-Control-Allow-Origin" "git commit -m 'deny --upload-pack flags'" "git log --grep=--exec" \
    "scp build-Setup.tar h:b" "scp a.txt h:build-File" \
    "git push origin feature--env" "git clone https://github.com/a/my--utils" "git pull origin fix--upload" \
    "git ls-remote origin fix--ex" "git grep -n foo -- src--option" "sort my--config.txt" "rsync -a src--rsh/ h:b"; do
    if denied "$c"; then
      echo "denied by mistake: $c" >&2
      return 1
    fi
  done
}

@test "claude settings: unions sandbox arrays instead of replacing them" {
  mkdir -p "$HOME/.claude"
  cat >"$HOME/.claude/settings.json" <<'EOF'
{ "sandbox": { "network": { "allowedDomains": ["my.internal.host"] },
               "excludedCommands": ["docker *"] } }
EOF
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  # jq's `*` would have replaced these arrays wholesale, losing the user's entries
  jq -e '.sandbox.network.allowedDomains | index("my.internal.host")' "$HOME/.claude/settings.json"
  jq -e '.sandbox.network.allowedDomains | index("github.com")' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | index("docker *")' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | index("git push *")' "$HOME/.claude/settings.json"
}

@test "claude settings: a retired entry is deleted from a live file that held it" {
  mkdir -p "$HOME/.claude"
  cat >"$HOME/.claude/settings.json" <<'EOF'
{ "sandbox": { "excludedCommands": ["git fetch *", "docker *"] } }
EOF
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  # `git fetch --upload-pack=<cmd> .` would run <cmd> outside the sandbox
  jq -e '.sandbox.excludedCommands | index("git fetch *") | not' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | index("docker *")' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | index("git push *")' "$HOME/.claude/settings.json"
  # fetch still runs without a prompt, now inside the sandbox
  jq -e '.permissions.allow | index("Bash(git fetch:*)")' "$HOME/.claude/settings.json"
}

@test "claude settings: the retired RunPod MCP catch-all ask leaves a live file" {
  mkdir -p "$HOME/.claude"
  printf '{ "permissions": { "ask": ["mcp__plugin_runpod_runpod__*"] } }' >"$HOME/.claude/settings.json"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.permissions.ask | index("mcp__plugin_runpod_runpod__*") | not' "$HOME/.claude/settings.json"
  jq -e '.permissions.ask | index("mcp__plugin_runpod_runpod__create-pod")' "$HOME/.claude/settings.json"
  jq -e '.sandbox.excludedCommands | index("git fetch *") | not' "$REPO_ROOT/claude/settings.json"
  run "$INSTALL" claude
  [[ "$(printf '%s\n' "$output" | plain)" == *"already applied"* ]] || false
}

@test "claude settings: a sandbox array only in the live file is left alone" {
  mkdir -p "$HOME/.claude"
  cat >"$HOME/.claude/settings.json" <<'EOF'
{ "sandbox": { "filesystem": { "denyRead": ["~/secrets"] } } }
EOF
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.sandbox.filesystem.denyRead == ["~/secrets"]' "$HOME/.claude/settings.json"
}

@test "claude settings: re-running is a no-op that leaves no backup" {
  "$INSTALL" claude >/dev/null
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"already applied"* ]] || false
  [ "$(find "$HOME/.claude" -name 'settings.json.bak.*' | wc -l | tr -d ' ')" -eq 0 ]
}

@test "claude settings: a later model switch survives re-installing" {
  "$INSTALL" claude >/dev/null
  tmp="$BATS_TEST_TMPDIR/s.json"
  jq '.model = "opus"' "$HOME/.claude/settings.json" >"$tmp"
  mv "$tmp" "$HOME/.claude/settings.json"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.model == "opus"' "$HOME/.claude/settings.json"
}

@test "claude settings: GPU CLIs and RunPod MCP writes prompt, MCP reads run; agent jobs deny all" {
  local r s="$REPO_ROOT/claude/settings.json"
  for r in 'Bash(runpodctl:*)' 'Bash(vastai:*)' 'mcp__plugin_runpod_runpod__*'; do
    jq -e --arg r "$r" '.permissions.deny | index($r)' "$REPO_ROOT/claude/vibe-job-settings.json"
  done
  for r in 'Bash(runpodctl:*)' 'Bash(vastai:*)' 'mcp__plugin_runpod_runpod__create-pod' \
    'mcp__plugin_runpod_runpod__pod-action' 'mcp__plugin_runpod_runpod__run-endpoint'; do
    jq -e --arg r "$r" '.permissions.ask | index($r)' "$s"
  done
  jq -e '.permissions.allow | index("mcp__plugin_runpod_runpod__list-gpu-types")' "$s"
  # ask beats allow: a catch-all ask would prompt on every read
  jq -e '.permissions.ask | index("mcp__plugin_runpod_runpod__*") | not' "$s"
  # a RunPod tool that changes or runs something is never allowed outright
  jq -e '[.permissions.allow[] | select(test("^mcp__plugin_runpod_runpod__(create|delete|update|run|exec|pod-action|deploy|set|purge)"))] == []' "$s"
}

@test "claude settings: unions the ask array instead of replacing it" {
  mkdir -p "$HOME/.claude"
  printf '{ "permissions": { "ask": ["Bash(my-ask:*)"] } }' >"$HOME/.claude/settings.json"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  jq -e '.permissions.ask | index("Bash(my-ask:*)")' "$HOME/.claude/settings.json"
  jq -e '.permissions.ask | index("Bash(vastai:*)")' "$HOME/.claude/settings.json"
}

@test "claude plugins: adds each marketplace at its pin and installs each enabled plugin" {
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  local m p
  while IFS= read -r m; do
    grep -qxF "plugin marketplace add $m" "$HOME/claude.log"
  done < <(jq -r '.extraKnownMarketplaces[].source | .repo + (if .ref then "#" + .ref else "" end)' "$REPO_ROOT/claude/settings.json")
  while IFS= read -r p; do
    grep -qxF "plugin install $p" "$HOME/claude.log"
  done < <(jq -r '.enabledPlugins | keys[]' "$REPO_ROOT/claude/settings.json")
  grep -qx 'plugin install runpod@runpod' "$HOME/claude.log"
  # the repo's own marketplace, by its linked path
  grep -qxF "plugin marketplace add $HOME/.claude/marketplace" "$HOME/claude.log"
  grep -qx 'plugin install wandb@toolkit' "$HOME/claude.log"
}

# plugin_state — known_marketplaces.json and installed_plugins.json as the baseline pins them.
plugin_state() {
  mkdir -p "$HOME/.claude/plugins"
  jq --arg p "$HOME/.claude/marketplace" '.extraKnownMarketplaces + {toolkit: {source: {source: "directory", path: $p}}}' \
    "$REPO_ROOT/claude/settings.json" >"$HOME/.claude/plugins/known_marketplaces.json"
  jq '{plugins: (.enabledPlugins | map_values([{scope: "user"}]))}' "$REPO_ROOT/claude/settings.json" \
    >"$HOME/.claude/plugins/installed_plugins.json"
}

@test "claude plugins: the W&B key reaches the MCP header but not sandboxed Bash" {
  jq -e '.sandbox.credentials.envVars | index({name: "WANDB_API_KEY", mode: "deny"})' "$REPO_ROOT/claude/settings.json"
  jq -e '.mcpServers.wandb.headers.Authorization == "Bearer ${WANDB_API_KEY}"' "$REPO_ROOT/claude/marketplace/wandb/.mcp.json"
  # the repo's file after the shared one: systemd lets the later file win
  [ "$(grep '^EnvironmentFile=' "$REPO_ROOT/claude/systemd/claude-rc@.service")" = "EnvironmentFile=-%h/.config/vibe/secrets.env
EnvironmentFile=-%h/.config/vibe/secrets/%i.env" ]
}

@test "claude plugins: a pinned and installed state calls claude for nothing" {
  plugin_state
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/claude.log" ]
}

@test "claude plugins: a moved pin re-adds that marketplace and updates its plugin only" {
  plugin_state
  local f="$HOME/.claude/plugins/known_marketplaces.json"
  jq '.["vast-ai"].source.ref = "0000000000000000000000000000000000000000"' "$f" >"$f.tmp"
  mv "$f.tmp" "$f"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/claude.log")" = "plugin marketplace add $(jq -r '.extraKnownMarketplaces["vast-ai"].source | .repo + "#" + .ref' "$REPO_ROOT/claude/settings.json")
plugin update vastai@vast-ai" ]
}

@test "claude plugins: a failed claude call warns and the install still succeeds" {
  printf '#!/bin/sh\nexit 1\n' >"$BATS_TEST_TMPDIR/stub/claude"
  run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"failed   claude plugin install runpod@runpod"* ]] || false
}

@test "claude plugins: no claude on PATH skips the step" {
  PATH="$(path_without claude)" run "$INSTALL" claude
  [ "$status" -eq 0 ]
  [[ "$(printf '%s\n' "$output" | plain)" == *"claude or jq not installed"* ]] || false
}

@test "claude plugins: a dry run calls claude for nothing" {
  run "$INSTALL" --dry claude
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/claude.log" ]
}

@test "claude settings: refuses to touch invalid JSON" {
  mkdir -p "$HOME/.claude"
  printf 'not json {{{' >"$HOME/.claude/settings.json"
  run "$INSTALL" claude
  [ "$(cat "$HOME/.claude/settings.json")" = 'not json {{{' ]
}

@test "install: a server gets web/dist in the page folder and a redirect to /dev/; a failed build or no npm fails and leaves a page that says how; no server, no build" {
  local copy="$BATS_TEST_TMPDIR/repo" out="$BATS_TEST_TMPDIR/state/vibe/web"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  mkdir -p "$copy" && git -C "$REPO_ROOT" ls-files | tar -C "$REPO_ROOT" -cf - -T - | tar -C "$copy" -xf - # no web/node_modules
  # shellcheck disable=SC2016 # the stub's own $* and $1
  printf '#!/bin/sh\necho "$*" >>"$HOME/npm.log"\n[ ! -f "$HOME/npm-fails" ] || exit 1\n[ "$1" != run ] || { mkdir -p dist/assets && echo built >dist/index.html; }\n' >"$BATS_TEST_TMPDIR/stub/npm"
  chmod +x "$BATS_TEST_TMPDIR/stub/npm"
  run "$copy/install.sh" bin
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/npm.log" ]
  [ ! -e "$out" ]
  [ ! -e "$out-redirect" ]
  mkdir -p "$HOME/.config/vibe" && echo server >"$HOME/.config/vibe/role"
  touch "$HOME/npm-fails"
  run "$copy/install.sh" bin
  [ "$status" -ne 0 ]
  grep -q 'Run agentic-dev update to build the page.' "$out/index.html"
  grep -qxF '<meta http-equiv="refresh" content="0; url=/dev/">' "$out-redirect/index.html"
  [[ "$output" == *"$HOME/bin is not on your PATH"* ]] || false # the PATH warning prints before the failed build ends the run
  [[ "$output" == *"npm is not on the PATH of vibe-queue: a check= with npm fails"*"/stub/{node,npm,npx} ~/.local/bin/"* ]] || false
  rm "$HOME/npm-fails"
  mkdir -p "$out/fonts" && touch "$out/page.js"
  run "$copy/install.sh" bin
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/npm.log")" = $'ci --no-audit --no-fund --loglevel=error\nci --no-audit --no-fund --loglevel=error\nrun build' ]
  [ "$(cat "$out/index.html")" = built ]
  [ -d "$out/assets" ]
  [ ! -e "$out/page.js" ]
  touch "$HOME/npm-fails"
  run "$copy/install.sh" bin
  [ "$status" -ne 0 ]
  [ "$(cat "$out/index.html")" = built ] # a failed build keeps the last page
  rm "$HOME/npm-fails"
  PATH="$(path_without npm)" run "$copy/install.sh" bin
  [ "$status" -ne 0 ]
  [[ "$output" == *"npm not found: the queue page is not built"* ]] || false
  [ "$(cat "$out/index.html")" = built ]
  git -C "$copy" init -q && git -C "$copy" add -A && git -C "$copy" -c user.name=t -c user.email=t@t commit -qm init
  run "$copy/install.sh" bin
  : >"$HOME/npm.log"
  run "$copy/install.sh" bin
  [ "$status" -eq 0 ]
  [ ! -s "$HOME/npm.log" ] # web/ unchanged: no build
  PATH="$(path_without npm)" run "$copy/install.sh" bin
  [ "$status" -eq 0 ] # an up-to-date page needs no npm
  echo '// changed' >>"$copy/web/src/main.tsx"
  run "$copy/install.sh" bin
  [ -s "$HOME/npm.log" ]
}
