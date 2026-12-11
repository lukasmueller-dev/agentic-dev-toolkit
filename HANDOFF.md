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

`SPEC.md` is written; no milestone is done.

## Next action

Milestone 1 of `SPEC.md`: token and classifier — done when bats tests pass for the token with and without the file (stub `claude`), one log fixture per pattern plus a clean log, and the existing usage-limit tests.

## Blockers

None.

## Gotchas (unpromoted)

- The real token file `~/.config/vibe/claude-token` exists on the workstation (mode 600). Tests use a stub file under `$BATS_TEST_TMPDIR`, never the real one.
