#!/usr/bin/env bash
#
# vibe-review.sh WORKTREE NAME MODEL LEVEL BASE [STEP] — `vibe queue run` hook: one headless, read-only
# Claude review of origin/BASE...HEAD in WORKTREE. STEP: `code` (default) runs `/code-review`; `unslop` checks the
# prose the diff adds, and JOB_DIR/pr.md. Prints one JSON result; the findings are in `.structured_output.findings`.
# Nothing answers a permission prompt; the job settings keep it sandboxed.
# A bare `/code-review` prompt runs as a local command: no model turn, no structured output.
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

dir="$1" name="$2" model="${3:-sonnet}" level="${4:-high}" base="$5" step="${6:-code}"
job="${VIBE_JOB_DIR:?}"
here="$(script_dir)"
schema='{"type":"object","required":["findings"],"properties":{"findings":{"type":"array","items":{"type":"object","required":["file","summary","failure_scenario"],"properties":{"file":{"type":"string"},"line":{"type":"integer"},"summary":{"type":"string"},"failure_scenario":{"type":"string"}}}}}}'
system="Return the verified findings only through the structured output: one entry per finding, most severe first, with file, line, a one-sentence summary and a concrete failure_scenario. Return an empty findings list when there are none."
if [[ "$step" == unslop ]]; then
  skill="$HOME/.claude/skills/unslop/SKILL.md"
  # A missing skill fails the round; the reviewer would else report no finding.
  if [[ ! -f "$skill" ]]; then
    echo "vibe-review.sh: no $skill" >&2
    exit 1
  fi
  system+=" Scope: only the prose lines that origin/$base...HEAD adds (*.md files, code comments, docstrings) and the lines of $job/pr.md. A line the diff leaves unchanged is out of scope. The repo's writing rules win over unslop: report no label line (unslop rule 16), no table row and no 'symptom → fix' trap (unslop rule 33). Change no file."
  # A Read, not the Skill tool: the skill sets disable-model-invocation. No --add-dir: it would let sandboxed Bash write the live skill.
  prompt="Apply the unslop skill to the prose that origin/$base...HEAD adds and to $job/pr.md. Read $skill first; the Skill tool refuses it. Then return the findings through the structured output."
else
  prompt="Run /code-review $level origin/$base...HEAD. Then return its findings through the structured output."
fi

# The token of `claude setup-token`, when present: it outlives the claude.ai login.
token="$HOME/.config/vibe/claude-token"
if [[ -f "$token" ]]; then
  CLAUDE_CODE_OAUTH_TOKEN="$(cat "$token")"
  export CLAUDE_CODE_OAUTH_TOKEN
fi
cd "$dir"
exec claude -p --model "$model" --name "$name" \
  --disallowedTools Edit,Write,NotebookEdit \
  --permission-mode auto --permission-prompts none \
  --settings "$here/vibe-job-settings.json" \
  --add-dir "$job" \
  --append-system-prompt "$system" \
  --output-format stream-json --verbose --json-schema "$schema" <<<"$prompt"
