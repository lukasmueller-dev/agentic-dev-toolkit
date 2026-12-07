#!/usr/bin/env bash
#
# sweep.sh [<repo>...] — the fill-queue planner's input, per repo in rank
# order: goal, open questions, open roadmap items, handoff next actions, open PRs. Read-only.
# A worktree whose branch has a job in the vibe queue is marked QUEUED.
# Goal and roadmap come from origin's default branch after a fetch, not from
# the checkout, so items a merged PR deleted do not come back.
#
# Repos: the arguments, else one per line in
# ${XDG_CONFIG_HOME:-~/.config}/vibe/repos (# comments, highest rank
# first). A name without a slash resolves under VIBE_ROOT (default: the
# directory that holds the toolkit checkout).
set -euo pipefail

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
LIB_PROG=fill-queue
# shellcheck disable=SC1091  # path only exists at runtime, resolved above
. "$SKILL_DIR/../_lib/lib.sh"

ROOT="${VIBE_ROOT:-$(dirname "$TOOLKIT_HOME")}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/vibe/repos"
QDIR="${XDG_STATE_HOME:-$HOME/.local/state}/vibe/queue"

# queued — " <repo name>#<branch>" per job in the queue that has not ended.
queued() {
  local d st
  for d in "$QDIR"/*/; do
    [[ -f "$d/job" ]] || continue
    st="$(head -n 1 "$d/status" 2>/dev/null || true)"
    case "$st" in "" | queued | staged | running | gpu) ;; *) continue ;; esac
    printf ' %s#%s' "$(basename "$(sed -n 's/^repo=//p' "$d/job")")" "$(sed -n 's/^branch=//p' "$d/job")"
  done
}
QUEUED="$(queued) "

# roadmap FILE — headings and open items, an item joined to one line.
roadmap() {
  awk '
    function flush() { if (item != "") print item; item = "" }
    /^#/ { flush(); print "  " $0; next }
    /^[[:space:]]*- \[ \]/ { flush(); t = $0; sub(/^[[:space:]]*/, "", t); item = "  L" NR ": " t; next }
    item != "" && /^[[:space:]]+[^[:space:]]/ { t = $0; sub(/^[[:space:]]+/, "", t); item = item " " t; next }
    { flush() }
    END { flush() }' "$1"
}

# at_origin DIR REF NAME — NAME as REF holds it into $TMP/NAME, or the
# checkout's copy when REF is empty; false when there is none.
at_origin() {
  rm -f "$TMP/$3"
  if [[ -n "$2" ]]; then
    git -C "$1" show "$2:$3" >"$TMP/$3" 2>/dev/null || return 1
  else
    cp "$1/$3" "$TMP/$3" 2>/dev/null || return 1
  fi
}

sweep_repo() {
  local rank="$1" repo="$2" dir line wt="" br="" ref
  case "$repo" in */*) dir="$repo" ;; *) dir="$ROOT/$repo" ;; esac
  echo "# $rank. $(basename "$dir")  ($dir)"
  if ! git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
    echo "  not a git repo — skipped"
    return 0
  fi
  ref=""
  if git -C "$dir" remote get-url origin >/dev/null 2>&1; then
    git -C "$dir" fetch -q origin 2>/dev/null || echo "  fetch failed — run sweep.sh outside the sandbox"
    ref="$(git -C "$dir" symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null || echo origin/main)"
    git -C "$dir" rev-parse -q --verify "$ref" >/dev/null || ref=""
  fi
  echo "  read from: ${ref:-the checkout (no origin)}"
  if at_origin "$dir" "$ref" PROJECT_STATUS.md; then
    echo "## goal"
    md_section "$TMP/PROJECT_STATUS.md" Goal "    "
    echo "## open questions"
    md_section "$TMP/PROJECT_STATUS.md" "Open questions" "    "
  fi
  echo "## roadmap"
  if at_origin "$dir" "$ref" PROJECT_ROADMAP.md; then roadmap "$TMP/PROJECT_ROADMAP.md"; else echo "  no PROJECT_ROADMAP.md"; fi
  echo "## handoffs"
  while IFS= read -r line; do
    case "$line" in
      "worktree "*) wt="${line#worktree }" br="" ;;
      "branch "*) br="${line#branch refs/heads/}" ;;
      "")
        if [[ -n "$wt" && -f "$wt/HANDOFF.md" ]]; then
          echo "  $wt [${br:-detached}]$([[ -z "$(git -C "$wt" status --porcelain 2>/dev/null)" ]] || echo ' DIRTY')$([[ "$QUEUED" != *" $(basename "$dir")#$br "* ]] || echo ' QUEUED')"
          echo "   next action:"
          md_section "$wt/HANDOFF.md" "Next action" "    "
          echo "   blockers:"
          md_section "$wt/HANDOFF.md" Blockers "    "
        fi
        wt=""
        ;;
    esac
  done < <(git -C "$dir" worktree list --porcelain && echo)
  echo "## open PRs"
  if command -v gh >/dev/null 2>&1; then
    (cd "$dir" && gh pr list --state open --json headRefName,isDraft,title,url \
      -q '.[] | "  \(.headRefName)\t\(if .isDraft then "draft" else "ready" end)\t\(.title)\t\(.url)"') 2>/dev/null ||
      echo "  gh failed — run sweep.sh outside the sandbox"
  else
    echo "  no gh"
  fi
  echo
}

repos=()
if (($#)); then
  repos=("$@")
elif [[ -f "$CONF" ]]; then
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%%#*}"
    line="$(echo "$line" | tr -d '[:space:]')"
    [[ -z "$line" ]] || repos+=("$line")
  done <"$CONF"
fi
((${#repos[@]})) || die "no repos — pass them, or list them in $CONF (highest rank first)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
n=0
for r in "${repos[@]}"; do
  n=$((n + 1))
  sweep_repo "$n" "$r"
done
