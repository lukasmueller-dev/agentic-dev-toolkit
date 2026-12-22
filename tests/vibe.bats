#!/usr/bin/env bats
#
# bin/vibe — queue settings and the unknown command, in throwaway repos with a bare origin.

load helper

VIBE="$REPO_ROOT/bin/vibe"

setup() {
  git_env
  # Never the real toolkit checkout; tests that want one set their own.
  export VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
  export VIBE_ROOT="$BATS_TEST_TMPDIR"
  # The stub `claude` prints $S/auth.json for `auth status` if the file exists, and it logs the token variable to $S/token.log.
  S="$BATS_TEST_TMPDIR"
  mkdir -p "$S/bin"
  cat >"$S/bin/claude" <<EOF
#!/usr/bin/env bash
echo "\${CLAUDE_CODE_OAUTH_TOKEN-unset}" >>"$S/token.log"
[ "\$*" = "auth status --json" ] && cat "$S/auth.json" 2>/dev/null
exit 0
EOF
  chmod +x "$S/bin/claude"
  PATH="$S/bin:$PATH"
  unset CLAUDE_CODE_OAUTH_TOKEN
}

# make_kit — a fake toolkit checkout with one tracked file, install.sh.
make_kit() {
  local t
  t="$(make_repo kit)"
  echo "#!/bin/sh" >"$t/install.sh"
  git -C "$t" add install.sh
  git -C "$t" commit -q -m "installer"
  git -C "$t" push -q origin main
  printf '%s' "$t"
}

@test "an unknown command, or none, prints one line that lists the commands" {
  run "$VIBE" jobs --all
  [ "$status" -ne 0 ]
  [[ "$output" == *"unknown command 'jobs'"*"vibe queue|job|server-remove" ]] || false
  [ "${#lines[@]}" -eq 1 ]
  run "$VIBE"
  [ "$status" -ne 0 ]
  [[ "$output" == "vibe: unknown command ''"*"vibe queue|job|server-remove" ]] || false
}

@test "--help stops with the usage line of its own command" {
  local c
  mkdir -p "$HOME/.config/vibe"
  echo server >"$HOME/.config/vibe/role"
  for c in "queue add:[--now] <dir>..." "queue run:--<agent> [--drain], e.g. --claude" "job due:[--dry]" "job run:<repo> <job>"; do
    # shellcheck disable=SC2086  # split the subcommand words
    run "$VIBE" ${c%%:*} --help
    [ "$status" -eq 1 ]
    [ "$output" = "vibe: usage: vibe ${c%%:*} ${c#*:}" ]
  done
}

@test "queue settings: JSON with the toolkit commit, its state lines, each claude-rc@ server, the conf dir with ~" {
  local t d="$HOME/.config/systemd/user"
  t="$(make_kit)"
  mkdir -p "$HOME/.config/vibe" "$d/default.target.wants"
  echo server >"$HOME/.config/vibe/role"
  touch "$d/claude-rc@box.service" "$d/default.target.wants/claude-rc@kit.service"
  echo dirty >>"$t/install.sh"
  VIBE_TOOLKIT="$t" run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  jq -e --arg c "$(git -C "$t" rev-parse --short HEAD)" --arg l "toolkit checkout $t has uncommitted changes" \
    '. == {commit: $c, toolkit: [$l], servers: ["box", "kit"], conf: "~/.config/vibe", login: null}' <<<"$output"
}

@test "queue settings: login from the stored login with method, email, org, plan and expiry; an unreported field is null" {
  echo '{"loggedIn":true,"authMethod":"claude.ai","email":"a@b.c","orgName":"Org","subscriptionType":"max","loginExpiresAt":"2027-01-02T03:04:05.000Z"}' >"$S/auth.json"
  run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  jq -e '.login == {loggedIn: true, method: "login", email: "a@b.c", org: "Org", plan: "max", expires: "2027-01-02T03:04:05.000Z"}' <<<"$output"
  [ "$(cat "$S/token.log")" = unset ]
  echo '{"loggedIn":false,"authMethod":"none","loginExpiresAt":null}' >"$S/auth.json"
  run "$VIBE" queue settings
  jq -e '.login == {loggedIn: false, method: "login", email: null, org: null, plan: null, expires: null}' <<<"$output"
}

@test "queue settings: login with the token file passes the token to claude, never prints it, and expires a year after the file date" {
  local f="$HOME/.config/vibe/claude-token" t
  mkdir -p "${f%/*}" && echo sk-ant-oat01-secret >"$f"
  t=$(($(date +%s) - 10 * 86400))
  touch -t "$(date -d "@$t" +%Y%m%d%H%M 2>/dev/null || date -r "$t" +%Y%m%d%H%M)" "$f"
  echo '{"loggedIn":true,"authMethod":"oauth_token","email":"a@b.c","loginExpiresAt":null}' >"$S/auth.json"
  CLAUDE_CODE_OAUTH_TOKEN=other run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  [ "$(cat "$S/token.log")" = sk-ant-oat01-secret ]
  [[ "$output" != *secret* ]] || false
  jq -e '.login | .method == "token" and .email == "a@b.c" and .org == null and .plan == null' <<<"$output"
  t=$(($(stat -c %Y "$f" 2>/dev/null || stat -f %m "$f") + 365 * 86400))
  [ "$(jq -r .login.expires <<<"$output")" = "$(date -u -d "@$t" +%FT%TZ 2>/dev/null || date -u -r "$t" +%FT%TZ)" ]
}

@test "queue settings: login is null with no claude on PATH or with output that is no JSON object" {
  PATH="$(path_without claude)" run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  jq -e '.login == null' <<<"$output"
  echo 'not json' >"$S/auth.json"
  run "$VIBE" queue settings
  [ "$status" -eq 0 ]
  jq -e '.login == null' <<<"$output"
}

@test "unit: the server starts only with role 'server'" {
  local unit="$REPO_ROOT/claude/systemd/claude-rc@.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$unit"
}

@test "unit: the server pre-creates no session" {
  local unit="$REPO_ROOT/claude/systemd/claude-rc@.service"
  grep -q '^ExecStart=.* --no-create-session-in-dir ' "$unit"
}

@test "bin/vibe, bin/vibe-web, bin/vibe-state and web/ name no research, workspace, tool job or tool run term" {
  run grep -rliE --exclude-dir=node_modules 'research|workspace|tool[- ](job|run)' "$REPO_ROOT/bin/vibe" "$REPO_ROOT/bin/vibe-web" "$REPO_ROOT/bin/vibe-state" "$REPO_ROOT/web"
  [ "$status" -eq 1 ]
}
