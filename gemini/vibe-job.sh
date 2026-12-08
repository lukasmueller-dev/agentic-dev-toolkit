#!/usr/bin/env bash
#
# vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION] — `vibe queue run` hook: one headless agy
# (Antigravity CLI) session in WORKTREE, prompt from the file PROMPT; SESSION resumes that conversation.
# agy has no flag for NAME or for a turn limit. Nothing answers a permission prompt: a command runs in
# the agy sandbox, with no network; writes reach WORKTREE and $VIBE_JOB_DIR only; each folder in
# $VIBE_JOB_READ (`:`-joined) is read-only. A FIFO at $VIBE_STEER: each NUL-ended text in it is one more user message.
# Trap: a turn stops with exit 0 at the first action outside that fence → read `denied_actions` in its result row.
# Trap: the agy sandbox keeps /tmp writable → under /tmp only a $VIBE_JOB_READ folder is fenced.
# Trap: the runner's unsandboxed git runs a command of the agent → the agent rewrote WORKTREE/.git; keep its deny rule.
# shortcut: the sandbox hides the main `.git` of a linked worktree, so git fails there; allow it once a queue job
# must commit, and then deny its config, hooks and commondir.
set -euo pipefail

dir="$1" model="${3:-}" prompt="$4" effort="${5:-}" session="${6:-}"
fifo="${VIBE_STEER:-}"

cd "$dir"
# A worktree with a submodule gets no run (gemini/README.md).
subs="$(git ls-files -s | awk '/^160000 /')"
if [[ -n "$subs" ]]; then
  echo "vibe-job.sh: $PWD has a submodule, no run: see gemini/README.md" >&2
  exit 1
fi
# accept-edits + proceed-in-sandbox: the pair that runs a command with no prompt and still fences the file tools.
settings="$(jq -nc --arg w "${VIBE_JOB_DIR:?}" --arg r "${VIBE_JOB_READ:-}" --arg g "$(pwd -P)/.git" '
  ($r | split(":") | map(select(. != ""))) as $ro
  | {toolPermission: "proceed-in-sandbox", permissions: {
      allow: (["write_file(\($w))"] + ($ro | map("read_file(\(.))"))),
      deny: (["write_file(\($g))"] + ($ro | map("write_file(\(.))"))
        + ["command(sudo)", "command(gh pr merge)", "command(gh pr ready)", "command(runpodctl)", "command(vastai)"])}}')"
args=(--mode accept-edits --sandbox --settings "$settings"
  --input-format stream-json --output-format stream-json)
if [[ -n "$model" ]]; then args+=(--model "$model"); fi
if [[ -n "$effort" ]]; then args+=(--effort "$effort"); fi
if [[ -n "$session" ]]; then args+=(--conversation "$session"); fi

# user — stdin as one stream-json user message.
user() { jq -Rsc '{event: "user", message: {content: .}}'; }
if [[ ! -p "$fifo" ]]; then exec agy "${args[@]}" < <(user <"$prompt"); fi

# The prompt, then each text from the FIFO. An empty text ends the input: each result event writes one,
# and so does the end of the output. agy runs a text that came before it as one more turn.
# shortcut: without timeout(1) a stop TERMs this shell, not agy; trap TERM once a runner lacks timeout(1).
exec 3<>"$fifo"
{
  user <"$prompt"
  while IFS= read -r -d '' t <&3 && [[ -n "$t" ]]; do printf '%s' "$t" | user; done
  rm -f "$fifo"
} | agy "${args[@]}" 3<&- | {
  while IFS= read -r l || [[ -n "$l" ]]; do
    printf '%s\n' "$l"
    if [[ "$l" == *'"event":"result"'* ]]; then printf '\0' >&3; fi
  done
  printf '\0' >&3
}
