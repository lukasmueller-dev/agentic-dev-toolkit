# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing

## State

Milestones 1 to 3 of `SPEC.md` are done. `skills/queue-stage/` and `skills/queue-review/` replace `enqueue`, `fill-queue`, `review-jobs`, `check-in` and `shutdown`. `job-prompt.md` and `feature.md` live in `skills/queue-stage/references/`. The fill-queue sweep (`sweep.sh`, `sweep_line` in `vibe job list`) is gone.

## Next action

Milestone 4 of `SPEC.md`: the step list. Done when `git grep -l 'lean-review\|verify=' -- bin claude skills` prints nothing and `bats tests/vibe-queue.bats tests/vibe-state.bats` passes.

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
- `queue-stage` Phase 4 and 7 describe review `full`/`code`/`-` and `verify=` → rewrite them for the `after=` step list in milestone 4.
- `docs/`, `README.md`, `PROJECT_STATUS.md`, `memory/GLOBAL.md` still name the gone skills and `skills/fill-queue/...` paths → milestone 5 (`docs/vibe-extensions.md` names both moved paths).
- `queue-review` reads `pr.md`, `report.md` and `log` from the job dir: the state document has no TL;DR field.
