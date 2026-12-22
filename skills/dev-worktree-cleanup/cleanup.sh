#!/usr/bin/env bash
#
# cleanup.sh — find and remove the git worktrees and local branches of a
# repo whose work has landed on the default branch.
#
#   cleanup.sh scan [<repo>]
#       Fetch (best effort), then print one tab-separated line per linked
#       worktree of <repo> (default: the current repo), then one per local
#       branch without a worktree (<path> is branch:<name>):
#         <state>  <path>  <branch>  <reason>
#       The default branch and checked-out branches get no branch line.
#       merged    work is on the default branch, or a merged PR has it
#                 and its upstream was deleted
#       prunable  directory is gone; only git's record is left
#       dirty     uncommitted or untracked changes
#       ignored   git-ignored files that removal would delete
#       unpushed  commits that are not on the default branch
#       locked    held by a running session
#       current   the worktree this command runs in
#
#   cleanup.sh remove <path|branch:NAME>...
#       Remove each worktree that scan rates merged or prunable, and delete
#       its local branch; delete each branch:NAME that scan rates merged.
#       Rates each again first; refuses every other state. Does not fetch.
set -euo pipefail

# The skill directory is symlinked into ~/.claude/skills, so $PWD and $0 both
# point somewhere useless. Walk the symlink chain; `readlink -f` is avoided
# for BSD/macOS compatibility.
script_dir() {
  local src="${BASH_SOURCE[0]}" dir
  while [[ -L "$src" ]]; do
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="$dir/$src"
  done
  cd -P "$(dirname "$src")" && pwd
}

SKILL_DIR="$(script_dir)"
# shellcheck disable=SC2034  # read by the lib's die/info message prefix
LIB_PROG=cleanup
# shellcheck disable=SC1091  # path only exists at runtime, resolved above
. "$(dirname "$SKILL_DIR")/_lib/lib.sh"

# default_ref — origin's default branch as a ref, e.g. origin/main.
default_ref() {
  local ref b
  ref="$(agent_git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || true)"
  if [[ -n "$ref" ]]; then
    printf '%s\n' "$ref"
    return 0
  fi
  for b in main master; do
    if agent_git show-ref --verify --quiet "refs/remotes/origin/$b"; then
      printf 'origin/%s\n' "$b"
      return 0
    fi
  done
  die "cannot resolve the default branch — no origin/HEAD, origin/main, or origin/master ref."
}

# physical DIR — DIR with symlinks resolved; when DIR is gone, its parent is.
physical() {
  (cd -P "$1" 2>/dev/null && pwd) ||
    (cd -P "$(dirname "$1")" 2>/dev/null && printf '%s/%s\n' "$(pwd)" "$(basename "$1")") ||
    printf '%s\n' "$1"
}

# The worktree the caller runs in, resolved before any cd: never removable.
CUR_WT="$(physical "$(agent_git rev-parse --show-toplevel 2>/dev/null || pwd)")"

# ignored_keep PATH — the git-ignored files of worktree PATH that removal
# would lose, as "a, b, c (+N more)"; empty when nothing but caches is left.
ignored_keep() {
  local all
  all="$(agent_git -C "$1" -c core.quotePath=false ls-files --others --ignored --exclude-standard 2>/dev/null)" || {
    printf 'cannot list the git-ignored files\n'
    return 0
  }
  awk '
    function regen(p) {
      return p ~ /(^|\/)(\.venv|node_modules|__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|\.hypothesis|\.tox|\.vscode)(\/|$)/ ||
        p ~ /(^|\/)[^\/]+\.egg-info(\/|$)/ ||
        p ~ /(^|\/)(\.DS_Store|[^\/]+\.sw[po]|[^\/]+\.tsbuildinfo)$/ ||
        p ~ /^(target|dist|build|web\/dist|web\/test-results|web\/e2e\/shots)(\/|$)/ ||
        p == ".claude/settings.local.json"
    }
    length($0) && !regen($0) {
      n++
      if (n <= 3) l = l (n > 1 ? ", " : "") $0
    }
    END { if (n > 3) l = l " (+" (n - 3) " more)"; if (n) print l }
  ' <<<"$all"
}

# landed_or_ignored PATH REASON — "merged<TAB>REASON", or "ignored" when
# PATH holds git-ignored files that removal would delete.
landed_or_ignored() {
  local keep
  keep="$(ignored_keep "$1")"
  if [[ -n "$keep" ]]; then
    printf 'ignored\t%s\n' "$keep"
  else
    printf 'merged\t%s\n' "$2"
  fi
}

# pr_landed DIR REV BRANCH — succeed when a merged PR of BRANCH holds REV (resolved in DIR):
# as one of its commits, or in the history of its head. Fails when gh is missing or errors.
# shortcut: --limit above 20 makes GitHub refuse the query (node cap), so the 10 newest merged PRs count and an older PR's worktree stays `unpushed`;
# upgrade: query `headRefOid` alone with a high limit, and `commits` only on a miss.
pr_landed() {
  local oids oid head
  command -v gh >/dev/null 2>&1 || return 1
  head="$(agent_git -C "$1" rev-parse --verify -q "$2^{commit}" 2>/dev/null)" || return 1
  oids="$(gh pr list --head "$3" --state merged --json headRefOid,commits --limit 10 \
    --jq '.[] | .headRefOid, (.commits[].oid)' 2>/dev/null)" || return 1
  while IFS= read -r oid; do
    [[ -n "$oid" ]] || continue
    if [[ "$oid" == "$head" ]] || agent_git -C "$1" merge-base --is-ancestor "$head" "$oid" 2>/dev/null; then return 0; fi
  done <<<"$oids"
  return 1
}

# classify PATH BRANCH LOCKED PRUNABLE REF CURRENT — print "state<TAB>reason".
classify() {
  local path="$1" branch="$2" locked="$3" prunable="$4" ref="$5" cur="$6" track
  if [[ "$prunable" == 1 || ! -d "$path" ]]; then
    printf 'prunable\tdirectory is gone\n'
  elif [[ "$(physical "$path")" == "$cur" ]]; then
    printf 'current\tthis command runs here\n'
  elif [[ "$locked" == 1 ]]; then
    printf 'locked\theld by a running session\n'
  elif [[ -n "$(agent_git -C "$path" status --porcelain 2>/dev/null)" ]]; then
    printf 'dirty\tuncommitted or untracked changes\n'
  elif agent_git -C "$path" merge-base --is-ancestor HEAD "$ref" 2>/dev/null; then
    landed_or_ignored "$path" "all commits are on $ref"
  else
    track=""
    if [[ -n "$branch" ]]; then
      track="$(agent_git for-each-ref --format='%(upstream:track)' "refs/heads/$branch" 2>/dev/null || true)"
    fi
    if [[ "$track" == "[gone]" ]] && pr_landed "$path" HEAD "$branch"; then
      landed_or_ignored "$path" "upstream branch was deleted after a merged PR"
    else
      printf 'unpushed\tcommits that are not on %s\n' "$ref"
    fi
  fi
}

# classify_branch BRANCH REF — print "state<TAB>reason" for a local branch without a worktree.
classify_branch() {
  local track
  if agent_git merge-base --is-ancestor "refs/heads/$1" "$2" 2>/dev/null; then
    printf 'merged\tthe tip is on %s\n' "$2"
    return 0
  fi
  track="$(agent_git for-each-ref --format='%(upstream:track)' "refs/heads/$1" 2>/dev/null || true)"
  if [[ "$track" == "[gone]" ]] && pr_landed . "refs/heads/$1" "$1"; then
    printf 'merged\tupstream branch was deleted after a merged PR\n'
  else
    printf 'unpushed\tcommits that are not on %s\n' "$2"
  fi
}

# scan_lines [PATH|branch:NAME] — one "state<TAB>path<TAB>branch<TAB>reason" line per linked
# worktree of the repo in $PWD, then one per local branch without a worktree (path "branch:NAME");
# or only the line for PATH or branch:NAME. branch is "-" when detached.
# The first porcelain record is the main checkout and is skipped; the default branch and every
# checked-out branch get no branch line.
scan_lines() {
  local ref cur="${CUR_WT:-}" only="" line path="" branch="" locked=0 prunable=0 n=0 held b verdict
  case "${1:-}" in
    "") ;;
    branch:*) only="$1" ;;
    *) only="$(physical "$1")" ;;
  esac
  ref="$(default_ref)"
  held=$'\n'"${ref#origin/}"$'\n'
  emit() {
    if [[ -n "$branch" ]]; then held+="$branch"$'\n'; fi
    if ((n > 1)) && [[ -n "$path" && "$only" != branch:* ]] && { [[ -z "$only" ]] || [[ "$(physical "$path")" == "$only" ]]; }; then
      local verdict
      verdict="$(classify "$path" "$branch" "$locked" "$prunable" "$ref" "$cur")"
      printf '%s\t%s\t%s\t%s\n' "${verdict%%$'\t'*}" "$path" "${branch:--}" "${verdict#*$'\t'}"
    fi
  }
  while IFS= read -r line; do
    case "$line" in
      "worktree "*)
        n=$((n + 1))
        path="${line#worktree }" branch="" locked=0 prunable=0
        ;;
      "branch refs/heads/"*) branch="${line#branch refs/heads/}" ;;
      locked | "locked "*) locked=1 ;;
      prunable | "prunable "*) prunable=1 ;;
      "")
        emit
        path="" branch=""
        ;;
    esac
  done < <(agent_git worktree list --porcelain)
  emit
  if [[ -n "$only" && "$only" != branch:* ]]; then return 0; fi
  while IFS= read -r b; do
    b="${b#refs/heads/}"
    if [[ -z "$b" || "$held" == *$'\n'"$b"$'\n'* ]]; then continue; fi
    if [[ -n "$only" && "$only" != "branch:$b" ]]; then continue; fi
    verdict="$(classify_branch "$b" "$ref")"
    printf '%s\tbranch:%s\t%s\t%s\n' "${verdict%%$'\t'*}" "$b" "$b" "${verdict#*$'\t'}"
  done < <(agent_git for-each-ref --format="%(refname)" refs/heads/)
}

cmd_scan() {
  local repo="${1:-.}"
  cd "$repo" 2>/dev/null || die "no such directory: $repo"
  cd "$(main_repo_root)"
  if agent_git fetch -q --prune origin 2>/dev/null; then
    echo "FETCH=ok"
  else
    echo "FETCH=failed — states use the last fetched remote refs"
  fi
  echo "REPO=$(pwd)"
  echo "DEFAULT=$(default_ref)"
  scan_lines
}

cmd_remove() {
  (($# > 0)) || die "usage: cleanup.sh remove <path|branch:NAME>..."
  local p dir main state path branch reason found rc=0 want
  for p in "$@"; do
    dir="$(dirname "$p")"
    [[ -d "$p" ]] && dir="$p"
    case "$p" in branch:*) dir=. ;; esac
    main="$(cd "$dir" 2>/dev/null && main_repo_root)" || {
      info "skip $p: not inside a git repository"
      rc=1
      continue
    }
    found=0
    want="$p"
    case "$p" in branch:*) ;; *) want="$(physical "$p")" ;; esac # before the cd below: a relative $p is the caller's
    while IFS=$'\t' read -r state path branch reason; do
      found=1
      case "$state" in
        merged)
          if [[ "$path" == branch:* ]]; then
            agent_git -C "$main" branch -D "$branch" >/dev/null || die "git refused to delete branch $branch"
            info "deleted branch $branch"
            continue
          fi
          agent_git -C "$main" worktree remove "$path" || die "git refused to remove $path"
          info "removed worktree $path"
          if [[ "$branch" != "-" ]]; then
            agent_git -C "$main" branch -D "$branch" >/dev/null
            info "deleted branch $branch"
          fi
          ;;
        prunable)
          agent_git -C "$main" worktree prune
          info "pruned the record of $path"
          ;;
        *)
          info "skip $path: $state — $reason"
          rc=1
          ;;
      esac
    done < <(cd "$main" && scan_lines "$want")
    if ((found == 0)); then
      info "skip $p: not a linked worktree or a local branch of $main"
      rc=1
    fi
  done
  return "$rc"
}

cmd="${1:-}"
shift || true
case "$cmd" in
  scan) cmd_scan "$@" ;;
  remove) cmd_remove "$@" ;;
  *) die "usage: cleanup.sh <scan [repo]|remove <path|branch:NAME>...>" ;;
esac
