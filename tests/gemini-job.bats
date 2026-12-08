#!/usr/bin/env bats
#
# gemini/vibe-job.sh — the flags and the fence it gives agy, the prompt as one stream-json
# message, and the steer FIFO. A stub `agy` logs its arguments and each stdin line.

load helper

JOB="$REPO_ROOT/gemini/vibe-job.sh"

setup() {
  S="$BATS_TEST_TMPDIR"
  mkdir -p "$S/bin" "$S/wt" "$S/job"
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

# settings — the JSON the last agy call got after --settings.
settings() { grep -x -A1 -- '--settings' "$S/args" | tail -n 1; }

@test "gemini job: sandbox flags, a write fence from the job env, the prompt as one message" {
  run env -u VIBE_JOB_DIR bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -ne 0 ]
  [[ "$output" == *"VIBE_JOB_DIR"* ]] || false
  [ ! -e "$S/args" ]

  VIBE_JOB_DIR="$S/job" VIBE_JOB_READ="$S/ro:$S/state" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md" high conv-1
  [ "$status" -eq 0 ]
  [[ "$output" == *'"event":"result"'* ]] || false
  [[ "$(tr '\n' ' ' <"$S/args")" == "--mode accept-edits --sandbox --settings "*" --input-format stream-json --output-format stream-json --model m-1 --effort high --conversation conv-1 " ]] || false
  settings | jq -e --arg s "$S" '.toolPermission == "proceed-in-sandbox"
    and .permissions.allow == ["write_file(\($s)/job)", "read_file(\($s)/ro)", "read_file(\($s)/state)"]
    and (.permissions.deny | index("write_file(\($s)/ro)") != null and index("write_file(\($s)/state)") != null
      and index("command(sudo)") != null)'
  [ "$(jq -r '.event + "|" + .message.content' "$S/stdin")" = $'user|line one\nline "two"' ]

  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  run grep -E -- '--(model|effort|conversation)' "$S/args"
  [ "$status" -ne 0 ]
  settings | jq -e --arg s "$S" '.permissions.allow == ["write_file(\($s)/job)"]'
}

@test "gemini job: a text in the steer FIFO is one more user message; the result row ends the input" {
  mkfifo "$S/steer"
  exec 9<>"$S/steer" # a text that waits in the FIFO: it comes before the empty text of the first result row
  printf 'try a "smaller" step\0' >&9
  VIBE_STEER="$S/steer" VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md"
  exec 9>&-
  [ "$status" -eq 0 ]
  [ "$(jq -r '.message.content' "$S/stdin" | tail -n 1)" = 'try a "smaller" step' ]
  [ "$(grep -c '' "$S/stdin")" = 2 ]
  [ "$(grep -c '"event":"result"' <<<"$output")" = 2 ]
  [ ! -e "$S/steer" ]
}
