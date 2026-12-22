#!/usr/bin/env bash
#
# vibe-fault.sh LOG — `vibe queue run` hook: the cause of a stopped Claude run from its stream-json LOG.
# `fault <text>`: refused (401, 403) or failed login, unknown CLI option or unavailable sandbox.
# `limit <epoch>`: the usage-limit reset, or now + 15 min for an API 5xx or a connection error after Claude's retries.
# For any other log, the script prints nothing.
set -euo pipefail

log="$1"
if [[ ! -f "$log" ]]; then exit 0; fi
# Match error text only in the last result event and the CLI's non-JSON lines, so an error quoted in tool output does not match.
res="$(grep '"type":"result"' "$log" | tail -n 1 || true)"
cli="$(grep -v '^{' "$log" || true)"
err="" text=""
if [[ -n "$res" ]]; then
  err="$(jq -r 'select(.is_error == true) | "\(.api_error_status // 0) \(.api_error_type // "-")"' <<<"$res" 2>/dev/null || true)"
fi
if [[ -n "$err" ]]; then
  text="$(jq -r '.result // "" | tostring | gsub("\\s+"; " ") | .[0:160]' <<<"$res" 2>/dev/null || true)"
fi

# first LINES ERE — the first line of LINES that matches ERE (any case), cut to 160 characters.
first() { grep -iE -m 1 "$2" <<<"$1" | cut -c 1-160 || true; }

# On 401 or 403, the API refused the login or token, for example a revoked token or a refused account.
if [[ "$err" == 401" "* || "$err" == 403" "* ]]; then
  echo "fault Claude login refused: $text"
# Else a result of type `authentication_error`, or with `/login` or `Failed to authenticate: ` in its text, is a failed login.
elif [[ "$err" == *" authentication_error" ]] ||
  [[ -n "$err" && ("$text" == *"/login"* || "$text" == "Failed to authenticate: "*) ]]; then
  echo "fault Claude login: $text"
elif line="$(first "$cli" '^error: unknown option')" && [[ -n "$line" ]]; then
  echo "fault Claude CLI: $line"
elif line="$(first "$cli"$'\n'"${err:+$text}" 'sandbox[a-z ]{0,30}(unavailable|not available)')" && [[ -n "$line" ]]; then
  echo "fault sandbox: $line"
elif [[ "$(grep -oE '"rate_limit_info":\{"status":"rejected"[^}]*' "$log" | tail -n 1 || true)" =~ \"resetsAt\":([0-9]+) ]]; then
  echo "limit ${BASH_REMATCH[1]}"
elif [[ "$err" == 5[0-9][0-9]" "* ]] ||
  [[ "$err" == "0 "* && -n "$(first "$text" 'connection error|unable to connect|ECONNRE(SET|FUSED)|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|socket hang up|fetch failed')" ]]; then
  # An API error with a connection text and no HTTP status means that the network or the API is down.
  echo "limit $(($(date +%s) + 900))"
fi
