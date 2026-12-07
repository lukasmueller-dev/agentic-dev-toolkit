#!/usr/bin/env bash
#
# vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION] [MAX_TURNS] — one headless Antigravity CLI
# (agy) session in WORKTREE, prompt from the file PROMPT; SESSION resumes that conversation.
# agy takes no session name and no turn cap: NAME and MAX_TURNS are unused.
# The agent runs in agy's sandbox: it writes only in WORKTREE, its git dir and $VIBE_JOB_DIR; no network in a command.
# Denied: the git config, hooks, .git file and commondir, which can run code outside the sandbox. Not checked with the real agy.
# $VIBE_JOB_READ: colon-separated dirs the sandbox also shows, read-only (a tool on the PATH).
# A FIFO at $VIBE_STEER: each NUL-ended text in it is one more user message.
# Trap: the agent writes outside the sandbox → --dangerously-skip-permissions lets a command leave it; never add it.
set -euo pipefail

dir="$1" model="${3:-}" prompt="$4" effort="${5:-}" session="${6:-}"
# A queue job names a Claude model by default: it takes the Gemini default here.
case "$model" in
  "" | sonnet | opus)
    model=gemini-4-neon-high
    # The suffix sets an effort: agy refuses it with another --effort, so EFFORT takes the base name.
    if [[ -n "$effort" ]]; then model=gemini-4-neon; fi
    ;;
esac
fifo="${VIBE_STEER:-}"
agy="$(command -v agy || echo "$HOME/.local/bin/agy")"

cd "$dir"
git_dir="$(git rev-parse --path-format=absolute --git-common-dir)"
# No --print: it takes the next word as its prompt. No --add-dir: the agent's shell then starts in the
# first workspace folder by name, not in WORKTREE; a write_file rule mounts a folder read-write too.
allow=("write_file(${VIBE_JOB_DIR:?})" "write_file($git_dir)")
deny=("$git_dir/config" "$git_dir/hooks")
# A linked worktree: .git and commondir say which config the runner's git reads. In a main checkout .git is the git dir.
if [[ -f .git ]]; then deny+=("$(git rev-parse --show-toplevel)/.git" "$(git rev-parse --absolute-git-dir)/commondir"); fi
IFS=: read -r -a read_dirs <<<"${VIBE_JOB_READ:-}"
for d in ${read_dirs[@]+"${read_dirs[@]}"}; do # bash 3.2: a bare empty array is unbound
  if [[ -n "$d" ]]; then allow+=("read_file($d)"); fi
done
args=(--sandbox --model "$model" --input-format stream-json --output-format stream-json
  --settings "$(jq -cn --arg deny "$(printf 'write_file(%s)\n' "${deny[@]}")" \
    '{permissions: {allow: $ARGS.positional, deny: ($deny | split("\n"))}}' --args "${allow[@]}")")
if [[ -n "$effort" ]]; then args+=(--effort "$effort"); fi
if [[ -n "$session" ]]; then args+=(--conversation "$session"); fi

# user — stdin as one stream-json user event.
user() { jq -Rsc '{event: "user", message: {content: .}}'; }

if [[ ! -p "$fifo" ]]; then
  msg="$(user <"$prompt")"
  exec "$agy" "${args[@]}" <<<"$msg" # exec: a stop TERMs agy, also without timeout(1)
fi

# The prompt, then each text from the FIFO. An empty text ends the input: each result event writes one,
# and so does the end of the output.
# shortcut: without timeout(1) a stop TERMs this shell, not agy; trap TERM once a runner lacks timeout(1).
exec 3<>"$fifo"
{
  user <"$prompt"
  while IFS= read -r -d '' t <&3 && [[ -n "$t" ]]; do printf '%s' "$t" | user; done
  rm -f "$fifo"
} | "$agy" "${args[@]}" 3<&- | {
  while IFS= read -r l || [[ -n "$l" ]]; do
    printf '%s\n' "$l"
    if [[ "$l" == '{"event":"result"'* ]]; then printf '\0' >&3; fi
  done
  printf '\0' >&3
}
