# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing

## State

`SPEC.md` is written from a design session. No code changed.

## Next action

Milestone 1 of `SPEC.md`: the read model. Done when `bats tests/vibe-state.bats` passes and `bats tests/vibe-ext.bats` passes.

## Blockers

None.

## Gotchas (unpromoted)

- The research suites pin the text of `vibe queue status` and `vibe queue report`, the `after=` key and the client role → change none of them (`SPEC.md` non-goals).
- Research reads `skills/fill-queue/references/job-prompt.md` by path → the move is listed in `pr.md`, not fixed here.
