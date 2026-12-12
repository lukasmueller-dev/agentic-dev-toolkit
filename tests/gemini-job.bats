#!/usr/bin/env bats
#
# gemini/vibe-job.sh — the flags and the fence it gives agy, the prompt as one stream-json
# message. A stub `agy` logs its arguments and each stdin line.

load helper

JOB="$REPO_ROOT/gemini/vibe-job.sh"

setup() {
  S="$BATS_TEST_TMPDIR"
  mkdir -p "$S/bin" "$S/job"
  git init -q "$S/wt"
  unset VIBE_JOB_READ # inside a queue job the runner sets it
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
  value --settings | jq -e --arg s "$S" '.toolPermission == "proceed-in-sandbox"
    and ([.permissions.allow[] | select(contains("/.git") or startswith("mcp(") | not)]
      == ["write_file(\($s)/job)", "read_file(\($s)/ro)", "read_file(\($s)/my state)"])
    and ([.permissions.deny[] | select(contains("/.git") | not)] == ["write_file(\($s)/ro)", "write_file(\($s)/my state)",
      "read_file(\($ENV.HOME)/.gemini/config/mcp_config.json)", "command(sudo)", "command(gh pr merge)", "command(gh pr ready)", "command(runpodctl)", "command(vastai)"])'
  [ "$(jq -r '.event + "|" + .message.content' "$S/stdin")" = $'user|line one\nline "two"' ]

  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  run grep -E -- '--(model|effort|conversation)' "$S/args"
  [ "$status" -ne 0 ]
  value --settings | jq -e --arg s "$S" '[.permissions.allow[] | select(contains("/.git") or startswith("mcp(") | not)] == ["write_file(\($s)/job)"]'
}

@test "gemini job: the mcp_config.json deny also holds the physical path of a symlinked file and of a symlinked HOME" {
  mkdir -p "$S/home/.gemini/config"
  echo '{}' >"$S/home/.gemini/real.json"
  ln -s ../real.json "$S/home/.gemini/config/mcp_config.json"
  ln -s home "$S/hl"
  HOME="$S/hl" VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg h "$S/hl" --arg p "$(cd -P "$S/home/.gemini" && pwd)/real.json" '
    [.permissions.deny[] | select(startswith("read_file("))] == (["\($h)/.gemini/config/mcp_config.json", $p] | unique | map("read_file(\(.))"))'
}

@test "gemini job: the .git deny holds the physical path of a linked WORKTREE" {
  ln -s wt "$S/link"
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/link" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg w "$(cd -P "$S/wt" && pwd)" '.permissions.deny[0] == "write_file(\($w)/.git)"'
}

@test "gemini job: a linked WORKTREE may commit: its git dirs are writable, their config, hooks and links are not" {
  git_env
  git -C "$S/wt" commit -q --allow-empty -m init
  git -C "$S/wt" worktree add -q "$S/lw"
  rm -rf "$S/wt/.git/hooks"
  VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/lw" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  [ -d "$S/wt/.git/hooks" ] # agy drops a deny rule whose path is missing
  value --settings | jq -e --arg s "$S" --arg c "$(cd -P "$S/wt/.git" && pwd)" --arg t "$(cd -P "$S/lw" && pwd)" '
    [.permissions.allow[] | select(startswith("mcp(") | not)] == ["write_file(\($s)/job)", "write_file(\($c))", "write_file(\($c)/worktrees/lw)"]
    and .permissions.deny[:8] == ["write_file(\($t)/.git)", "write_file(\($c)/config)", "write_file(\($c)/config.worktree)",
      "write_file(\($c)/hooks)", "write_file(\($c)/worktrees)", "write_file(\($c)/worktrees/lw/commondir)",
      "write_file(\($c)/worktrees/lw/gitdir)", "write_file(\($c)/worktrees/lw/config.worktree)"]'
}

@test "gemini job: a read folder that holds WORKTREE or the job dir gets no deny, so a file tool writes there" {
  local r
  r="$(cd -P "$S" && pwd)/state" # <state>/worktrees/<name> and <state>/agents/<id>, with <state> read-only
  git_env
  git -C "$S/wt" commit -q --allow-empty -m init
  git -C "$S/wt" worktree add -q "$r/worktrees/n1"
  VIBE_JOB_DIR="$r/agents/a1" VIBE_JOB_READ="$S/wt:$r:$r/agents" run bash "$JOB" "$r/worktrees/n1" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  value --settings | jq -e --arg s "$S" --arg r "$r" '.permissions.deny as $d | ($d | index("write_file(\($s)/wt)"))
    and ($d | index("write_file(\($r)/worktrees/n1/.git)")) and ([$d[] | select(startswith("write_file(\($r)"))]
      == ["write_file(\($r)/worktrees/n1/.git)"])'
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
}

@test "gemini job: --settings allows the named W&B read tools, no write tool and no wildcard; agy starts without WANDB_API_KEY" {
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$@" >"%s"\nenv >"%s"\n' "$S/args" "$S/env" >"$S/bin/agy"
  WANDB_API_KEY=real-key WANDB_ENTITY=lab VIBE_JOB_DIR="$S/job" run bash "$JOB" "$S/wt" proj-task "" "$S/prompt.md"
  [ "$status" -eq 0 ]
  value --settings | jq -e '[.permissions.allow[] | select(startswith("mcp("))] == (["query_wandb_tool", "probe_project_tool",
    "get_run_history_tool", "compare_runs_tool", "diagnose_run_tool", "summarize_evaluation_tool", "list_entities_tool",
    "infer_trace_schema_tool", "query_weave_traces_tool", "count_weave_traces_tool", "resolve_trace_roots_tool",
    "list_artifact_versions_tool", "get_artifact_details_tool", "compare_artifact_versions_tool", "list_registries_tool",
    "list_registry_collections_tool"] | map("mcp(wandb/\(.))"))'
  run grep -c '^WANDB_API_KEY=' "$S/env"
  [ "$output" = 0 ]
  grep -qx 'WANDB_ENTITY=lab' "$S/env" # only WANDB_API_KEY is removed; WANDB_ENTITY stays
}

@test "gemini job: agy takes the adapter's process, so a stop reaches it" {
  local p
  printf '#!/usr/bin/env bash\necho $$ >"%s"\n' "$S/pid" >"$S/bin/agy"
  VIBE_JOB_DIR="$S/job" bash "$JOB" "$S/wt" proj-task m-1 "$S/prompt.md" 3>&- &
  p=$!
  wait "$p"
  [ "$(cat "$S/pid")" = "$p" ]
}
