#!/usr/bin/env bash
#
# vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION] — `vibe queue run` hook: one headless agy
# (Antigravity CLI) session in WORKTREE, prompt from the file PROMPT; SESSION resumes that conversation.
# agy has no flag for NAME or for a turn limit. Nothing answers a permission prompt: a command runs in
# the agy sandbox, with no network; writes reach WORKTREE and $VIBE_JOB_DIR only; each folder in
# $VIBE_JOB_READ (`:`-joined) is read-only.
# Trap: a turn stops with exit 0 at the first action outside that fence → read `denied_actions` in its result row.
# Trap: the agy sandbox keeps /tmp writable → under /tmp only a $VIBE_JOB_READ folder is fenced.
# shortcut: the sandbox hides the main `.git` of a linked worktree, so git fails there; allow it once a queue job must commit.
set -euo pipefail

dir="$1" model="${3:-}" prompt="$4" effort="${5:-}" session="${6:-}"

cd "$dir"
# accept-edits + proceed-in-sandbox: the pair that runs a command with no prompt and still fences the file tools.
settings="$(jq -nc --arg w "${VIBE_JOB_DIR:?}" --arg r "${VIBE_JOB_READ:-}" '
  ($r | split(":") | map(select(. != ""))) as $ro
  | {toolPermission: "proceed-in-sandbox", permissions: {
      allow: (["write_file(\($w))"] + ($ro | map("read_file(\(.))"))),
      deny: (($ro | map("write_file(\(.))"))
        + ["command(sudo)", "command(gh pr merge)", "command(gh pr ready)", "command(runpodctl)", "command(vastai)"])}}')"
args=(--mode accept-edits --sandbox --settings "$settings"
  --input-format stream-json --output-format stream-json)
if [[ -n "$model" ]]; then args+=(--model "$model"); fi
if [[ -n "$effort" ]]; then args+=(--effort "$effort"); fi
if [[ -n "$session" ]]; then args+=(--conversation "$session"); fi

# user — stdin as one stream-json user message.
user() { jq -Rsc '{event: "user", message: {content: .}}'; }
exec agy "${args[@]}" < <(user <"$prompt")
