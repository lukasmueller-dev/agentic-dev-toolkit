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

Milestones 1 and 2 of `SPEC.md` are done. `job_requeue` queues a faulted job or round again and writes `fault`. `queue_order` starts no job while `fault` exists. `env_pass` runs the preflight (`env_check`, `claude/vibe-preflight.sh`) and the test call (`env_call`), and deletes `fault` when they pass. Tests: `fault:` in `tests/vibe-queue.bats`. `docs/vibe-queue.md` describes what the runner does with `fault`.

## Next action

Build milestone 3 of `SPEC.md`:

- The breaker: `paused` after 3 quick failures.
- `warn` and `fault` in `vibe queue state` (schema) and `vibe queue wait`.
- The `dev-queue-babysit` rule.
- The full `limit`/`fault` contract in `docs/vibe-queue.md`.

## Blockers

None.

## Gotchas (unpromoted)

- The real token file `~/.config/vibe/claude-token` exists on the workstation (mode 600). Tests use a stub file under `$BATS_TEST_TMPDIR`, never the real one.
- A result event does not always start with `"type":"result"`: grep the key anywhere in the line, as `job_result` does.
- A stub `claude` must answer `auth status` before it writes `claude.log`; else line-count assertions break. `stub_preflight` (tests/helper.bash) stubs `df`.
- The runner checks on its first pass: a test that keeps a `fault` must make the stub test call fail (`fail_call`).
- The warnings of milestone 3 can go in `claude/vibe-preflight.sh` as `warn <text>` lines; `env_check` reads only `fault ` lines.
