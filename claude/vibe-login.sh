#!/usr/bin/env bash
#
# vibe-login.sh — `vibe queue settings` hook: the Claude login of a queue job as one JSON line
# {loggedIn, method, email, org, plan, expires}, from `claude auth status` with the job's token environment.
# method is `token` (the token file) or `login`. A field the CLI does not report is null.
# The script prints nothing if claude or jq is missing. The script never prints the token.
set -euo pipefail

token="$HOME/.config/vibe/claude-token"
if ! command -v claude >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then exit 0; fi

# Use the token from the token file if it exists, else the stored login, as claude/vibe-claude.sh does.
unset CLAUDE_CODE_OAUTH_TOKEN
method=login exp=""
if [[ -f "$token" ]]; then
  method=token
  CLAUDE_CODE_OAUTH_TOKEN="$(cat "$token")"
  export CLAUDE_CODE_OAUTH_TOKEN
  # The CLI shows no token date, so expires is the file date plus one year, as in vibe-preflight.sh.
  t=$(($(stat -c %Y "$token" 2>/dev/null || stat -f %m "$token") + 365 * 86400))
  exp="$(date -u -d "@$t" +%FT%TZ 2>/dev/null || date -u -r "$t" +%FT%TZ)"
fi

st="$(claude auth status --json </dev/null 2>/dev/null || true)"
jq -c --arg m "$method" --arg e "$exp" '{loggedIn: (.loggedIn == true), method: $m, email: (.email // null),
  org: (.orgName // null), plan: (.subscriptionType // null),
  expires: (.loginExpiresAt // (if $e == "" then null else $e end))}' <<<"$st" 2>/dev/null || true
