#!/usr/bin/env bash
#
# vibe-preflight.sh — `vibe queue run` hook before a start: prints `fault <text>` when Claude has no usable login,
# and `warn <text>` for a login that expires in under 3 days or a token that expires in under 30 days.
# Prints nothing when there is no fault and no warning.
# A token file must not be empty. With no token file, `claude auth status` must show an unexpired login.
set -euo pipefail

token="$HOME/.config/vibe/claude-token"
now="$(date +%s)"
day=86400

# day_of EPOCH — its date, GNU or BSD date.
day_of() { date -d "@$1" +%F 2>/dev/null || date -r "$1" +%F; }

st="$(env -u CLAUDE_CODE_OAUTH_TOKEN claude auth status </dev/null 2>/dev/null || true)"
# The login's expiry in epoch seconds: empty with no login, 0 for a login that does not expire (an API key).
exp="$(jq -r 'if .loggedIn != true then "" elif .loginExpiresAt == null then 0
  else .loginExpiresAt | sub("\\.[0-9]+"; "") | fromdateiso8601 end' <<<"$st" 2>/dev/null || true)"
if [[ ! "$exp" =~ ^[0-9]+$ ]]; then exp=""; fi

if [[ -f "$token" ]]; then
  if [[ ! -s "$token" ]]; then echo "fault Claude token: $token is empty"; fi
  # The CLI shows no token date, so use the file's date plus one year.
  t=$(($(stat -c %Y "$token" 2>/dev/null || stat -f %m "$token") + 365 * day))
  if ((t - now < 30 * day)); then echo "warn Claude token: expires about $(day_of "$t"); run claude setup-token"; fi
elif [[ -z "$exp" ]] || ((exp != 0 && exp <= now)); then
  echo "fault Claude login: expired or missing; run claude /login"
  exit 0
fi
# Remote Control needs the login, also with a token file.
if [[ -n "$exp" ]] && ((exp != 0 && exp - now < 3 * day)); then
  echo "warn Claude login: expires $(day_of "$exp"); run claude /login"
fi
