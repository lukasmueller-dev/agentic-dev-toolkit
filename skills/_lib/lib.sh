# shellcheck shell=bash
#
# lib.sh — helpers shared by bin/vibe and the skill scripts: die/info, template rendering
# (the placeholder contract in templates/README.md), git and worktree helpers.
#
# Sourced, never executed. The caller runs under `set -euo pipefail` and has
# resolved its own real location first (script_dir cannot live here).
#
# The `_lib` name keeps this directory out of ~/.claude/skills: install.sh
# skips `skills/_*`.

die() {
  echo "${LIB_PROG:-lib}: $*" >&2
  exit 1
}
info() { echo "${LIB_PROG:-lib}: $*" >&2; }

command -v git >/dev/null 2>&1 || die "'git' is required but not installed."

# ---------------------------------------------------------------------------
# Locating the templates. This file lives at skills/_lib/, so the toolkit
# root is two levels up. The caller sourced us by an already-resolved
# physical path, so BASH_SOURCE needs no symlink walking of its own.
# ---------------------------------------------------------------------------
LIB_DIR_SELF="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOOLKIT_HOME="$(dirname "$(dirname "$LIB_DIR_SELF")")"
# shellcheck disable=SC2034  # consumed by the sourcing scripts
TEMPLATE_DIR="${TOOLKIT_TEMPLATE_DIR:-$TOOLKIT_HOME/templates}"

# render_template FILE [TOKEN VALUE]... — print FILE with each TOKEN replaced.
# Pure bash: no sed, so a value containing slashes (worktree paths hold them)
# needs no escaping. One left-to-right scan: the earliest remaining token
# occurrence is copied out with its value and scanning resumes AFTER the
# inserted value, so a value that itself contains another token renders
# literally instead of being re-substituted by a later pass — the old
# one-token-at-a-time ${content//tok/val} loop got that wrong. Avoiding
# ${var//pat/rep} entirely also retires the bash ≥5.2 patsub_replacement
# hazard ('&' in the value expanding to the matched pattern) this function
# used to shopt around.
render_template() {
  local tpl="$1"
  shift
  local -a toks=() vals=()
  while (($# >= 2)); do
    toks+=("$1")
    vals+=("$2")
    shift 2
  done
  local rest out="" pre
  rest="$(cat "$tpl")"
  local i best_at best_i
  while [[ -n "$rest" ]]; do
    best_at=-1 best_i=0
    for ((i = 0; i < ${#toks[@]}; i++)); do
      # prefix before the token's first occurrence; unchanged means absent
      pre="${rest%%"${toks[$i]}"*}"
      if [[ "$pre" != "$rest" ]] && ((best_at < 0 || ${#pre} < best_at)); then
        best_at=${#pre}
        best_i=$i
      fi
    done
    if ((best_at < 0)); then
      out+="$rest"
      break
    fi
    out+="${rest:0:best_at}${vals[$best_i]}"
    rest="${rest:$((best_at + ${#toks[$best_i]}))}"
  done
  printf '%s\n' "$out"
}

# md_section FILE HEADING [INDENT] — body of '## HEADING' in FILE, without
# blank lines and template placeholders (_..._), each line prefixed by INDENT.
md_section() {
  awk -v h="## $2" -v ind="${3:-}" '
    $0 == h { on = 1; next }
    on && /^## / { exit }
    on && !/^_.*_$/ && NF { print ind $0 }' "$1"
}

# ---------------------------------------------------------------------------
# Git helpers.
# ---------------------------------------------------------------------------
main_repo_root() {
  local common
  common="$(git rev-parse --git-common-dir 2>/dev/null)" || die "not inside a git repository."
  common="$(cd "$(dirname "$common")" && pwd)/$(basename "$common")"
  dirname "$common"
}
slug() { echo "$1" | tr '[:upper:] /' '[:lower:]--' | sed 's/[^a-z0-9._-]//g'; }
# worktree_dir BRANCH — where a brief is staged: the same place Claude Code
# puts its own worktrees, so one 'git worktree list' shows both.
worktree_dir() { echo "$(main_repo_root)/.claude/worktrees/$1"; }

# ff_main_quiet MAIN — best-effort fast-forward of MAIN's checked-out branch
# to its upstream, right before a new task branch is cut from MAIN's HEAD.
# A dirty tree, no upstream or a failed fetch is skipped. A failed merge stops
# the caller with git's error. Untracked files are ignored — .claude/worktrees/ is one.
ff_main_quiet() {
  local main="$1"
  [[ -z "$(git -C "$main" status --porcelain --untracked-files=no 2>/dev/null)" ]] || return 0
  git -C "$main" rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1 || return 0
  git -C "$main" fetch -q 2>/dev/null || return 0
  local base
  base="$(git -C "$main" merge-base @ '@{u}' 2>/dev/null)" || return 0
  [[ "$base" == "$(git -C "$main" rev-parse @)" ]] || return 0
  [[ "$base" != "$(git -C "$main" rev-parse '@{u}')" ]] || return 0
  local branch err
  branch="$(git -C "$main" rev-parse --abbrev-ref HEAD 2>/dev/null)" || return 0
  err="$(git -C "$main" merge -q --ff-only '@{u}' 2>&1)" ||
    die "cannot fast-forward $branch; a new branch would start from a stale HEAD: $err"
  info "fast-forwarded $branch before branching"
}

# agent_git ARGS — git with hooks off, for each unsandboxed call on a tree an agent wrote:
# a relative core.hooksPath would run the agent's hook with the user's credentials.
agent_git() { git -c core.hooksPath=/dev/null "$@"; }

# lfs_push_paths DIR REMOTE REF — the paths filter=lfs maps that REF adds or changes and
# REMOTE lacks. shortcut: attributes come from DIR's work tree, so a .gitattributes REF changes is missed.
lfs_push_paths() {
  agent_git -C "$1" log --cc --name-only --format= --diff-filter=d "$3" --not "--remotes=$2" -- 2>/dev/null |
    agent_git -C "$1" check-attr --stdin filter 2>/dev/null | grep ': filter: lfs$' || true
}

# agent_push DIR ARGS REMOTE REFSPEC — `git push` from DIR with hooks off. Refused when git-lfs
# is installed and the commits to push add or change an LFS path: the pre-push hook that uploads
# the LFS objects is off, so only pointers would land. A refusal sets LFS_REFUSED=1.
agent_push() {
  local dir="$1" remote="" ref="" a
  shift
  for a in "$@"; do remote="$ref" ref="$a"; done
  ref="${ref#+}"
  LFS_REFUSED=""
  if command -v git-lfs >/dev/null 2>&1 && [[ -n "$(lfs_push_paths "$dir" "$remote" "${ref%%:*}")" ]]; then
    # shellcheck disable=SC2034 # read by bin/vibe
    LFS_REFUSED=1
    echo "git-lfs: not pushed from $dir (hooks off) — push it by hand" >&2
    return 1
  fi
  agent_git -C "$dir" push "$@"
}

# ensure_worktree MAIN BRANCH DIR [BASE] — create DIR as a worktree for BRANCH.
# Preference order: existing local branch; branch on origin (fetched when
# needed, and tracked — so a brief pushed from another machine is picked up
# instead of shadowed by a fresh branch off HEAD); new branch off BASE when it
# resolves (untracked, so it never pushes to BASE); new branch off HEAD. Only
# the last case calls ff_main_quiet: the others do not depend on MAIN's HEAD.
# The first two check out a branch an agent may have written: hooks off.
ensure_worktree() {
  local main="$1" branch="$2" dir="$3" base="${4:-}"
  mkdir -p "$(dirname "$dir")"
  if git -C "$main" show-ref --verify --quiet "refs/heads/$branch"; then
    agent_git -C "$main" worktree add "$dir" "$branch"
  else
    git -C "$main" show-ref --verify --quiet "refs/remotes/origin/$branch" ||
      git -C "$main" fetch -q origin "$branch" >/dev/null 2>&1 || true
    if git -C "$main" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
      agent_git -C "$main" worktree add --track -b "$branch" "$dir" "origin/$branch"
    elif [[ -n "$base" ]] && git -C "$main" rev-parse -q --verify "$base^{commit}" >/dev/null; then
      git -C "$main" worktree add --no-track -b "$branch" "$dir" "$base"
    else
      ff_main_quiet "$main"
      git -C "$main" worktree add -b "$branch" "$dir"
    fi
  fi
  info "created worktree: $dir (branch: $branch)"
}
