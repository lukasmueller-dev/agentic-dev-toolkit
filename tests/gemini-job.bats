#!/usr/bin/env bats
# gemini/vibe-job.sh against a stub `agy`: its arguments, its stdin, its steer FIFO.

setup() {
  load helper
  git_env
  unset VIBE_JOB_READ VIBE_STEER # this suite may run inside a queue job
  export VIBE_JOB_DIR="$BATS_TEST_TMPDIR/job"
  export STUBS="$BATS_TEST_TMPDIR/stubs"
  mkdir -p "$VIBE_JOB_DIR" "$STUBS"
  # With a FIFO at $VIBE_STEER the stub steers itself: two turns, two result events.
  cat >"$STUBS/agy" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" >"$STUBS/args"
IFS= read -r l && printf '%s\n' "$l" >"$STUBS/stdin"
if [ -p "${VIBE_STEER:-}" ]; then
  printf 'say "no"\\\nthen stop\0' >"$VIBE_STEER"
  echo '{"event":"result","turn":1}'
  IFS= read -r -t 10 l && printf '%s\n' "$l" >>"$STUBS/stdin"
fi
echo '{"event":"result","turn":2}'
# A quick return is the end of the input; a slow one is the read timeout.
s=$SECONDS
IFS= read -r -t 10 l && printf '%s\n' "$l" >>"$STUBS/stdin"
if [ $((SECONDS - s)) -lt 9 ]; then touch "$STUBS/closed"; fi
EOF
  chmod +x "$STUBS/agy"
  PATH="$STUBS:$PATH"
  repo="$(make_repo proj)"
  wt="$BATS_TEST_TMPDIR/wt" # a linked worktree: its git common dir is outside it
  git -C "$repo" worktree add -q -b task "$wt"
  prompt="$BATS_TEST_TMPDIR/prompt.md"
  printf 'Do "this".\nThen stop.\n' >"$prompt"
}

# job [EFFORT] [SESSION] — one run of the adapter on the worktree; MODEL is $model, else gem-x.
job() { run bash "$REPO_ROOT/gemini/vibe-job.sh" "$wt" proj-task "${model-gem-x}" "$prompt" "$@"; }
# steer_fifo — a FIFO at $VIBE_STEER for the next run.
steer_fifo() {
  export VIBE_STEER="$BATS_TEST_TMPDIR/steer"
  mkfifo "$VIBE_STEER"
}
# value FLAG — the argument after FLAG.
value() { awk -v f="$1" 'p == f { print; exit } { p = $0 }' "$STUBS/args"; }
# count ARG... — how many arguments equal one of ARG.
count() {
  local a e=()
  for a in "$@"; do e+=(-e "$a"); done
  grep -cx "${e[@]}" "$STUBS/args" || true
}

@test "gemini job: the prompt file reaches agy as one user event" {
  job
  [ "$status" -eq 0 ]
  [ "$(wc -l <"$STUBS/stdin")" -eq 1 ]
  jq -e --rawfile p "$prompt" '. == {event: "user", message: {content: $p}}' "$STUBS/stdin"
}

@test "gemini job: agy runs sandboxed, with the model and stream-json both ways" {
  job
  [ "$status" -eq 0 ]
  [ "$(count --sandbox)" = 1 ]
  [ "$(value --model)" = gem-x ]
  [ "$(value --input-format)" = stream-json ]
  [ "$(value --output-format)" = stream-json ]
}

@test "gemini job: an empty MODEL and a queue's Claude name take the Gemini default; EFFORT takes its base name" {
  local model
  for model in "" sonnet opus; do
    job
    [ "$status" -eq 0 ]
    [ "$(value --model)" = gemini-4-neon-high ]
    job low
    [ "$(value --model)" = gemini-4-neon ]
    [ "$(value --effort)" = low ]
  done
}

@test "gemini job: --settings allows the job dir, the git common dir and each VIBE_JOB_READ folder" {
  VIBE_JOB_READ="/opt/tool::/opt/more tools:" job
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg j "$VIBE_JOB_DIR" --arg g "$(cd -P "$repo/.git" && pwd)" \
    '.permissions.allow == ["write_file(\($j))", "write_file(\($g))", "read_file(/opt/tool)", "read_file(/opt/more tools)"]'
}

@test "gemini job: --settings denies writes to the git config, hooks, .git file and commondir" {
  job
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg g "$(cd -P "$repo/.git" && pwd)" --arg w "$(cd -P "$wt" && pwd)" \
    '.permissions.deny == ["write_file(\($g)/config)", "write_file(\($g)/hooks)",
      "write_file(\($w)/.git)", "write_file(\($g)/worktrees/wt/commondir)"]'
  # A main checkout: .git is the git dir, and a deny rule on it would stop each commit.
  wt="$repo" job
  [ "$status" -eq 0 ]
  value --settings | jq -e '.permissions.deny | length == 2'
}

@test "gemini job: --effort and --conversation come only with argument 5 or 6" {
  job
  [ "$status" -eq 0 ]
  [ "$(count --effort --conversation)" = 0 ]
  job high
  [ "$(value --effort)" = high ]
  [ "$(count --conversation)" = 0 ]
  job "" conv-1
  [ "$(value --conversation)" = conv-1 ]
  [ "$(count --effort)" = 0 ]
}

@test "gemini job: no call holds --dangerously-skip-permissions" {
  job high conv-1
  [ "$status" -eq 0 ]
  [ "$(count --dangerously-skip-permissions)" = 0 ]
  steer_fifo
  job
  [ "$status" -eq 0 ]
  [ "$(count --dangerously-skip-permissions)" = 0 ]
}

@test "gemini job: a text in the steer FIFO is a second user event; the last result ends the run" {
  steer_fifo
  job
  [ "$status" -eq 0 ]
  [ "$(wc -l <"$STUBS/stdin")" -eq 2 ]
  jq -es '.[1] == {event: "user", message: {content: "say \"no\"\\\nthen stop"}}' "$STUBS/stdin"
  [ -e "$STUBS/closed" ]
  [ "${lines[${#lines[@]} - 1]}" = '{"event":"result","turn":2}' ]
  [ ! -e "$VIBE_STEER" ]
}

@test "gemini job: an agy that ends with no result event ends the run with its status" {
  local t
  t="$(command -v timeout || command -v gtimeout)" || skip "no timeout(1)"
  # It reads the prompt first: the input loop then waits on the FIFO.
  printf '#!/usr/bin/env bash\nIFS= read -r l\nexit 1\n' >"$STUBS/agy"
  steer_fifo
  run "$t" 20 bash "$REPO_ROOT/gemini/vibe-job.sh" "$wt" proj-task gem-x "$prompt"
  [ "$status" -eq 1 ]
  [ ! -e "$VIBE_STEER" ]
}

@test "gemini job: with no steer FIFO, agy takes the adapter's process, so a stop reaches it" {
  local p
  cat >"$STUBS/agy" <<'EOF'
#!/usr/bin/env bash
echo $$ >"$STUBS/pid"
EOF
  bash "$REPO_ROOT/gemini/vibe-job.sh" "$wt" proj-task gem-x "$prompt" 3>&- &
  p=$!
  wait "$p"
  [ "$(cat "$STUBS/pid")" = "$p" ]
}
