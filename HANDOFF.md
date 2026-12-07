# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing (milestone 4)

## State

Milestones 1 to 4 of `SPEC.md` are done. `skills/queue-stage/` and `skills/queue-review/` replace `enqueue`, `fill-queue`, `review-jobs`, `check-in` and `shutdown`. `after=` is the ordered step list; `verify=` and `skills/lean-review/` are gone.

## Next action

Milestone 5 of `SPEC.md`: deletes and docs. Done when the 6 commands of "Before committing" in `CLAUDE.md` pass in a clean clone, `ls skills | grep -vc '^_'` prints 6, and the research suites pass (or `pr.md` says "research suites not run").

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
- The `lean skills` test in `tests/vibe-queue.bats` checks `skills/lean-audit/` → delete it with the skill.
- `PROJECT_STATUS.md` still names `lean-review` and `verify=` → milestone 5.
- `after=` checks a skill name against `$SELF_ROOT/skills` and `vendor/skills`, not `$TOOLKIT`: `vibe-review.sh` reads the skill beside itself, and the queue suites point `VIBE_TOOLKIT` elsewhere.
- A round dir carries `step=`; the state document gives each step a `dir`. A job or `<id>-verify` queued with `verify=` before this change runs no check and opens the PR → re-add it with the check steps in `after=`; `vibe queue add` now refuses the key.
- `./bin/plug verify` needs the network → in a sandbox it says "vendor/ untouched"; run it outside.
- `docs/`, `README.md`, `PROJECT_STATUS.md`, `memory/GLOBAL.md` still name the gone skills and `skills/fill-queue/...` paths → milestone 5 (`docs/vibe-extensions.md` names both moved paths).
- `queue-review` reads `pr.md`, `report.md` and `log` from the job dir: the state document has no TL;DR field.
