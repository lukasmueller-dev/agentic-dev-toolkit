# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing

## State

Milestones 1 and 2 of `SPEC.md` are done. `vibe queue stage [--start] <dir>...` stages jobs; `vibe queue start <id>...` queues them. The page shows a staged job under Queued with a Start button (route `start`). `staged` is in the schema and the document.

## Next action

Milestone 3 of `SPEC.md`: the queue skills. Done when `./bin/skill-lint --strict skills` passes, `git grep -l 'fill-queue\|review-jobs\|enqueue' -- bin tests skills` prints nothing, and `bats tests/vibe-queue.bats tests/vibe-jobs.bats` passes.

## Blockers

None.

## Gotchas (unpromoted)

- The research suites pin the text of `vibe queue status` and `vibe queue report`, the `after=` key and the client role → change none of them (`SPEC.md` non-goals).
- Research reads `skills/fill-queue/references/job-prompt.md` by path → list the move in `pr.md`; do not change the research repo.
- `queue-stage` stages with `vibe queue stage <dir>...`; `--start` only when the human said so → `vibe queue add` stays for research.
- `vibe queue stage` and `start` are not in `vibe --help` either (extension contract) → `docs/vibe-queue.md` and the skills name them.
- `templates/queue-page.js` has no `start` verb → the button shows `Sent…` while it posts; the page code is a non-goal.
- `vibe queue state` is not in `vibe --help` → the help text is part of the extension contract (non-goals); the skills name the command.
- On a client, `vibe queue state` stops with "the queue runs on the server" → `role_gate` is unchanged (non-goals).
- `needs_you[].id` names the dir to act on: a `<id>-review<N>` or `<id>-verify` dir when that step failed, not the job id.
