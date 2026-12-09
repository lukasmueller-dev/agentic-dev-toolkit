#!/usr/bin/env bats
#
# bin/skill-lint — the mechanical skill checks. Every fixture is built under
# $BATS_TEST_TMPDIR, so nothing here touches a real skills directory.

load helper

setup() {
  LINT="$REPO_ROOT/bin/skill-lint"
  SKILLS="$BATS_TEST_TMPDIR/skills"
  mkdir -p "$SKILLS"
}

# writeskill <name> <name-field> <description-field> — a skill with valid
# frontmatter shape and the given name/description values.
writeskill() {
  local d="$SKILLS/$1"
  mkdir -p "$d"
  {
    printf -- '---\n'
    printf 'name: %s\n' "$2"
    printf 'description: %s\n' "$3"
    printf -- '---\n\n# body\n'
  } >"$d/SKILL.md"
}

GOOD_DESC="Analyzes the thing and reports findings; use it when the user asks to check the thing."

# min_path <dir> <tool>... — a PATH holding only the named tools, symlinked in.
# Used to prove the linter runs on a bare PATH.
min_path() {
  local out="$1"
  shift
  mkdir -p "$out"
  local t p
  for t in "$@"; do
    p="$(command -v "$t")" || continue
    ln -sf "$p" "$out/$t"
  done
  printf '%s' "$out"
}

# ---------------------------------------------------------------------------
# The happy path
# ---------------------------------------------------------------------------
@test "clean skill passes with no findings" {
  writeskill good good "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"0 error(s), 0 warning(s)"* ]] || false
}

# ---------------------------------------------------------------------------
# Frontmatter structure
# ---------------------------------------------------------------------------
@test "missing frontmatter is an error" {
  mkdir -p "$SKILLS/nofm"
  printf '# just a heading\n' >"$SKILLS/nofm/SKILL.md"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"must start with YAML frontmatter"* ]] || false
}

@test "unclosed frontmatter is an error" {
  mkdir -p "$SKILLS/open"
  printf -- '---\nname: open\ndescription: %s\n' "$GOOD_DESC" >"$SKILLS/open/SKILL.md"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"not closed by a second"* ]] || false
}

# A large body after the closing '---' used to false-positive as unclosed:
# `sed ... | grep -qx -- '---'` lets grep exit the moment it matches, and on
# a big enough file sed is still writing when that happens - SIGPIPE kills
# sed, and `set -o pipefail` turns that into the pipeline's exit status
# instead of grep's success.
@test "a large body after the closing --- is not a false-positive unclosed error" {
  local d="$SKILLS/big"
  mkdir -p "$d"
  {
    printf -- '---\n'
    printf 'name: big\n'
    printf 'description: %s\n' "$GOOD_DESC"
    printf -- '---\n\n'
    for _ in $(seq 1 20000); do
      printf 'padding line to force a large write through the frontmatter check\n'
    done
  } >"$d/SKILL.md"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" != *"not closed by a second"* ]] || false
}

# ---------------------------------------------------------------------------
# name field
# ---------------------------------------------------------------------------
@test "missing name is an error" {
  local d="$SKILLS/noname"
  mkdir -p "$d"
  printf -- '---\ndescription: %s\n---\n' "$GOOD_DESC" >"$d/SKILL.md"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"missing 'name:'"* ]] || false
}

@test "name not matching the directory is an error" {
  writeskill mydir otherName "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not match directory"* ]] || false
}

@test "uppercase name is an error" {
  # The directory carries the same bad value so only the charset rule fires.
  writeskill BadName BadName "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"lowercase letters, digits and single hyphens"* ]] || false
}

@test "name containing claude is an error" {
  writeskill claude-helper claude-helper "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"must not contain 'claude' or 'anthropic'"* ]] || false
}

@test "name over 64 characters is an error" {
  local n="aaaaaaaaaa-aaaaaaaaaa-aaaaaaaaaa-aaaaaaaaaa-aaaaaaaaaa-aaaaaaaaaa-aa"
  writeskill "$n" "$n" "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"exceeds 64 characters"* ]] || false
}

# ---------------------------------------------------------------------------
# description field
# ---------------------------------------------------------------------------
@test "missing description is an error" {
  local d="$SKILLS/nodesc"
  mkdir -p "$d"
  printf -- '---\nname: nodesc\n---\n' >"$d/SKILL.md"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"missing 'description:'"* ]] || false
}

@test "over-long description is an error" {
  local long
  long="$(printf 'x%.0s' $(seq 1 1100))"
  writeskill big big "$long"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"over the 1024 limit"* ]] || false
}

@test "first-person description is a warning, not an error" {
  writeskill me me "You should use this whenever you want to analyze the thing in great detail."
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warn: "* ]] || false
  [[ "$output" == *"first-person"* ]] || false
}

@test "short description is a warning" {
  writeskill tiny tiny "Does a thing."
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"too thin to trigger"* ]] || false
}

@test "--strict promotes a warning to an error" {
  writeskill tiny tiny "Does a thing."
  run "$LINT" --strict "$SKILLS"
  [ "$status" -eq 1 ]
  [[ "$output" == *"error: "* ]] || false
}

# ---------------------------------------------------------------------------
# Skipping and discovery
# ---------------------------------------------------------------------------
@test "underscore-prefixed directories are skipped" {
  # A broken skill under _template must not be reported.
  mkdir -p "$SKILLS/_template"
  printf 'no frontmatter here\n' >"$SKILLS/_template/SKILL.md"
  writeskill good good "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"checked 1 skill(s)"* ]] || false
}

@test "directories without a SKILL.md are ignored" {
  mkdir -p "$SKILLS/notaskill"
  printf 'hello\n' >"$SKILLS/notaskill/README.md"
  writeskill good good "$GOOD_DESC"
  run "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"checked 1 skill(s)"* ]] || false
}

@test "no argument is a usage error, even with ./skills present" {
  writeskill good good "$GOOD_DESC"
  cd "$BATS_TEST_TMPDIR"
  run "$LINT"
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage:"* ]] || false
}

# ---------------------------------------------------------------------------
# Tool set — the linter needs nothing but bash, sed, grep and head.
# ---------------------------------------------------------------------------
@test "a clean skill passes with only bash, sed, grep and head on PATH" {
  writeskill good good "$GOOD_DESC"
  local p
  p="$(min_path "$BATS_TEST_TMPDIR/pathA" bash env sed grep head basename dirname)"
  run env PATH="$p" "$LINT" "$SKILLS"
  [ "$status" -eq 0 ]
  [[ "$output" == *"checked 1 skill(s)"* ]] || false
}

@test "a nonexistent skills directory is an error" {
  run "$LINT" "$BATS_TEST_TMPDIR/does-not-exist"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no such directory"* ]] || false
}

# ---------------------------------------------------------------------------
# Single-skill targeting — a directory that is itself a skill (used by the hook)
# ---------------------------------------------------------------------------
@test "a single skill directory lints just that skill" {
  writeskill one one "$GOOD_DESC"
  writeskill two two "You should use this when you want to do the second thing in full."
  run "$LINT" "$SKILLS/one"
  [ "$status" -eq 0 ]
  # Only 'one' was checked; 'two' (which has a warning) was not.
  [[ "$output" == *"checked 1 skill(s)"* ]] || false
  [[ "$output" != *"first-person"* ]] || false
}

@test "a single skill directory reports its own findings" {
  writeskill bad Wrong "$GOOD_DESC"
  run "$LINT" "$SKILLS/bad"
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not match directory"* ]] || false
}

@test "pointing at an underscore skill directory checks nothing" {
  mkdir -p "$SKILLS/_template"
  printf 'broken\n' >"$SKILLS/_template/SKILL.md"
  run "$LINT" "$SKILLS/_template"
  [ "$status" -eq 0 ]
  [[ "$output" == *"checked 0 skill(s)"* ]] || false
}
