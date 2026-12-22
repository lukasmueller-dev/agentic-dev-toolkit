#!/usr/bin/env bats
#
# claude/vibe-fault.sh — one log per pattern and a clean log; the token file reaches `claude` through each adapter;
# claude/vibe-preflight.sh warns before a login or token expires.
# The login and CLI-option lines are from a real `claude` run; the sandbox line is built from strings in the CLI binary.

load helper

FAULT="$REPO_ROOT/claude/vibe-fault.sh"

setup() {
  S="$BATS_TEST_TMPDIR"
  mkdir -p "$S/bin" "$S/job"
  git init -q "$S/wt"
  cat >"$S/bin/claude" <<EOF
#!/usr/bin/env bash
echo "\${CLAUDE_CODE_OAUTH_TOKEN-unset}" >>"$S/token.log"
EOF
  chmod +x "$S/bin/claude"
  PATH="$S/bin:$PATH"
  unset CLAUDE_CODE_OAUTH_TOKEN
  echo hi >"$S/prompt.md"
  INIT='{"type":"system","subtype":"init","session_id":"s-1","model":"claude-haiku-5-5"}'
}

# classify LINE... — vibe-fault.sh on a log of LINEs.
classify() {
  printf '%s\n' "$@" >"$S/log"
  run bash "$FAULT" "$S/log"
  [ "$status" -eq 0 ]
}

# preflight AUTH-JSON — vibe-preflight.sh with a `claude auth status` that prints AUTH-JSON.
preflight() {
  printf '#!/bin/sh\necho %q\n' "$1" >"$S/bin/claude"
  run bash "$REPO_ROOT/claude/vibe-preflight.sh"
  [ "$status" -eq 0 ]
}

# day_in SECONDS — the local date SECONDS from now, GNU or BSD date.
day_in() {
  local t=$(($(date +%s) + $1))
  date -d "@$t" +%F 2>/dev/null || date -r "$t" +%F
}

# adapters — run the three adapters against the stub `claude`.
adapters() {
  VIBE_JOB_DIR="$S/job" bash "$REPO_ROOT/claude/vibe-job.sh" "$S/wt" t sonnet "$S/prompt.md"
  VIBE_JOB_DIR="$S/job" bash "$REPO_ROOT/claude/vibe-review.sh" "$S/wt" t sonnet high main
  VIBE_JOB_DIR="$S/job" bash "$REPO_ROOT/claude/vibe-verify.sh" "$S/wt" t sonnet main app
}

@test "fault: a clean log, a done result and a missing log print nothing" {
  classify "$INIT" '{"type":"assistant","message":{"content":[{"type":"text","text":"ok"}]}}' \
    '{"type":"result","subtype":"success","is_error":false,"result":"done; run /login if asked","num_turns":3}'
  [ -z "$output" ]
  # an error quoted in tool output is not a CLI line, so it does not match
  classify "$INIT" '{"type":"user","message":{"content":[{"type":"tool_result","content":"error: unknown option --x\nsandbox is unavailable"}]}}'
  [ -z "$output" ]
  run bash "$FAULT" "$S/none"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "fault: an auth failure is a login fault" {
  classify "$INIT" \
    '{"type":"system","subtype":"api_retry","attempt":1,"max_retries":10,"error_status":401,"error":"authentication_failed"}' \
    '{"duration_api_ms":0,"terminal_reason":"api_error","is_error":true,"num_turns":1,"subtype":"success","api_error_status":401,"api_error_type":"authentication_error","result":"Failed to authenticate. API Error: 401 Invalid bearer token","type":"result"}'
  [ "$output" = "fault Claude login refused: Failed to authenticate. API Error: 401 Invalid bearer token" ]
  classify '{"type":"result","subtype":"success","is_error":true,"result":"Not logged in · Please run /login"}'
  [ "$output" = "fault Claude login: Not logged in · Please run /login" ]
}

@test "fault: an expired login that cannot refresh is a login fault" {
  classify "$INIT" \
    '{"type":"assistant","message":{"model":"<synthetic>","role":"assistant","content":[{"type":"text","text":"Failed to authenticate: OAuth session expired and could not be refreshed"}]},"error":"authentication_failed","is_api_error_message":true,"api_error_params":{"login_expired":true}}' \
    '{"duration_api_ms":0,"terminal_reason":"api_error","is_error":true,"num_turns":1,"subtype":"success","api_error_status":null,"result":"Failed to authenticate: OAuth session expired and could not be refreshed","type":"result"}'
  [ "$output" = "fault Claude login: Failed to authenticate: OAuth session expired and could not be refreshed" ]
}

@test "fault: a revoked token (403) is a login fault" {
  classify "$INIT" \
    '{"type":"assistant","message":{"model":"<synthetic>","role":"assistant","content":[{"type":"text","text":"Failed to authenticate: OAuth token revoked. Please log in again or contact your administrator."}]},"error":"authentication_failed","is_api_error_message":true,"api_error_status":403,"api_error":"token_revoked","api_error_type":"permission_error"}' \
    '{"duration_api_ms":0,"terminal_reason":"api_error","is_error":true,"num_turns":1,"subtype":"success","api_error_status":403,"api_error_type":"permission_error","api_error":"token_revoked","result":"Failed to authenticate: OAuth token revoked. Please log in again or contact your administrator.","type":"result"}'
  [ "$output" = "fault Claude login refused: Failed to authenticate: OAuth token revoked. Please log in again or contact your administrator." ]
}

@test "fault: a 403 for a refused account is a login refused fault" {
  classify "$INIT" \
    '{"type":"result","subtype":"success","is_error":true,"api_error_status":403,"api_error_type":"permission_error","result":"API Error: 403 This organization has been disabled."}'
  [ "$output" = "fault Claude login refused: API Error: 403 This organization has been disabled." ]
}

@test "fault: an unknown CLI option is a CLI fault" {
  classify "error: unknown option '--permission-prompts'"
  [ "$output" = "fault Claude CLI: error: unknown option '--permission-prompts'" ]
}

@test "fault: an unavailable sandbox is a sandbox fault" {
  classify "$INIT" "Error: sandbox required but unavailable: bwrap: setting up uid map: Permission denied"
  [ "$output" = "fault sandbox: Error: sandbox required but unavailable: bwrap: setting up uid map: Permission denied" ]
}

@test "fault: an API 5xx after the retries is a limit 15 minutes away" {
  local now
  now="$(date +%s)"
  classify "$INIT" '{"type":"result","subtype":"success","is_error":true,"api_error_status":529,"api_error_type":"overloaded_error","terminal_reason":"api_error","result":"API Error: 529 Overloaded"}'
  [[ "$output" =~ ^limit\ ([0-9]+)$ ]] || false
  ((BASH_REMATCH[1] >= now + 900 && BASH_REMATCH[1] <= now + 960)) || false
  # for a 500 followed by a successful retry, the script prints nothing
  classify '{"type":"system","subtype":"api_retry","attempt":1,"error_status":500}' '{"type":"result","is_error":false,"result":"done"}'
  [ -z "$output" ]
}

@test "fault: a usage limit is a limit at its reset" {
  classify "$INIT" \
    '{"type":"rate_limit_event","rate_limit_info":{"status":"rejected","resetsAt":1793269800,"rateLimitType":"five_hour"}}' \
    '{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"result":"You have hit your limit"}'
  [ "$output" = "limit 1793269800" ]
  # an allowed window is no limit
  classify '{"type":"rate_limit_event","rate_limit_info":{"unifiedWindows":{"five_hour":{"utilization":0.46,"resetsAt":1793269800,"status":"allowed"}}}}'
  [ -z "$output" ]
}

@test "token: each adapter exports the token file, and nothing without it" {
  adapters
  [ "$(sort -u "$S/token.log")" = unset ]
  rm "$S/token.log"
  mkdir -p "$HOME/.config/vibe"
  echo sk-ant-oat01-test >"$HOME/.config/vibe/claude-token"
  adapters
  [ "$(grep -c '' "$S/token.log")" = 3 ]
  [ "$(sort -u "$S/token.log")" = sk-ant-oat01-test ]
}

@test "token: Read and sandboxed reads of the token file in HOME are denied" {
  local r='Read(~/.config/vibe/claude-token)' f='{"mode": "deny", "path": "~/.config/vibe/claude-token"}'
  jq -es --arg r "$r" --argjson f "$f" \
    'all(.[]; (.permissions.deny | index($r)) and (.sandbox.credentials.files | index($f)))' \
    "$REPO_ROOT/claude/settings.json" "$REPO_ROOT/claude/vibe-job-settings.json"
}

@test "token: sandboxed commands of a job, review or verify agent do not see the token variable" {
  jq -e '.sandbox.credentials.envVars | index({name: "CLAUDE_CODE_OAUTH_TOKEN", mode: "deny"})' \
    "$REPO_ROOT/claude/vibe-job-settings.json"
}

@test "preflight: a login that expires within 7 days warns; an expired one with no token file is a fault only" {
  local d=86400
  preflight "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in $((2 * d)))\"}"
  [ "$output" = "warn Claude login: expires $(day_in $((2 * d))); run claude /login" ]
  preflight "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in $((6 * d)))\"}"
  [ "$output" = "warn Claude login: expires $(day_in $((6 * d))); run claude /login" ]
  preflight "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in $((8 * d)))\"}"
  [ -z "$output" ]
  preflight '{"loggedIn":true,"loginExpiresAt":null}'
  [ -z "$output" ]
  preflight "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in -60)\"}"
  [ "$output" = "fault Claude login: expired or missing; run claude /login" ]
}

@test "preflight: a token file older than 335 days warns; with a token file the login only warns" {
  local f="$HOME/.config/vibe/claude-token" d=86400 t
  mkdir -p "${f%/*}" && echo tok >"$f"
  preflight '{"loggedIn":false}'
  [ -z "$output" ]
  preflight "{\"loggedIn\":true,\"loginExpiresAt\":\"$(iso_in $((2 * d)))\"}"
  [ "$output" = "warn Claude login: expires $(day_in $((2 * d))); run claude /login" ]
  t=$(($(date +%s) - 340 * d))
  touch -t "$(date -d "@$t" +%Y%m%d%H%M 2>/dev/null || date -r "$t" +%Y%m%d%H%M)" "$f"
  preflight '{"loggedIn":false}'
  [ "$output" = "warn Claude token: expires about $(day_in $((25 * d))); run claude setup-token" ]
  : >"$f"
  preflight '{"loggedIn":false}'
  [ "$output" = "fault Claude token: $f is empty" ]
}

@test "fault: an API error with no status and a connection text is a limit 15 minutes away; another one is no cause" {
  local now
  now="$(date +%s)"
  classify "$INIT" '{"type":"result","subtype":"success","is_error":true,"result":"API Error: Connection error."}'
  [[ "$output" =~ ^limit\ ([0-9]+)$ ]] || false
  ((BASH_REMATCH[1] >= now + 900 && BASH_REMATCH[1] <= now + 960)) || false
  classify '{"type":"result","is_error":true,"result":"Unable to connect to API. Check your internet connection"}'
  [[ "$output" == "limit "* ]] || false
  classify '{"type":"result","subtype":"error_max_turns","is_error":true,"result":"Reached max turns"}'
  [ -z "$output" ]
  classify '{"type":"result","is_error":true,"api_error_status":400,"result":"API Error: 400 connection error in the request"}'
  [ -z "$output" ]
}
