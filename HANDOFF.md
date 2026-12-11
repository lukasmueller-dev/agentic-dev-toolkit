# Handoff — agentic-dev-toolkit / env-faults

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `env-faults`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/env-faults
- **Last updated:** 2026-12-11 · turing

## State

Milestone 1 of `SPEC.md` is done. `claude/vibe-fault.sh` classifies a log, and `bin/vibe` reads the usage limit through it (`agent_fault`). The three adapters export the token file. Both settings baselines deny reads of the token file. Tests: `tests/vibe-fault.bats`.

## Next action

Build milestone 2 of `SPEC.md`, the runner:

- Requeue a faulted job and write the `fault` file.
- Start no job while the `fault` file exists.
- Run a faulted review or verify round again.
- Run the preflight before a start.
- Delete `fault` after the preflight and a test call pass.

## Blockers

None.

## Gotchas (unpromoted)

- The real token file `~/.config/vibe/claude-token` exists on the workstation (mode 600). Tests use a stub file under `$BATS_TEST_TMPDIR`, never the real one.
- `job_run` drops a `fault` line from `agent_fault` (a `shortcut:` comment marks it): milestone 2 replaces that `case`.
- A result event does not always start with `"type":"result"`: grep the key anywhere in the line, as `job_result` does.
