#!/usr/bin/env bats
#
# gemini/vibe-job.sh — the flags and the fence it gives agy, the prompt as one stream-json
# message, and the steer FIFO. A stub `agy` logs its arguments and each stdin line.

load helper

JOB="$REPO_ROOT/gemini/vibe-job.sh"

setup() {
  S="$BATS_TEST_TMPDIR"
  mkdir -p "$S/bin" "$S/job"
  git init -q "$S/wt"
  unset VIBE_JOB_READ VIBE_STEER # inside a queue job the runner sets them
  cat >"$S/bin/agy" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" >"$S/args"
echo '{"event":"init","init":{}}'
while IFS= read -r m; do
  printf '%s\n' "\$m" >>"$S/stdin"
  echo '{"event":"result","result":{"status":"SUCCESS"}}'
done
EOF
  chmod +x "$S/bin/agy"
  PATH="$S/bin:$PATH"
  printf 'line one\nline "two"\n' >"$S/prompt.md"
}

# value FLAG — the argument after FLAG in the last agy call.
value() { grep -x -A1 -- "$1" "$S/args" | tail -n 1; }

@test "gemini job: sandbox flags, a write fence from the job env, the prompt as one message" {
  run env -u VIBE_JOB_DIR bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"VIBE_JOB_DIR"* ]] || false
  [ ! -e "$S/args" ]

  VIBE_JOB_DIR="$S/job" VIBE_JOB_READ="$S/ro::$S/my state:" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md" high conv-1
  [ "$status" -eq 0 ]
  [[ "$output" == *'"event":"result"'* ]] || false
  [[ "$(tr '\n' ' ' <"$S/args")" == "--mode accept-edits --sandbox --settings "*" --input-format stream-json --output-format stream-json --model m-1 --effort high --conversation conv-1 " ]] || false
  value --settings | jq -e --arg s "$S" --arg w "$(cd -P "$S/wt" && pwd)" '.toolPermission == "proceed-in-sandbox"
    and .permissions.allow == ["write_file(\($s)/job)", "read_file(\($s)/ro)", "read_file(\($s)/my state)"]
    and .permissions.deny == ["write_file(\($w)/.git)", "write_file(\($s)/ro)", "write_file(\($s)/my state)",
      "command(sudo)", "command(gh pr merge)", "command(gh pr ready)", "command(runpodctl)", "command(vastai)"]'
  [ "$(jq -r '.event + "|" + .message.content' "$S/stdin")" = $'user|line one\nline "two"' ]

  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  run grep -E -- '--(model|effort|conversation)' "$S/args"
  [ "$status" -ne 0 ]
  value --settings | jq -e --arg s "$S" '.permissions.allow == ["write_file(\($s)/job)"]'
}

@test "gemini job: the .git deny holds the physical path of a linked WORKTREE" {
  ln -s wt "$S/link"
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/link" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg w "$(cd -P "$S/wt" && pwd)" '.permissions.deny[0] == "write_file(\($w)/.git)"'
}

@test "gemini job: a worktree with a submodule starts no agy" {
  git -C "$S/wt" update-index --add --cacheinfo 160000,1111111111111111111111111111111111111111,sub
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"has a submodule"* ]] || false
  [ ! -e "$S/args" ]
}

@test "gemini job: --effort comes only with argument 5, --conversation only with argument 6" {
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md" high
  [ "$status" -eq 0 ]
  [ "$(value --effort)" = high ]
  run grep -x -- '--conversation' "$S/args"
  [ "$status" -ne 0 ]

  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md" "" conv-1
  [ "$status" -eq 0 ]
  [ "$(value --conversation)" = conv-1 ]
  run grep -x -- '--effort' "$S/args"
  [ "$status" -ne 0 ]
}

@test "gemini job: no call holds --dangerously-skip-permissions" {
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md" high conv-1
  [ "$status" -eq 0 ]
  run grep -- '--dangerously' "$S/args"
  [ "$status" -ne 0 ]

  mkfifo "$S/steer"
  VIBE_STEER="$S/steer" VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md"
  [ "$status" -eq 0 ]
  run grep -- '--dangerously' "$S/args"
  [ "$status" -ne 0 ]
}

@test "gemini job: a text in the steer FIFO is one more user message; the result row ends the input" {
  mkfifo "$S/steer"
  exec 9<>"$S/steer" # a text that waits in the FIFO: it comes before the empty text of the first result row
  printf 'try a "smaller"\\\nstep\0' >&9
  VIBE_STEER="$S/steer" VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md"
  exec 9>&-
  [ "$status" -eq 0 ]
  [ "$(grep -c '' "$S/stdin")" = 2 ]
  jq -es '.[1] == {event: "user", message: {content: "try a \"smaller\"\\\nstep"}}' "$S/stdin"
  [ "$(grep -c '"event":"result"' <<<"$output")" = 2 ]
  [ ! -e "$S/steer" ]
}

@test "gemini job: an agy that ends with no result row ends the run with its status" {
  local t
  t="$(command -v timeout || command -v gtimeout)" || skip "no timeout(1)"
  # It reads the prompt first: the input loop then waits on the FIFO.
  printf '#!/usr/bin/env bash\nIFS= read -r m\nexit 1\n' >"$S/bin/agy"
  mkfifo "$S/steer"
  VIBE_STEER="$S/steer" VIBE_JOB_DIR="$S/job" run "$t" 20 bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md"
  [ "$status" -eq 1 ]
  [ ! -e "$S/steer" ]
}

@test "gemini job: with no steer FIFO, agy takes the adapter's process, so a stop reaches it" {
  local p
  printf '#!/usr/bin/env bash\necho $$ >"%s"\n' "$S/pid" >"$S/bin/agy"
  VIBE_JOB_DIR="$S/job" bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md" 3>&- &
  p=$!
  wait "$p"
  [ "$(cat "$S/pid")" = "$p" ]
}
