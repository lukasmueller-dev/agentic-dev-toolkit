# shellcheck shell=bash
#
# vibe-claude.sh — sourced by vibe-job.sh, vibe-review.sh and vibe-verify.sh; never executed.
# Exports the token from the token file and sets CLAUDE_FLAGS, the fixed `claude -p` flags of each job agent.

# Export the long-lived `claude setup-token` token if its file exists.
token="$HOME/.config/vibe/claude-token"
if [[ -f "$token" ]]; then
  CLAUDE_CODE_OAUTH_TOKEN="$(cat "$token")"
  export CLAUDE_CODE_OAUTH_TOKEN
fi
# shellcheck disable=SC2034  # read by the sourcing script
CLAUDE_FLAGS=(--permission-mode auto --permission-prompts none
  --settings "$(dirname "${BASH_SOURCE[0]}")/vibe-job-settings.json"
  --add-dir "${VIBE_JOB_DIR:?}"
  --output-format stream-json --verbose)
