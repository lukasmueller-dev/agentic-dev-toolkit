#!/usr/bin/env bash
#
# vibe-preflight.sh — `vibe queue run` hook before a start: prints `fault <text>` when Claude has no usable login, else nothing.
# Token file: it is not empty. No token file: `claude auth status` shows a login that has not expired.
set -euo pipefail

token="$HOME/.config/vibe/claude-token"
if [[ -f "$token" ]]; then
  if [[ ! -s "$token" ]]; then echo "fault Claude token: $token is empty"; fi
  exit 0
fi
st="$(env -u CLAUDE_CODE_OAUTH_TOKEN claude auth status </dev/null 2>/dev/null || true)"
# A login with no loginExpiresAt (an API key) does not expire.
if ! jq -e '.loggedIn == true and (.loginExpiresAt == null or (.loginExpiresAt | sub("\\.[0-9]+"; "") | fromdateiso8601) > now)' \
  <<<"$st" >/dev/null 2>&1; then
  echo "fault Claude login: expired or missing; run claude /login"
fi
