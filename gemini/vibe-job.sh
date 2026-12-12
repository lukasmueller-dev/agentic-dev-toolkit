#!/usr/bin/env bash
#
# vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION] — `vibe queue run` hook: one headless agy
# (Antigravity CLI) session in WORKTREE, prompt from the file PROMPT; SESSION resumes that conversation.
# agy has no flag for NAME or for a turn limit. Nothing answers a permission prompt: a command runs in
# the agy sandbox, with no network; writes reach WORKTREE (not its .git file), its git dirs (not their config,
# hooks, worktrees/, commondir or gitdir file) and $VIBE_JOB_DIR only; each folder in $VIBE_JOB_READ (`:`-joined)
# is read-only, but WORKTREE and $VIBE_JOB_DIR stay writable inside one. agy may call the W&B read tools,
# by name: an MCP call leaves the sandbox, so a write tool (a report) stays refused. The script starts agy
# without WANDB_API_KEY; `./install.sh gemini` adds the server.
# Traps: gemini/README.md.
set -euo pipefail

dir="$1" model="${3:-}" prompt="$4" effort="${5:-}" session="${6:-}"

cd "$dir"
# A worktree with a submodule gets no run (gemini/README.md).
subs="$(git ls-files -s | awk '/^160000 /')"
if [[ -n "$subs" ]]; then
  echo "vibe-job.sh: $PWD has a submodule, no run: see gemini/README.md" >&2
  exit 1
fi
common="$(cd -P "$(git rev-parse --git-common-dir)" && pwd)"
gitdir="$(cd -P "$(git rev-parse --git-dir)" && pwd)"
mkdir -p "$common/hooks" # agy drops a deny rule whose path is missing
# accept-edits + proceed-in-sandbox: the pair that runs a command with no prompt and still fences the file tools.
# The longer path wins: the own gitdir is writable inside the denied worktrees/. Not for a file tool:
# any deny over a path wins, so a read folder that holds WORKTREE or $VIBE_JOB_DIR gets no deny.
settings="$(jq -nc --arg w "${VIBE_JOB_DIR:?}" --arg r "${VIBE_JOB_READ:-}" --arg t "$(pwd -P)" \
  --arg c "$common" --arg g "$gitdir" '
  ($r | split(":") | map(select(. != ""))) as $ro
  | ["query_wandb_tool", "probe_project_tool", "get_run_history_tool", "compare_runs_tool", "diagnose_run_tool",
      "summarize_evaluation_tool", "list_entities_tool", "infer_trace_schema_tool", "query_weave_traces_tool",
      "count_weave_traces_tool", "resolve_trace_roots_tool", "list_artifact_versions_tool", "get_artifact_details_tool",
      "compare_artifact_versions_tool", "list_registries_tool", "list_registry_collections_tool"]
    | map("mcp(wandb/\(.))") as $wb
  | {toolPermission: "proceed-in-sandbox", permissions: {
      allow: (["write_file(\($w))", "write_file(\($c))", "write_file(\($g))"] + ($ro | map("read_file(\(.))")) + $wb),
      deny: (["write_file(\($t)/.git)"]
        + (["config", "config.worktree", "hooks", "worktrees"] | map("write_file(\($c)/\(.))"))
        + (["commondir", "gitdir", "config.worktree"] | map("write_file(\($g)/\(.))"))
        + ($ro | map(select(. as $p | [$t, $w] | any(startswith($p + "/")) | not) | "write_file(\(.))"))
        + ["command(sudo)", "command(gh pr merge)", "command(gh pr ready)", "command(runpodctl)", "command(vastai)"])}}')"
args=(--mode accept-edits --sandbox --settings "$settings"
  --input-format stream-json --output-format stream-json)
if [[ -n "$model" ]]; then args+=(--model "$model"); fi
if [[ -n "$effort" ]]; then args+=(--effort "$effort"); fi
if [[ -n "$session" ]]; then args+=(--conversation "$session"); fi

# user — stdin as one stream-json user message.
user() { jq -Rsc '{event: "user", message: {content: .}}'; }
# A sandboxed command sees the environment of agy. The W&B key is in mcp_config.json, so agy starts without it.
exec env -u WANDB_API_KEY agy "${args[@]}" < <(user <"$prompt")
