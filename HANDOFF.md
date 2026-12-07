# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing

## State

Milestone 1 of `SPEC.md` is done. `vibe queue state` runs `bin/vibe-state` and prints the state document. `docs/queue-state.schema.json` is its contract. `tests/vibe-state.bats` checks each document against the schema with `tests/schema_check.py`.

## Next action

Milestone 2 of `SPEC.md`: the staged state. Done when `bats -f 'stage' tests/vibe-queue.bats` runs 4 or more tests and passes, and `bats tests/vibe-web.bats tests/vibe-state.bats` passes.

## Blockers

None.

## Gotchas (unpromoted)

- The research suites pin the text of `vibe queue status` and `vibe queue report`, the `after=` key and the client role → change none of them (`SPEC.md` non-goals).
- Research reads `skills/fill-queue/references/job-prompt.md` by path → list the move in `pr.md`; do not change the research repo.
- `staged` is not yet in the schema → add it to the `jobs[].state` enum in `docs/queue-state.schema.json`, or `tests/vibe-state.bats` fails on a staged job.
- `vibe queue state` is not in `vibe --help` → the help text is part of the extension contract (non-goals); the skills name the command.
- On a client, `vibe queue state` stops with "the queue runs on the server" → `role_gate` is unchanged (non-goals).
- `needs_you[].id` names the dir to act on: a `<id>-review<N>` or `<id>-verify` dir when that step failed, not the job id.
