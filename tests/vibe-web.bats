#!/usr/bin/env bats
#
# vibe-web — the queue page's write endpoint. Each test starts the server on a
# free port and talks to it with curl, as tailscale serve would.

load helper
load web

setup() {
  web_env
  web_start
}

@test "vibe-web: the right login pauses and resumes; one log line per write; the page shows the new state" {
  run post /queue/api/pause
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ -e "$Q/paused" ]
  [ "$(wc -l <"$Q/actions.log" | tr -d ' ')" = 1 ]
  grep -q $'\tme@example.com\tvibe queue pause\t0$' "$Q/actions.log"
  eventually grep -q 'data-act="resume"' "$Q/web/index.html"
  run post /resume
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/paused" ]
  [ "$(wc -l <"$Q/actions.log" | tr -d ' ')" = 2 ]
  eventually grep -q 'data-act="pause"' "$Q/web/index.html"
}

@test "vibe-web: a write answers before its render; writes during a render share the next one; GET writes counts the writes in flight" {
  touch "$STUBS/slow"
  run act pause '{}' --max-time 1.5
  [ "${lines[1]}" = 200 ]
  run act resume '{}' --max-time 1.5
  [ "${lines[1]}" = 200 ]
  run act pause '{}' --max-time 1.5
  [ "${lines[1]}" = 200 ]
  writes_say '{"writes": 0, "render": true}'
  eventually rendered
  [ "$(wc -l <"$STUBS/renders" | tr -d ' ')" = 2 ] # 2 renders, one origin call each: no extension here
  grep -q 'data-act="resume"' "$Q/web/index.html"
  touch "$STUBS/hang"
  act restart '{}' >/dev/null &
  eventually writes_say '{"writes": 1, "render": false}'
  wait $!
  writes_say '{"writes": 0, "render": true}'
}

@test "vibe-web: a wrong or absent login, a foreign Origin, a non-JSON body get 403 and change nothing" {
  run req POST /queue/api/pause -H 'Tailscale-User-Login: other@example.com' -H "Origin: https://127.0.0.1:$PORT" -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H "Origin: https://127.0.0.1:$PORT" -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H 'Origin: https://evil.example.com' -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -H 'Origin: https://evil.example.com'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H 'Content-Type: application/json' -d '{}'
  [ "${lines[1]}" = 403 ]
  run req POST /queue/api/pause -H 'Tailscale-User-Login: me@example.com' -H "Origin: https://127.0.0.1:$PORT" -d 'a=1'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -d 'not json'
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -d '[1]'
  [ "${lines[1]}" = 403 ]
  run req GET /queue/api/pause -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 404 ]
  [ ! -e "$Q/paused" ]
  [ ! -e "$Q/actions.log" ]
}

@test "vibe-web: no web_login in queue.conf: 403 for everyone" {
  printf 'web_port=%s\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  run post /queue/api/pause
  [ "${lines[1]}" = 403 ]
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 403 ]
  [ ! -e "$Q/paused" ]
}

@test "vibe-web: GET whoami returns the login, with and without the mount prefix" {
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[0]}" = '{"login": "me@example.com"}' ]
  [ "${lines[1]}" = 200 ]
  run req GET /whoami -H 'Tailscale-User-Login: me@example.com'
  [ "${lines[1]}" = 200 ]
  run req GET /queue/api/whoami
  [ "${lines[1]}" = 403 ]
}

@test "vibe-web: an unknown route is 404 and runs nothing" {
  run post /queue/api/nope
  [ "${lines[1]}" = 404 ]
  [ ! -e "$Q/actions.log" ]
}

@test "vibe-web: the unit runs only on a server; a restart keeps the detached ws commands" {
  grep -q '^ExecStart=%h/bin/vibe-web$' "$REPO_ROOT/claude/systemd/vibe-web.service"
  grep -q '^ExecCondition=.*grep -qx server %h/.config/vibe/role' "$REPO_ROOT/claude/systemd/vibe-web.service"
  grep -q '^KillMode=process$' "$REPO_ROOT/claude/systemd/vibe-web.service"
}

@test "vibe queue page: writes the page; buttons hidden until whoami" {
  run "$REPO_ROOT/bin/vibe" queue page
  [ "$status" -eq 0 ]
  grep -q 'data-act="pause"' "$Q/web/index.html"
  grep -q "fetch(api + 'whoami'" "$Q/web/page.js"
  grep -qF "if (!document.body.classList.contains('can')) who();" "$Q/web/page.js"
  grep -qF "if (busy || \$('button.armed')) return;" "$Q/web/page.js"
  # Raw HTML in a .md can repeat any id or class chain: a guard compares nodes, and no .md button works.
  grep -qF "if (!b || b.closest('.md') || !(main.contains(b) || blocks.contains(b))) return;" "$Q/web/page.js"
  grep -qF "b.closest('.md') ||" "$Q/web/page.js"
  run grep -F "'#queue " "$Q/web/page.js"
  [ "$status" -eq 1 ]
  # The panel last in main: the column right of the list.
  [ "$(grep -n '<dialog id="panel"' "$Q/web/index.html" | cut -d: -f1)" -gt "$(grep -n '<section id="settings" class="page">' "$Q/web/index.html" | cut -d: -f1)" ]
  [ "$(grep -n '<dialog id="panel"' "$Q/web/index.html" | cut -d: -f1)" -lt "$(grep -n '^</main>' "$Q/web/index.html" | cut -d: -f1)" ]
  # The poll writes only to nodes held at load, found in the fetched page by a path from body: a .md can hold any class.
  grep -qF "const [s, live, was] = p, x = \$(s, n), h = x && x.innerHTML;" "$Q/web/page.js"
  grep -qF "live.innerHTML = h; p[2] = h;" "$Q/web/page.js"
  grep -qF "const paths = ['body > header > .bar > nav > .tj > .n', 'body > header > .bar > .stat', 'body > header > .bar > .jacts', 'body > main > #jobs', 'body > main > #settings', 'body > main > #panel > .pblocks', 'body > header > .bar > nav > .tw', 'body > main > .ext', 'body > main > #recurring']" "$Q/web/page.js"
  [ "$(grep -oE '[$][(][^)]*, n[)]' "$Q/web/page.js" | grep -vcF -e "\$(s, n)" -e "\$('body > ")" = 0 ]
  grep -qF "if (busy) again = true; else await poll();" "$Q/web/page.js"
  # The page's age comes from the server's clock alone (Date header minus data-t): a skewed browser clock cannot fake it.
  grep -qF "base = Date.now() - (d - \$('.updated', parts[1][1]).dataset.t * 1000);" "$Q/web/page.js"
  run grep -c 'Date.now() / 1000' "$Q/web/page.js"
  [ "$output" = 0 ]
  grep -qF "if (v !== view) return;" "$Q/web/page.js"
  grep -qF "e.target === panel && (e.clientY < r.top" "$Q/web/page.js"
  grep -q '<dialog id="panel"' "$Q/web/index.html"
  grep -q 'body.can .jacts' "$Q/web/index.html"
}

@test "vibe queue page: the panel shows the block the hash names; j/k move it; fields replace prompt(); the swap skips a part in use" {
  local js="$Q/web/page.js"
  run "$REPO_ROOT/bin/vibe" queue page
  [ "$status" -eq 0 ]
  if command -v node >/dev/null; then node --check "$js"; fi
  run grep -c 'prompt(' "$js"
  [ "$output" = 0 ]
  # The hash names the block; its row is marked; another block drops the output.
  grep -qF "for (const b of blocks.children) { b.hidden = b.id !== id; if (!b.hidden) blk = b; }" "$js"
  grep -qF "r.classList.toggle('sel', 'job-' + r.dataset.k === id)" "$js"
  grep -qF "addEventListener('hashchange', show);" "$js"
  # Wide: a CSS column, never show(), which would take the focus; narrow: a modal only for a block or an output.
  grep -qF "wide = matchMedia('(min-width: 1200px)')" "$js"
  grep -qF "else if (!panel.open) panel.showModal();" "$js"
  run grep -c 'panel.show()' "$js"
  [ "$output" = 0 ]
  # j/k only select; the one key that sends needs ⌘ or Ctrl.
  grep -qF "(e.key !== 'j' && e.key !== 'k')) return;" "$js"
  [ "$(grep -c '\.click()' "$js")" = 1 ]
  grep -qF "if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); \$('button[data-act]', f.closest('.ask') || f)?.click(); }" "$js"
  grep -qF "else if (e.key === 'Escape' && f.value && f.tagName !== 'SELECT') { e.preventDefault(); f.value = ''; }" "$js"
  # Args: each named field of the button's .ask after the card's data; an empty field sends nothing.
  grep -qF "const fields = box ? [...box.querySelectorAll('[name]')] : [], vals = {};" "$js"
  grep -qF "if (!v && 'opt' in x.dataset && !('need' in b.dataset)) continue;" "$js"
  grep -qF "vals[x.name] = (x.dataset.pre || '') + v;" "$js"
  grep -qF "if (!v) { x.focus(); return; }" "$js"
  grep -qF "const args = Object.assign({}, card && card.dataset, vals), act = b.dataset.act;" "$js"
  # The swap leaves a part alone while a field in it has focus or a value other than its default, and tries again next poll.
  grep -qF "const held = n => [...n.querySelectorAll('input, textarea, select')].some(f => f === document.activeElement || (f.tagName === 'SELECT' ? f.options[f.selectedIndex] !== dflt(f) : f.value !== f.defaultValue));" "$js"
  # A send resets a select to its default option too, so its part swaps again.
  grep -qF "if (keep) fields.forEach(x => { if (x.tagName !== 'SELECT') x.value = x.defaultValue; else if (dflt(x)) dflt(x).selected = true; });" "$js"
  grep -qF "if (held(live)) { if (swapIn(live, x)) kept = true; else p[2] = h; continue; }" "$js"
  grep -qF "if (r.ok && !kept) last = t;" "$js"
  # The panel: Close, the empty note, the blocks, the output; no New job.
  grep -qF '<dialog id="panel" aria-label="Details"><button class="close" type="button">Close</button><p class="pnone">Pick a row: its details show here.</p><div class="pblocks">' "$Q/web/index.html"
  # From 1200 px Close shows only with a button's output: the column itself never closes.
  grep -qF '#panel:has(> .pout[hidden]) > .close { display: none; }' "$Q/web/index.html"
  grep -qF '</div><div class="pout" hidden><div class="ph"><strong></strong><span></span></div><p class="pmsg"></p><div class="pbody"></div></div></dialog>' "$Q/web/index.html"
  run grep -c 'id="new"\|href="#new"' "$Q/web/index.html"
  [ "$output" = 0 ]
}

@test "vibe queue page: Help ↗ links the GitHub origin in each of its three forms; no link for another host, a credential or no origin" {
  local f="$Q/web/index.html" u
  for u in git@github.com:o/r.git ssh://git@github.com/o/r.git https://github.com/o/r.git https://github.com/o/r; do
    echo "$u" >"$STUBS/origin"
    "$REPO_ROOT/bin/vibe" queue page
    grep -qF '<a href="https://github.com/o/r/blob/HEAD/docs/vibe-queue.md#page-words" target="_blank" rel="noopener">Help ↗</a>' "$f"
  done
  grep -qx '## Page words' "$REPO_ROOT/docs/vibe-queue.md" # the heading of the #page-words anchor
  for u in https://me:tok@github.com/o/r.git https://gitlab.com/o/r.git https://github.com/o/r/x none; do
    rm -f "$STUBS/origin"
    if [ "$u" != none ]; then echo "$u" >"$STUBS/origin"; fi
    "$REPO_ROOT/bin/vibe" queue page
    run grep -c 'Help ↗\|me:tok' "$f"
    [ "$output" = 0 ]
  done
}

@test "vibe queue page: CSP allows only page.js, so HTML in a note runs no script" {
  run "$REPO_ROOT/bin/vibe" queue page
  [ "$status" -eq 0 ]
  grep -q "Content-Security-Policy\" content=\"default-src 'self'; script-src 'self';" "$Q/web/index.html"
  # A panel .md keeps raw tags: no frame of the live page; only listed attributes, so no refresh and no style.
  grep -q "frame-src 'none'; object-src 'none';" "$Q/web/index.html"
  grep -qF "d.querySelectorAll('style')" "$Q/web/page.js"
  grep -qF "/^(href|src|alt|title|type|checked|start)\$/" "$Q/web/page.js"
  grep -q '<script src="/queue/page.js"></script>' "$Q/web/index.html"
  [ "$(grep -c '<script' "$Q/web/index.html")" = 1 ]
  run grep -q "script-src[^;]*unsafe" "$Q/web/index.html"
  [ "$status" -eq 1 ]
}

@test "vibe-web: a render that cannot start leaves the render thread up" {
  mkdir -p "$BATS_TEST_TMPDIR/root/bin"
  cp "$REPO_ROOT/bin/vibe-web" "$BATS_TEST_TMPDIR/root/bin/"
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  "$BATS_TEST_TMPDIR/root/bin/vibe-web" 2>>"$BATS_TEST_TMPDIR/web.log" &
  echo $! >"$BATS_TEST_TMPDIR/web.pid"
  curl -s -o /dev/null --retry 30 --retry-connrefused --retry-delay 1 "http://127.0.0.1:$PORT/"
  run act pause '{}'
  [[ "${lines[0]}" == *'"code": 127'* ]] || false
  eventually rendered
}

@test "vibe-web: a bad Content-Length gets 403; a stalled client blocks nobody" {
  run post /queue/api/pause -H 'Content-Length: -1' --max-time 5
  [ "${lines[1]}" = 403 ]
  run post /queue/api/pause -H 'Content-Length: 70000' --max-time 5
  [ "${lines[1]}" = 403 ]
  python3 -c '
import socket, sys, time
s = socket.create_connection(("127.0.0.1", int(sys.argv[1])))
s.sendall(b"POST /pause HTTP/1.1\r\n")
time.sleep(5)' "$PORT" &
  sleep 0.5
  run req GET /queue/api/whoami -H 'Tailscale-User-Login: me@example.com' --max-time 2
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/paused" ]
  kill $! 2>/dev/null || true
}

@test "vibe queue page: two writers at once leave a whole page and no tmp file" {
  local i pids=()
  for i in 1 2 3 4 5 6; do
    "$REPO_ROOT/bin/vibe" queue page >/dev/null &
    pids+=($!)
  done
  for i in "${pids[@]}"; do wait "$i"; done # each must exit 0; a bare wait also waits on the server
  grep -q '</html>' "$Q/web/index.html"
  [ "$(find "$Q/web" -name '*.tmp*' -o -name '*.js.*' | wc -l | tr -d ' ')" = 0 ]
  cmp -s "$REPO_ROOT/templates/queue-page.js" "$Q/web/page.js"
}

ID=20261104-080000-proj-task

@test "route conf: sets a key; vibe refuses an unknown key; a newline in the value is 400" {
  run act conf '{"set": "slots=2"}'
  [ "${lines[1]}" = 200 ]
  grep -qx slots=2 "$XDG_CONFIG_HOME/vibe/queue.conf"
  grep -q $'\tvibe queue conf slots=2\t0$' "$Q/actions.log"
  run act conf '{"set": "web_port=1"}'
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
  grep -q $'\tvibe queue conf web_port=1\t1$' "$Q/actions.log"
  grep -qx "web_port=$PORT" "$XDG_CONFIG_HOME/vibe/queue.conf"
  run act conf '{"set": "slots=2\nweb_login=evil@example.com"}'
  [ "${lines[1]}" = 400 ]
  grep -qx web_login=me@example.com "$XDG_CONFIG_HOME/vibe/queue.conf"
  run grep -c evil "$XDG_CONFIG_HOME/vibe/queue.conf"
  [ "$output" = 0 ]
}

@test "route restart: systemctl restarts vibe-queue" {
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$STUBS/systemctl.log")" = "--user restart vibe-queue" ]
  grep -q $'\tsystemctl --user restart vibe-queue\t0$' "$Q/actions.log"
}

@test "routes: a hung command is killed after the timeout and blocks no later write" {
  touch "$STUBS/hang"
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 124'* ]] || false
  run act pause '{}' --max-time 10
  [ "${lines[1]}" = 200 ]
  [ -e "$Q/paused" ]
}

@test "route unlimit: the usage limit goes" {
  mkdir -p "$Q"
  echo $(($(date +%s) + 3600)) >"$Q/limit"
  run act unlimit '{}'
  [ "${lines[1]}" = 200 ]
  [ ! -e "$Q/limit" ]
}

@test "route now and noreview: the queued job gets now=1 and after=; the card shows the buttons" {
  qjob "$ID"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q "data-id=\"$ID\"><button data-act=\"now\">" "$Q/web/index.html"
  grep -q 'data-act="noreview"' "$Q/web/index.html"
  run act now "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  grep -qx now=1 "$Q/queue/$ID/job"
  run act noreview "{\"id\": \"$ID\"}"
  grep -qx after= "$Q/queue/$ID/job"
  eventually page_lacks 'data-act="(now|noreview)"'
}

@test "route start: a staged job is queued; the card drops its Start button" {
  qjob "$ID" staged
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q "data-id=\"$ID\"><button data-act=\"start\">Start</button>" "$Q/web/index.html"
  run act start "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/queue/$ID/status")" = queued ]
  eventually page_lacks 'data-act="start"'
  run act start "{\"id\": \"$ID\"}"
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
}

@test "route retry: Run again with no note: a failed job is queued again with its own task, the old one archived" {
  local n
  qjob "$ID" failed
  run act retry "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -q $'\tvibe queue retry '"$ID"$'\t0$' "$Q/actions.log"
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  [ "$(find "$Q/queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = task ]
}

@test "route retry: a note ends the task of a job without HANDOFF.md; a blocked job needs one; a bad note is 400" {
  local n
  qjob "$ID" blocked
  run act retry "{\"id\": \"$ID\"}"
  [[ "${lines[0]}" == *'"code": 1'*"is blocked"*"give it a note"* ]] || false
  [ -d "$Q/queue/$ID" ]
  run act retry "{\"id\": \"$ID\", \"note\": \"a\\tb\"}"
  [ "${lines[1]}" = 400 ]
  run act retry "{\"id\": \"$ID\", \"note\": \"Use plan B.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Use plan B.')" ]
  echo "done" >"$n/status"
  run "$REPO_ROOT/bin/vibe" queue retry "${n##*/}" x
  [ "$status" -eq 1 ]
  [[ "$output" == *"is done — retry takes blocked, failed, timeout or skipped"* ]] || false
}

@test "route retry with a note and a HANDOFF.md: a failed job keeps its plan, the note ends the task; a blocked job gets the answer" {
  local r wt n h
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nImplement the parser, then run the gate.\n\n## Blockers\n\nNone.\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  h="$(git -C "$wt" rev-parse HEAD)"
  qjob "$ID" timeout
  echo "$wt" >"$Q/queue/$ID/worktree"
  run act retry "{\"id\": \"$ID\", \"note\": \"Also run the linter.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx 'Implement the parser, then run the gate.' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" rev-parse HEAD)" = "$h" ]
  n="$(newjob)"
  [ "$(cat "$n/prompt.md")" = "$(printf 'task\n\nNote: Also run the linter.')" ]
  [ "$(cat "$n/worktree")" = "$wt" ]
  # The follow-up stops on a question: Run again with a note answers it in HANDOFF.md.
  echo blocked >"$n/status"
  run act retry "{\"id\": \"${n##*/}\", \"note\": \"Plan B.\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ "$(sed -n '/^## Next action/,/^## Blockers/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers')" ]
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): ${n##*/} unblocked" ]
}

@test "route cancel: a queued job ends skipped; the card asks for a second tap" {
  qjob "$ID"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q 'data-act="cancel" data-confirm' "$Q/web/index.html"
  run act cancel "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/queue/$ID/status")" = skipped ]
}

@test "route stop: a running job gets the stop file" {
  qjob "$ID" running
  run act stop "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ -s "$Q/queue/$ID/stop" ]
}

@test "route steer: the text reaches the running job's steer FIFO; no text is 400" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  mkfifo "$d/steer"
  cat "$d/steer" >"$BATS_TEST_TMPDIR/got" &
  local cat=$!
  run act steer "{\"id\": \"$ID\", \"text\": \"keep fp16\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *"steered $ID"* ]] || false
  wait "$cat"
  [ "$(tr '\0' '\n' <"$BATS_TEST_TMPDIR/got")" = "keep fp16" ]
  grep -q $'\tvibe queue steer '"$ID"$' \'keep fp16\'\t0$' "$Q/actions.log"
  run act steer "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 400 ]
}

@test "route hold: the note lands in held" {
  qjob "$ID" blocked
  run act hold "{\"id\": \"$ID\", \"note\": \"test it on the robot\"}"
  [ "${lines[1]}" = 200 ]
  [ "$(cat "$Q/queue/$ID/held")" = "test it on the robot" ]
}

@test "route archive: an ended job moves to the archive" {
  qjob "$ID" "done"
  run act archive "{\"id\": \"$ID\"}"
  [ "${lines[1]}" = 200 ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
}

@test "routes: an absent, non-string or bad id is 400 and runs nothing" {
  qjob "$ID"
  for body in '{}' '{"id": 1}' '{"id": "../x"}' '{"id": "20261104-080000-a/../b"}' '{"id": "--help"}'; do
    run act cancel "$body"
    [ "${lines[1]}" = 400 ]
  done
  run act hold "{\"id\": \"$ID\", \"note\": \"a\tb\"}"
  [ "${lines[1]}" = 400 ]
  [ ! -e "$Q/actions.log" ]
  [ ! -e "$Q/queue/$ID/status" ]
}

# --- M3: review and feature actions -------------------------------------------

# lanejob ID STATUS ITEM [SIDE] — qjob in the lane `ctx` on branch task as ITEM; SIDE: its side branch.
lanejob() {
  qjob "$1" "$2"
  printf 'lane=ctx\nitem=%s\n' "$3" >>"$Q/queue/$1/job"
  printf '# Agent job\n\n## Task\n\nDo %s.\n\n## Rules\n\n1. Obey.\n' "$3" >"$Q/queue/$1/prompt.md"
  if [ -n "${4:-}" ]; then
    echo "$4" >"$Q/queue/$1/side"
    echo abc123 >"$Q/queue/$1/start"
  fi
}

ID2=20261104-070000-proj-task
URL=https://github.com/o/proj/pull/7

# newjob — the one queue dir that is neither $ID nor $ID2.
newjob() { find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID" ! -name "$ID2"; }

@test "route answer: the answer replaces next action and blockers in HANDOFF.md; commit, push, follow-up queued, original archived" {
  local r wt n
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nPick a plan.\n\n## Blockers\n\nPlan A or B?\n\n## Gotchas\n\n- keep me\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" commit -q -m "docs: handoff" && git -C "$wt" push -q origin task
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -qF '<textarea name="note" rows="3"></textarea></label><button data-act="retry">Run again</button>' "$Q/web/index.html"
  run act answer "{\"id\": \"$ID\", \"text\": \"Plan B.\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ "$(sed -n '/^## Next action/,/^## Gotchas/p' "$wt/HANDOFF.md")" = "$(printf '## Next action\n\nAnswer: Plan B.\n\n## Blockers\n\nAnswer: Plan B.\n\n## Gotchas')" ]
  grep -qx -- '- keep me' "$wt/HANDOFF.md"
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): $ID unblocked" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse task)" = "$(git -C "$wt" rev-parse HEAD)" ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
  n="$(newjob)"
  grep -qx branch=task "$n/job"
  [ "$(cat "$n/worktree")" = "$wt" ]
}

@test "vibe queue answer: a relative core.hooksPath runs no hook of the job's tree on the commit and the push" {
  local r wt m="$BATS_TEST_TMPDIR/hooked"
  r="$(make_repo proj)" wt="$BATS_TEST_TMPDIR/wt"
  hook_files "$r" "$m" pre-commit commit-msg post-commit pre-push
  git -C "$r" config core.hooksPath .githooks
  git -C "$r" worktree add -q -b task "$wt"
  printf '# Handoff\n\n## Next action\n\nPick a plan.\n' >"$wt/HANDOFF.md"
  git -C "$wt" add HANDOFF.md && git -C "$wt" -c core.hooksPath=/dev/null commit -q -m "docs: handoff"
  git -C "$wt" -c core.hooksPath=/dev/null push -q origin task
  qjob "$ID" blocked
  echo "$wt" >"$Q/queue/$ID/worktree"
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" "Plan B."
  [ "$status" -eq 0 ]
  [ "$(git -C "$wt" log -1 --format=%s)" = "docs(handoff): $ID unblocked" ]
  [ "$(git -C "$BATS_TEST_TMPDIR/proj.git" rev-parse task)" = "$(git -C "$wt" rev-parse HEAD)" ]
  [ ! -e "$m" ]
}

@test "vibe queue answer: refuses a done job, a queued job on the branch, and a job without HANDOFF.md" {
  qjob "$ID" "done"
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"answer takes blocked, failed or timeout"* ]] || false
  echo blocked >"$Q/queue/$ID/status"
  qjob 20261104-090000-proj-task
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"is queued — wait until it ends"* ]] || false
  rm -rf "$Q/queue/20261104-090000-proj-task"
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"no HANDOFF.md"* ]] || false
  [ "$(find "$Q/queue" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
}

@test "vibe queue answer: lane side job, lane PR merged → <branch>-<item>-retry out of the lane; the prompt names the earlier try" {
  local n
  lanejob "$ID2" "done" alpha
  echo "$URL" >"$Q/queue/$ID2/pr"
  lanejob "$ID" blocked beta task-beta
  echo MERGED >"$STUBS/state"
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" Use the cache.
  [ "$status" -eq 0 ]
  grep -qF -- "pr view $URL --json state" "$STUBS/gh.log"
  n="$(newjob)"
  grep -qx branch=task-beta-retry "$n/job"
  run grep -cE '^(lane=|item=|branch=task$)' "$n/job"
  [ "$output" = 0 ]
  [ "$(sed -n '/^## Task/,/^## Rules/p' "$n/prompt.md")" = "$(printf '## Task\n\nDo beta.\n\nEarlier try: git diff abc123..task-beta. Do not merge it.\nAnswer: Use the cache.\n\n## Rules')" ]
  [ ! -e "$n/worktree" ]
  [ -d "$Q/archive/$(date +%Y-%m)/$ID" ]
}

@test "vibe queue answer: lane side job, lane PR open → the item joins the lane again" {
  local n
  lanejob "$ID2" "done" alpha
  echo "$URL" >"$Q/queue/$ID2/pr"
  lanejob "$ID" failed beta task-beta
  echo OPEN >"$STUBS/state"
  run "$REPO_ROOT/bin/vibe" queue answer "$ID" Use the cache.
  [ "$status" -eq 0 ]
  n="$(newjob)"
  grep -qx branch=task "$n/job"
  grep -qx item=beta "$n/job"
  grep -qx lane=ctx "$n/job"
  grep -qx 'Answer: Use the cache.' "$n/prompt.md"
}

@test "vibe queue fix: a follow-up job on the PR's branch, also from an archived job; refuses while one is queued or running" {
  local n
  qjob "$ID" "done"
  echo "$URL" >"$Q/queue/$ID/pr"
  run "$REPO_ROOT/bin/vibe" queue page
  run grep -c 'data-act="fix"' "$Q/web/index.html"
  [ "$output" = 0 ]
  "$REPO_ROOT/bin/vibe" queue archive "$ID" >/dev/null
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" Rename foo to bar.
  [ "$status" -eq 0 ]
  n="$(newjob)"
  grep -qx branch=task "$n/job"
  grep -qF "Fix on $URL (the task above is done; do only this): Rename foo to bar." "$n/prompt.md"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" again
  [ "$status" -eq 1 ]
  [[ "$output" == *"is queued — wait until it ends"* ]] || false
  echo running >"$n/status"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" again
  [ "$status" -eq 1 ]
  [[ "$output" == *"is running — wait until it ends"* ]] || false
  run "$REPO_ROOT/bin/vibe" queue fix https://github.com/o/proj/pull/99 x
  [ "$status" -eq 1 ]
  [[ "$output" == *"no job has PR"* ]] || false
}

@test "vibe queue ready: refuses a failing check and SPEC.md or HANDOFF.md in the diff; then marks no PR ready" {
  printf 'SUCCESS\nFAILURE\n' >"$STUBS/checks"
  run "$REPO_ROOT/bin/vibe" queue ready "$URL"
  [ "$status" -eq 1 ]
  [[ "$output" == *"has a failing check"* ]] || false
  echo SUCCESS >"$STUBS/checks"
  printf 'a.txt\nSPEC.md\n' >"$STUBS/files"
  run "$REPO_ROOT/bin/vibe" queue ready "$URL"
  [ "$status" -eq 1 ]
  [[ "$output" == *"still holds SPEC.md"* ]] || false
  printf 'HANDOFF.md\n' >"$STUBS/files-8"
  printf 'templates/HANDOFF.md\n' >"$STUBS/files"
  run "$REPO_ROOT/bin/vibe" queue ready "$URL" https://github.com/o/proj/pull/8
  [ "$status" -eq 1 ]
  run grep -c 'pr ready' "$STUBS/gh.log"
  [ "$output" = 0 ]
  printf 'PENDING\nSKIPPED\n' >"$STUBS/checks"
  run "$REPO_ROOT/bin/vibe" queue ready "$URL"
  [ "$status" -eq 0 ]
  grep -qx "pr ready $URL" "$STUBS/gh.log"
}

@test "route feature-ready: each member PR checked, then ready, then the feature; refuses a failing member" {
  mkdir -p "$Q/features"
  printf '# Feature\n\n**Context:** c\n\n## Members\n\n- /x/a sticks %s\n- /x/b pad https://github.com/o/b/pull/3\n' "$URL" >"$Q/features/teleop.md"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q 'data-feature="teleop"><button data-act="feature-ready" data-confirm' "$Q/web/index.html"
  echo FAILURE >"$STUBS/checks-3"
  run act feature-ready '{"feature": "teleop"}'
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
  [ ! -e "$Q/features/teleop.ready" ]
  rm "$STUBS/checks-3"
  run act feature-ready '{"feature": "teleop"}'
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx "pr ready $URL" "$STUBS/gh.log"
  grep -qx "pr ready https://github.com/o/b/pull/3" "$STUBS/gh.log"
  [ -e "$Q/features/teleop.ready" ]
  eventually grep -q 'data-act="feature-archive" data-confirm' "$Q/web/index.html"
  run act feature-ready '{"feature": "teleop"}'
  [[ "${lines[0]}" == *"is merge"* ]] || false
}

@test "route feature-archive: refuses an open member PR; archives once none is open" {
  mkdir -p "$Q/features"
  printf '# Feature\n\n## Members\n\n- /x/a sticks %s\n- /x/b pad https://github.com/o/b/pull/3\n' "$URL" >"$Q/features/teleop.md"
  echo MERGED >"$STUBS/state"
  echo OPEN >"$STUBS/state-3"
  run act feature-archive '{"feature": "teleop"}'
  [[ "${lines[0]}" == *'"code": 1'* ]] || false
  [[ "${lines[0]}" == *"pull/3 is open"* ]] || false
  [ -f "$Q/features/teleop.md" ]
  echo CLOSED >"$STUBS/state-3"
  run act feature-archive '{"feature": "teleop"}'
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ -f "$Q/archive/$(date +%Y-%m)/features/teleop.md" ]
  run act feature-archive '{"feature": "../teleop"}'
  [ "${lines[1]}" = 400 ]
}

@test "vibe queue merge-order: smallest first; each PR names the later ones that share a file" {
  local r
  r="$(make_repo proj)"
  printf '30\t12\n5\t14\n100\t15\n' >"$STUBS/prs"
  printf 'a.txt\nb.txt\n' >"$STUBS/files-12"
  printf 'a.txt\n' >"$STUBS/files-14"
  printf 'c.txt\n' >"$STUBS/files-15"
  run "$REPO_ROOT/bin/vibe" queue merge-order "$r"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '1. #14 — 5 lines — can conflict: #12\n2. #12 — 30 lines\n3. #15 — 100 lines')" ]
  grep -q -- '^pr list --state open --limit 1000 ' "$STUBS/gh.log"
  : >"$STUBS/prs"
  run "$REPO_ROOT/bin/vibe" queue merge-order "$r"
  [ "$output" = "no ready PR in proj" ]
}

@test "vibe queue fix: from a review round, an agent job with the base job's timeout, no review=" {
  local n
  qjob "$ID" "done"
  echo timeout=3h >>"$Q/queue/$ID/job"
  qjob "$ID-review2" "done"
  printf 'timeout=1h\nfollow=1\nreview=2\n' >>"$Q/queue/$ID-review2/job"
  echo "$URL" >"$Q/queue/$ID-review2/pr"
  run "$REPO_ROOT/bin/vibe" queue fix "$URL" Rename foo.
  [ "$status" -eq 0 ]
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID" ! -name "$ID-review2")"
  grep -qx timeout=3h "$n/job"
  run grep -cE '^(review|follow|timeout=1h)' "$n/job"
  [ "$output" = 0 ]
}

# --- M4: new work and recurring jobs -------------------------------------------

# qnew — the one queue dir there is.
qnew() { find "$Q/queue" -mindepth 1 -maxdepth 1; }

@test "vibe queue new: every slot filled; refuses no done-when and a queued branch" {
  local r n
  r="$(make_repo proj)"
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x "" Add x.
  [ "$status" -ne 0 ]
  [[ "$output" == *"no done-when"* ]] || false
  [ ! -d "$Q/queue" ] || [ -z "$(qnew)" ]
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x 'bats tests/x.bats passes' Add the x feature.
  [ "$status" -eq 0 ]
  n="$(qnew)"
  no_slot "$n/prompt.md"
  grep -qx "repo=$r" "$n/job"
  grep -qx branch=feat-x "$n/job"
  grep -qx 'context=Add the x feature.' "$n/job"
  grep -qx 'Add the x feature.' "$n/prompt.md"
  grep -qxF -- '- **Done when:** bats tests/x.bats passes' "$n/prompt.md"
  grep -qxF -- '- **Source:** new' "$n/prompt.md"
  grep -qxF '**Decisions/risks:** <risks>' "$n/prompt.md"
  run "$REPO_ROOT/bin/vibe" queue new "$r" feat-x 'it works' Again.
  [ "$status" -ne 0 ]
  [[ "$output" == *"feat-x is queued"* ]] || false
  [ "$(qnew | wc -l | tr -d ' ')" = 1 ]
}

# shellcheck disable=SC2016  # Markdown backticks, not expansions
@test "vibe queue roadmap: without --full each item is its title, a long one cut at 80; a bad flag is refused" {
  local r long
  r="$(make_repo proj)"
  long="$(printf 'x%.0s' {1..90})"
  printf -- '- [ ] **Item one** — do it.\n      Done when `make check` passes.\n- [ ] %s\n' "$long" >"$r/PROJECT_ROADMAP.md"
  git -C "$r" add PROJECT_ROADMAP.md && git -C "$r" commit -q -m roadmap && git -C "$r" push -q origin main
  run "$REPO_ROOT/bin/vibe" queue roadmap "$r"
  [ "$status" -eq 0 ]
  [ "$output" = "1: Item one"$'\n'"3: ${long:0:80}…" ]
  run "$REPO_ROOT/bin/vibe" queue roadmap --all "$r"
  [ "$status" -ne 0 ]
  [[ "$output" == *'usage: vibe queue roadmap [--full] <repo>'* ]] || false
}

# shellcheck disable=SC2016  # Markdown backticks, not expansions
@test "vibe queue roadmap --full: the open items of origin's PROJECT_ROADMAP.md with their line; new --line queues one" {
  local r n
  r="$(make_repo proj)"
  printf '# Roadmap\n\n## Items\n\n- [ ] **Item one** — do it.\n      Done when `make check` passes.\n- [x] **Old** — gone.\n- [ ] Item two has no done-when.\n' >"$r/PROJECT_ROADMAP.md"
  git -C "$r" add PROJECT_ROADMAP.md && git -C "$r" commit -q -m roadmap && git -C "$r" push -q origin main
  printf '# Roadmap\n\n- [ ] **Local only** — not pushed.\n' >"$r/PROJECT_ROADMAP.md"
  git -C "$r" commit -q -am local
  run "$REPO_ROOT/bin/vibe" queue roadmap --full "$r"
  [ "$status" -eq 0 ]
  [[ "$output" == *'5: **Item one** '*'Done when `make check` passes.'$'\n''8: Item two has no done-when.'* ]] || false
  [[ "$output" != *'Local only'* ]] || false
  run "$REPO_ROOT/bin/vibe" queue new --line 8 "$r" item-two
  [ "$status" -eq 1 ]
  [[ "$output" == *'no done-when'* ]] || false
  run "$REPO_ROOT/bin/vibe" queue new --line 5 "$r" item-one
  [ "$status" -eq 0 ]
  n="$(qnew)"
  no_slot "$n/prompt.md"
  grep -qxF -- '- **Source:** `PROJECT_ROADMAP.md:5`' "$n/prompt.md"
  grep -qxF -- '- **Done when:** `make check` passes.' "$n/prompt.md"
  grep -qx 'context=Item one' "$n/job"
}

# optin REPO JOB — REPO opts into the catalogue JOB, committed.
optin() {
  mkdir -p "$1/.vibe-jobs"
  printf -- '---\n---\n\nCheck it.\n' >"$1/.vibe-jobs/$2.md"
  git -C "$1" add .vibe-jobs && git -C "$1" commit -q -m "opt in $2"
}

@test "vibe job reset and route reset: the fails file goes; the page shows Reset only for a stopped job" {
  local r f="$Q/jobs/proj/codebase-health/fails"
  r="$(make_repo proj)"
  optin "$r" codebase-health
  "$REPO_ROOT/bin/vibe" queue page
  grep -qF "<div class=\"jacts\" data-repo=\"$r\" data-job=\"codebase-health\"><button data-act=\"run\">Run</button><button data-act=\"skip\">Skip</button></div>" "$Q/web/index.html"
  mkdir -p "${f%/*}" && echo 2 >"$f"
  "$REPO_ROOT/bin/vibe" queue page
  grep -qF "<td>stopped</td><td><div class=\"jacts\" data-repo=\"$r\" data-job=\"codebase-health\"><button data-act=\"run\">Run</button><button data-act=\"reset\">Reset</button></div>" "$Q/web/index.html"
  run "$REPO_ROOT/bin/vibe" job list "$r"
  [[ "$output" == *"vibe job reset proj codebase-health"* ]] || false
  run "$REPO_ROOT/bin/vibe" job reset proj codebase-health
  [ "$status" -eq 0 ]
  [ ! -e "$f" ]
  echo 2 >"$f"
  run act reset "{\"repo\": \"$r\", \"job\": \"codebase-health\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ ! -e "$f" ]
  run act reset "{\"repo\": \"$r\", \"job\": \"../x\"}"
  [ "${lines[1]}" = 400 ]
}

@test "routes skip and skip-undo: the state file, and the page shows Skip, then Undo; a bad job is 400" {
  local r f="$Q/jobs/proj/codebase-health"
  r="$(make_repo proj)"
  optin "$r" codebase-health
  "$REPO_ROOT/bin/vibe" queue page
  grep -qF "<td><div class=\"jacts\" data-repo=\"$r\" data-job=\"codebase-health\"><button data-act=\"run\">Run</button><button data-act=\"skip\">Skip</button></div>" "$Q/web/index.html"
  run act skip "{\"repo\": \"$r\", \"job\": \"codebase-health\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ -s "$f/skip" ]
  eventually grep -qF "<td>skips next run</td><td><div class=\"jacts\" data-repo=\"$r\" data-job=\"codebase-health\"><button data-act=\"run\">Run</button><button data-act=\"skip-undo\">Undo</button></div>" "$Q/web/index.html"
  run act skip-undo "{\"repo\": \"$r\", \"job\": \"codebase-health\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ ! -e "$f/skip" ]
  eventually grep -qF "<td><div class=\"jacts\" data-repo=\"$r\" data-job=\"codebase-health\"><button data-act=\"run\">Run</button><button data-act=\"skip\">Skip</button></div>" "$Q/web/index.html"
  run act skip "{\"repo\": \"$r\", \"job\": \"../x\"}"
  [ "${lines[1]}" = 400 ]
}

@test "route run: one recurring job queued now" {
  local r
  r="$(make_repo proj)"
  optin "$r" codebase-health
  run act run "{\"repo\": \"$r\", \"job\": \"codebase-health\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx branch=jobs/codebase-health "$(qnew)/job"
  grep -qx recurring=codebase-health "$(qnew)/job"
}

# shellcheck disable=SC2016  # a literal $PWD in the prompt
@test "vibe queue new --opt-in: a new job on opt-in-<job> that runs vibe job add; refuses an unknown or opted-in job" {
  local r n
  r="$(make_repo proj)"
  run "$REPO_ROOT/bin/vibe" queue new --opt-in sota-digest "$r"
  [ "$status" -eq 0 ]
  n="$(qnew)"
  grep -qx branch=opt-in-sota-digest "$n/job"
  grep -qF 'vibe job add "$PWD" sota-digest' "$n/prompt.md"
  no_slot "$n/prompt.md"
  run "$REPO_ROOT/bin/vibe" queue new --opt-in nosuch "$r"
  [ "$status" -eq 1 ]
  [[ "$output" == *"no recurring job 'nosuch'"* ]] || false
  optin "$r" codebase-health
  run "$REPO_ROOT/bin/vibe" queue new --opt-in codebase-health "$r"
  [ "$status" -eq 1 ]
  [[ "$output" == *'already has'* ]] || false
}

# shellcheck disable=SC2016  # Markdown backticks, not expansions
@test "vibe queue new --line: takes the item you listed, at its line on origin now; refuses one changed since" {
  local r n
  r="$(make_repo proj)"
  printf -- '- [ ] **A** — a. Done when `a` passes.\n- [ ] **B** — b. Done when `b` passes.\n' >"$r/PROJECT_ROADMAP.md"
  git -C "$r" add PROJECT_ROADMAP.md && git -C "$r" commit -q -m roadmap && git -C "$r" push -q origin main
  run "$REPO_ROOT/bin/vibe" queue roadmap --full "$r"
  [[ "$output" == *'1: **A** '*'2: **B** '* ]] || false
  # A merged PR deletes the finished item A: B moves up to line 1.
  printf -- '- [ ] **B** — b. Done when `b` passes.\n' >"$r/PROJECT_ROADMAP.md"
  git -C "$r" commit -q -am "drop A" && git -C "$r" push -q origin main
  run "$REPO_ROOT/bin/vibe" queue new --line 2 "$r" item-b
  [ "$status" -eq 0 ]
  n="$(qnew)"
  grep -qx 'context=B' "$n/job"
  grep -qxF -- '- **Source:** `PROJECT_ROADMAP.md:1`' "$n/prompt.md"
  printf -- '- [ ] **B** — b, changed. Done when `b` passes.\n' >"$r/PROJECT_ROADMAP.md"
  git -C "$r" commit -q -am "change B" && git -C "$r" push -q origin main
  run "$REPO_ROOT/bin/vibe" queue new --line 2 "$r" item-b2
  [ "$status" -eq 1 ]
  [[ "$output" == *'changed or left origin'* ]] || false
  [ "$(qnew | wc -l | tr -d ' ')" = 1 ]
}

# shellcheck disable=SC2016  # the stub's own $i and $(seq)
@test "routes: a long output keeps its first and its last lines" {
  printf '#!/bin/sh\nfor i in $(seq 1 400); do printf "Line %%03d %%070d\\n" "$i" 0; done\n' >"$STUBS/systemctl"
  run act restart '{}'
  [[ "${lines[0]}" == *'"out": "Line 001 '* ]] || false
  [[ "${lines[0]}" == *'Line 400 '* ]] || false
  [[ "${lines[0]}" != *'Line 200 '* ]] || false
}

@test "queue.conf: a trailing # comment, as in the docs, is no part of the value" {
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  printf 'slots=2   # two\nweb_port=%s      # the page endpoint\nweb_login=me@example.com   # your login\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  web_start
  run curl -s -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/whoami"
  [ "$output" = '{"login": "me@example.com"}' ]
  run "$REPO_ROOT/bin/vibe" queue status
  [[ "${lines[0]}" == *"· 2 slots" ]] || false
}

@test "route retry: a failed review round comes back as an agent job: no review= or follow=, the base job's timeout" {
  local n
  qjob "$ID" "done"
  echo timeout=3h >>"$Q/queue/$ID/job"
  qjob "$ID-review1" failed
  printf 'timeout=1h\nfollow=1\nreview=1\n' >>"$Q/queue/$ID-review1/job"
  run act retry "{\"id\": \"$ID-review1\"}"
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  n="$(find "$Q/queue" -mindepth 1 -maxdepth 1 ! -name "$ID")"
  grep -qx timeout=3h "$n/job"
  run grep -cE '^(review|follow|timeout=1h)' "$n/job"
  [ "$output" = 0 ]
}

@test "queue.conf: after=review with a trailing # comment still reviews; the card shows No review" {
  printf 'web_port=%s\nweb_login=me@example.com\nafter=review   # review every job\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  qjob "$ID"
  "$REPO_ROOT/bin/vibe" queue page
  grep -q 'data-act="noreview"' "$Q/web/index.html"
  printf 'web_port=%s\nweb_login=me@example.com\nafter=   # off\n' "$PORT" >"$XDG_CONFIG_HOME/vibe/queue.conf"
  "$REPO_ROOT/bin/vibe" queue page
  run grep -c 'data-act="noreview"' "$Q/web/index.html"
  [ "$output" = 0 ]
}

@test "a queued verify step shows no Skip review" {
  qjob "$ID"
  printf 'after=code,app\nreview=verify\n' >>"$Q/queue/$ID/job"
  "$REPO_ROOT/bin/vibe" queue page
  run grep -c 'data-act="noreview"' "$Q/web/index.html"
  [ "$output" = 0 ]
}

@test "route gpu-cancel: the GPU run goes; the job ends failed with no follow-up; the card asks for a second tap" {
  local g
  qjob "$ID" gpu
  g="$("$REPO_ROOT/bin/gpu-queue" submit --name x --dir "$BATS_TEST_TMPDIR" --then "$REPO_ROOT/bin/vibe queue follow $Q/queue/$ID" -- true)"
  echo "$g" >"$Q/queue/$ID/gpu-job"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q "data-gpu=\"$g\"><button data-act=\"gpu-cancel\" data-confirm>" "$Q/web/index.html"
  run act gpu-cancel '{"gpu": "../x"}'
  [ "${lines[1]}" = 400 ]
  run act gpu-cancel "{\"gpu\": \"$g\"}"
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  [ "$(cat "$Q/queue/$ID/status")" = failed ]
  [ "$(cat "$Q/queue/$ID/note")" = "GPU run cancelled" ]
  [ ! -e "$Q/queue/$ID-gpu" ]
}

@test "route server-restart: systemctl restarts claude-rc@<name>; a glob or option is 400; a Restart per unit file" {
  local u="$XDG_CONFIG_HOME/systemd/user"
  run act server-restart '{"server": "agentic-dev-toolkit"}'
  [ "${lines[1]}" = 200 ]
  grep -qx -- '--user restart claude-rc@agentic-dev-toolkit' "$STUBS/systemctl.log"
  for body in '{"server": "*"}' '{"server": "-x"}' '{"server": "a b"}' '{}'; do
    run act server-restart "$body"
    [ "${lines[1]}" = 400 ]
  done
  [ "$(grep -c restart "$STUBS/systemctl.log")" = 1 ]
  # The servers: an instance unit file in the user dir or a *.wants/ of it, each once; the template is none.
  mkdir -p "$u/default.target.wants"
  touch "$u/claude-rc@.service" "$u/claude-rc@thesis.service"
  ln -s "$u/claude-rc@thesis.service" "$u/default.target.wants/claude-rc@thesis.service"
  ln -s "$u/claude-rc@.service" "$u/default.target.wants/claude-rc@agentic-dev-toolkit.service"
  run "$REPO_ROOT/bin/vibe" queue page
  [ "$(grep -o '<code>[^<]*</code></b><p></p></div><div class="jacts" data-server="[^"]*"><button data-act="server-restart" data-confirm>Restart</button>' "$Q/web/index.html" | sed 's/.*data-server="//; s/".*//' | paste -sd, -)" = agentic-dev-toolkit,thesis ]
}

@test "route server-remove and vibe server-remove: systemctl disables and stops, the unit symlink goes, a drop-in dir and a real unit file stay; the page has a Remove per server" {
  local u="$XDG_CONFIG_HOME/systemd/user" src="$BATS_TEST_TMPDIR/unit-src"
  mkdir -p "$u/claude-rc@thesis.service.d" "$src"
  touch "$src/claude-rc@thesis.service" "$u/claude-rc@other.service" "$u/claude-rc@thesis.service.d/override.conf"
  ln -s "$src/claude-rc@thesis.service" "$u/claude-rc@thesis.service"
  run "$REPO_ROOT/bin/vibe" queue page
  grep -qF '<button data-act="server-restart" data-confirm>Restart</button><button data-act="server-remove" data-confirm>Remove</button>' "$Q/web/index.html"
  grep -qF 'data-server="thesis"' "$Q/web/index.html"
  # A failed disable leaves the link: the server is not half removed.
  cp "$STUBS/systemctl" "$STUBS/systemctl.ok"
  printf '#!/bin/sh\nexit 1\n' >"$STUBS/systemctl"
  run "$REPO_ROOT/bin/vibe" server-remove thesis
  [ "$status" -ne 0 ]
  [ -L "$u/claude-rc@thesis.service" ]
  mv "$STUBS/systemctl.ok" "$STUBS/systemctl"
  run act server-remove '{"server": "thesis"}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'* ]] || false
  grep -qx -- '--user disable --now claude-rc@thesis' "$STUBS/systemctl.log"
  [ ! -e "$u/claude-rc@thesis.service" ]
  [ ! -L "$u/claude-rc@thesis.service" ]
  [ -f "$u/claude-rc@thesis.service.d/override.conf" ]
  [ -f "$src/claude-rc@thesis.service" ]
  eventually page_lacks 'data-server="thesis"'
  # A unit file that is no symlink stays; a name with no unit file is refused before systemctl runs.
  run "$REPO_ROOT/bin/vibe" server-remove other
  [ "$status" -eq 0 ]
  [[ "$output" == *"not a symlink: kept"* ]] || false
  [ -f "$u/claude-rc@other.service" ]
  : >"$STUBS/systemctl.log"
  run act server-remove '{"server": "nosuch"}'
  [[ "${lines[0]}" == *'"code": 1'*"no claude-rc@nosuch unit file"* ]] || false
  [ ! -s "$STUBS/systemctl.log" ]
  for body in '{"server": "*"}' '{"server": "-x"}' '{"server": "a b"}' '{"server": "../x"}' '{}'; do
    run act server-remove "$body"
    [ "${lines[1]}" = 400 ]
  done
}

@test "vibe server-remove: an empty or missing name, or a name with no unit file, is refused before systemctl runs" {
  local n
  for n in "" nosuch; do
    run "$REPO_ROOT/bin/vibe" server-remove "$n"
    [ "$status" -ne 0 ]
  done
  run "$REPO_ROOT/bin/vibe" server-remove
  [ "$status" -ne 0 ]
  [ ! -s "$STUBS/systemctl.log" ]
}

# get PATH [CURL ARG...] — a read by the right login: the body, then the HTTP code.
get() {
  local p="$1"
  shift
  req GET "$p" -H 'Tailscale-User-Login: me@example.com' "$@"
}

@test "route job/<id>/<file>: only the listed files, as plain text; the log's tail; no ../, other file or symlink" {
  local d="$Q/queue/$ID"
  qjob "$ID" "done"
  echo "# the report" >"$d/report.md"
  echo "gate ok" >"$d/gate.log"
  ln -s "$d/job" "$d/pr.md"
  python3 -c 'import sys; [print("line %06d %s" % (i, "x" * 90)) for i in range(2000)]' >"$d/log"
  run get "/queue/api/job/$ID/report.md"
  [ "${lines[0]}" = "# the report" ]
  [ "${lines[1]}" = 200 ]
  run curl -s -D - -o /dev/null -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/job/$ID/gate.log"
  [[ "$output" == *"Content-Type: text/plain; charset=utf-8"*"X-Content-Type-Options: nosniff"* ]] || false
  run get "/job/$ID/log"
  [ "${lines[2000 - 1]-}" = "" ] # the tail only
  [[ "$output" == *$'\nline 001999 '*$'\n200' ]] || false
  [ "${#output}" -le 65540 ]
  for p in "job/$ID/job" "job/$ID/pr.md" "job/$ID/../$ID/note" "job/$ID/.." "job/../queue/$ID/note" "job/$ID/missing/note"; do
    run get "/queue/api/$p" --path-as-is
    [[ "$output" == *$'\n404' ]] || false
  done
  run req GET "/job/$ID/report.md"
  [ "${lines[1]}" = 403 ]
  run "$REPO_ROOT/bin/vibe" queue page
  grep -q "href=\"/queue/api/job/$ID/report.md\">Report</a>" "$Q/web/index.html"
  grep -q "href=\"/queue/api/job/$ID/log\">Full log</a>" "$Q/web/index.html"
}

@test "route job/<id>/tool.log, out/report.md, out/files: the log's tail, the report, the file list; a link out of the job dir is 404" {
  local d="$Q/queue/$ID"
  qjob "$ID" running
  printf 'tool=kapso\n' >>"$d/job"
  python3 -c 'import sys; [print("step %06d %s" % (i, "x" * 90)) for i in range(2000)]' >"$d/tool.log"
  run get "/queue/api/job/$ID/tool.log"
  [[ "$output" == *$'\nstep 001999 '*$'\n200' ]] || false
  [ "${#output}" -le 65540 ]
  mkdir -p "$d/out/files/sub" "$BATS_TEST_TMPDIR/secret"
  echo "# Tool report" >"$d/out/report.md"
  echo a,b >"$d/out/files/table.csv"
  echo x >"$d/out/files/sub/b.txt"
  run get "/queue/api/job/$ID/out/report.md"
  [ "${lines[0]}" = "# Tool report" ]
  run get "/queue/api/job/$ID/out/files/"
  [ "$output" = "$(printf 'table.csv\nsub/b.txt\n\n200')" ]
  # A name that is not UTF-8 (Linux; APFS refuses it): a ? in the list, not a dropped connection.
  if touch "$d/out/files/caf$(printf '\351').txt" 2>/dev/null; then
    run get "/queue/api/job/$ID/out/files/"
    [ "${lines[0]}" = "caf?.txt" ]
    [ "${lines[3]}" = 200 ]
    rm "$d/out/files/caf"*
  fi
  # gate.log is no log tail: the first line, the command, stays.
  { echo '$ make test' && python3 -c 'print("x" * 100000)'; } >"$d/gate.log"
  run get "/queue/api/job/$ID/gate.log"
  [ "${lines[0]}" = '$ make test' ]
  "$REPO_ROOT/bin/vibe" queue page
  grep -q "href=\"/queue/api/job/$ID/tool.log\">Tool log</a>" "$Q/web/index.html"
  grep -q "href=\"/queue/api/job/$ID/out/report.md\">Tool report</a>" "$Q/web/index.html"
  grep -q "href=\"/queue/api/job/$ID/out/files\">Output files</a>" "$Q/web/index.html"
  echo hidden >"$BATS_TEST_TMPDIR/secret/report.md"
  rm -rf "$d/out/files"
  ln -s "$BATS_TEST_TMPDIR/secret" "$d/out/files"
  for p in out/files out/job out/report.md/x; do
    run get "/queue/api/job/$ID/$p"
    [[ "$output" == *$'\n404' ]] || false
  done
  rm -rf "$d/out"
  ln -s "$BATS_TEST_TMPDIR/secret" "$d/out"
  run get "/queue/api/job/$ID/out/report.md"
  [[ "$output" == *$'\n404' ]] || false
}

# shellcheck disable=SC2016  # literal JSON
@test "route job/<id>/activity: the last 5 agent texts and 5 tool calls of the stream-json log, newest first; no subagent; no log or a link is 404" {
  local d="$Q/queue/$ID" i
  qjob "$ID" running
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")" && wait "$(cat "$BATS_TEST_TMPDIR/web.pid")" || true
  TZ=UTC web_start
  run get "/job/$ID/activity"
  [ "${lines[1]}" = 404 ]
  {
    echo 'not json'
    printf '{"type":"system","subtype":"init"}\n'
    for i in 1 2 3 4 5 6; do
      printf '{"type":"assistant","timestamp":"2026-11-17T09:0%s:30.000Z","parent_tool_use_id":null,"message":{"content":[{"type":"thinking","thinking":"x"},{"type":"text","text":"Text  %s\\nmore"},{"type":"tool_use","name":"Bash","input":{"command":"make t%s","description":""}}]}}\n' "$i" "$i" "$i"
      printf '{"type":"user","message":{"content":[{"type":"tool_result","content":"out %s"}]}}\n' "$i"
    done
    printf '{"type":"assistant","timestamp":"2026-11-17T09:07:00.000Z","parent_tool_use_id":"tu_1","message":{"content":[{"type":"text","text":"Sub text"},{"type":"tool_use","name":"Read","input":{"file_path":"/sub"}}]}}\n'
    printf '{"type":"assistant","timestamp":"2026-11-17T09:08:00.000Z","message":{"content":[{"type":"tool_use","name":"Edit","input":{"file_path":"bin/vibe","description":"Fix the gate"}}]}}\n'
  } >"$d/log"
  run get "/job/$ID/activity"
  [ "${lines[1]}" = 200 ]
  run python3 -c 'import json, sys; print("|".join("%s %s %s" % (r["time"], r["kind"], r["text"]) for r in json.loads(sys.argv[1])))' "${lines[0]}"
  [ "$output" = '09:08 Edit Fix the gate|09:06 Bash make t6|09:06 Agent Text 6 more|09:05 Bash make t5|09:05 Agent Text 5 more|09:04 Bash make t4|09:04 Agent Text 4 more|09:03 Bash make t3|09:03 Agent Text 3 more|09:02 Agent Text 2 more' ]
  mv "$d/log" "$d/log.real" && ln -s "$d/log.real" "$d/log"
  run get "/job/$ID/activity"
  [ "${lines[1]}" = 404 ]
}

@test "vibe-web: no route the page dropped is left in ROUTES; a post to one is 404" {
  local r
  run python3 -c 'import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("vw", sys.argv[1]); m = importlib.util.module_from_spec(importlib.util.spec_from_loader("vw", l)); l.exec_module(m)
print(" ".join(sorted(m.ROUTES)))' "$REPO_ROOT/bin/vibe-web"
  [ "$status" -eq 0 ]
  [ "$output" = 'answer archive cancel conf feature-archive feature-ready gpu-cancel hold noreview now pause reset restart resume retry run server-remove server-restart skip skip-undo start steer stop unlimit' ]
  for r in fix merge-order new roadmap roadmap-new opt-in triage servers worktrees worktree-remove sync update-toolkit; do
    run act "$r" '{"id": "20261104-080000-proj-task", "repo": "/x", "pr": "https://github.com/o/p/pull/1", "text": "x"}'
    [ "${lines[1]}" = 404 ]
  done
  [ ! -e "$Q/actions.log" ]
}

@test "route job/<id>/<file>?html: a .md through pandoc under the API's CSP; without pandoc escaped; other files stay text" {
  local d="$Q/queue/$ID" bin="$BATS_TEST_TMPDIR/nopandoc"
  qjob "$ID" "done"
  printf '# the report\n\n<i>raw</i> **bold**\n' >"$d/report.md"
  echo "gate ok" >"$d/gate.log"
  run get "/queue/api/job/$ID/report.md?html"
  [[ "$output" == *'<h1>the report</h1>'*'<strong>bold</strong>'*$'\n200' ]] || false
  run curl -s -D - -o /dev/null -H 'Tailscale-User-Login: me@example.com' "http://127.0.0.1:$PORT/job/$ID/report.md?html"
  [[ "$output" == *"Content-Type: text/html; charset=utf-8"*"nosniff"*"Content-Security-Policy: default-src 'none'"* ]] || false
  run get "/job/$ID/gate.log?html"
  [ "${lines[0]}" = "gate ok" ]
  run req GET "/job/$ID/report.md?html"
  [ "${lines[1]}" = 403 ]
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")"
  mkdir -p "$bin"
  printf '#!/bin/sh\nexit 1\n' >"$bin/pandoc"
  chmod +x "$bin/pandoc"
  PATH="$bin:$PATH" web_start
  run get "/job/$ID/report.md?html"
  [[ "$output" == '<pre># the report'*'&lt;i&gt;raw&lt;/i&gt; **bold**'*'</pre>'$'\n200' ]] || false
}

@test "routes: output that is not UTF-8 still gets a reply and a log line" {
  printf '#!/bin/sh\nprintf "bad \\377 byte\\n"\n' >"$STUBS/systemctl"
  run act restart '{}'
  [ "${lines[1]}" = 200 ]
  [[ "${lines[0]}" == *'"code": 0'*'bad '?'ufffd byte'* ]] || false
  grep -q $'\tsystemctl --user restart vibe-queue\t0$' "$Q/actions.log"
}

@test "extension routes: a vibe argv with ARGS slots is a route; a built-in act, another program or an unknown slot is skipped with a log line" {
  local x="$BATS_TEST_TMPDIR/ext/kard/kard"
  mkdir -p "${x%/*}"
  # shellcheck disable=SC2016 # the stub's own $1
  printf '%s\n' '#!/bin/sh' '[ "$1" = describe ] || exit 0' 'echo "route kard-go vibe queue pause"' 'echo "route stop vibe queue cancel {id}"' \
    'echo "route shx sh -c {id}"' 'echo "route badkey vibe queue stop {nokey}"' >"$x"
  chmod +x "$x" && echo "$x" >"$XDG_CONFIG_HOME/vibe/extensions"
  kill "$(cat "$BATS_TEST_TMPDIR/web.pid")"
  web_start
  run act kard-go '{}'
  [ "${lines[1]}" = 200 ]
  grep -q $'\tvibe queue pause\t' "$Q/actions.log"
  run act stop "{\"id\": \"$ID\"}"
  grep -q $'\tvibe queue stop '"$ID"$'\t' "$Q/actions.log"
  for r in shx badkey; do
    run act "$r" "{\"id\": \"$ID\"}"
    [ "${lines[1]}" = 404 ]
  done
  [ "$(grep -c '^vibe-web: route skipped: ' "$BATS_TEST_TMPDIR/web.log")" = 3 ]
}
