#!/usr/bin/env bash
# Shared setup of the vibe-web suites: the server on a free port, curl as tailscale serve, stub systemctl and gh.

# web_env — the environment, queue.conf and stubs of a test; web_start then starts the server.
web_env() {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state" XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/config"
  mkdir -p "$HOME/.config/vibe" "$XDG_CONFIG_HOME/vibe" && echo server >"$HOME/.config/vibe/role"
  Q="$XDG_STATE_HOME/vibe"
  PORT="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
  printf 'web_port=%s\nweb_login=me@example.com\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$STUBS"
  printf '#!/bin/sh\necho "$*" >>"%s/systemctl.log"\n' "$STUBS" >"$STUBS/systemctl"
  # gh: logs its args; per PR number N (the URL tail) prints STUBS/state-N, else STUBS/state.
  cat >"$STUBS/gh" <<EOF
#!/bin/sh
echo "\$*" >>"$STUBS/gh.log"
n="\${3##*/}"
f() { cat "$STUBS/\$1-\$n" 2>/dev/null || cat "$STUBS/\$1" 2>/dev/null || true; }
case "\$1 \$2 \$*" in
  "pr view "*state*) f state ;;
esac
EOF
  # The claude stub prints nothing, so GET settings returns login null and runs no real CLI.
  printf '#!/bin/sh\n' >"$STUBS/claude"
  chmod +x "$STUBS/systemctl" "$STUBS/gh" "$STUBS/claude"
  PATH="$STUBS:$PATH"
  git_env
  export VIBE_WEB_TIMEOUT=15 VIBE_ROOT="$BATS_TEST_TMPDIR" VIBE_TOOLKIT="$BATS_TEST_TMPDIR/no-toolkit"
}

# web_start — the server on $PORT, with the current environment; its pid in web.pid.
web_start() {
  "$REPO_ROOT/bin/vibe-web" 2>>"$BATS_TEST_TMPDIR/web.log" &
  echo $! >"$BATS_TEST_TMPDIR/web.pid"
  curl -s -o /dev/null --retry 30 --retry-connrefused --retry-delay 1 "http://127.0.0.1:$PORT/"
}

teardown() {
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" 2>/dev/null || true
  # A failed test shows the server's log.
  if [ -z "${BATS_TEST_COMPLETED:-}" ]; then sed 's/^/web.log: /' "$BATS_TEST_TMPDIR/web.log" 2>/dev/null || true; fi
}

# eventually CMD... — CMD succeeds within 10 s.
eventually() {
  for _ in $(seq 100); do
    if "$@"; then return 0; fi
    sleep 0.1
  done
  return 1
}

# req METHOD PATH [CURL ARG...] — the HTTP code, then the body.
req() {
  local m="$1" p="$2"
  shift 2
  curl -s -w '\n%{http_code}' -X "$m" "$@" "http://127.0.0.1:$PORT$p"
}

# get PATH [CURL ARG...] — a read by the right login: the body, then the HTTP code.
get() {
  local p="$1"
  shift
  req GET "$p" -H 'Tailscale-User-Login: me@example.com' "$@"
}

# qjob ID STATUS — a job dir in the queue; STATUS empty: queued.
qjob() {
  mkdir -p "$Q/queue/$1"
  printf 'repo=%s/proj\nbranch=task\n' "$BATS_TEST_TMPDIR" >"$Q/queue/$1/job"
  echo task >"$Q/queue/$1/prompt.md"
  if [ -n "$2" ]; then echo "$2" >"$Q/queue/$1/status"; fi
}
