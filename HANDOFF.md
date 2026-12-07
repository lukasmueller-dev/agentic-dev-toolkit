# Handoff — agentic-dev-toolkit / engine-two-clients

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/engine-two-clients
- **Last updated:** 2026-12-07 · turing (milestone 5)

## State

Milestones 1 to 5 of `SPEC.md` are done. `ls skills | grep -vc '^_'` prints 6. The research suites pass against this branch with `skills/queue-stage/references/job-prompt.md` in `bin/research`.

## Next action

The end action of `SPEC.md`: delete `SPEC.md` and `HANDOFF.md`, and move each decision of `SPEC.md` to `pr.md`. Done when both files are gone and `pr.md` holds each decision.

## Blockers

None.

## Gotchas (unpromoted)

- Research reads `skills/fill-queue/references/job-prompt.md` in `bin/research:598` → `pr.md` lists the change to `skills/queue-stage/references/job-prompt.md`; do not change the research repo.
- `docs/vibe-extensions.md` and the research docs link `docs/vibe-queue.md` and `docs/vibe-extensions.md` → both paths stay; only the `job-prompt.md` path and the `routes` line changed.
- `./bin/plug verify` needs the network → in a sandbox it says "vendor/ untouched"; run it outside. `git diff main -- vendor plugins.*` is empty.
- `./install.sh doctor` from a clone fails on the live machine: `queue-stage`, `queue-review` and `vibe-state` are not installed yet → after the merge, run `./install.sh` in the main checkout.
- The old completion links dangle after the merge → `./install.sh` prunes them (`managed_dirs` keeps both dirs); `pr.md` still says to remove them by hand: correct it at the end action.
- `job_steps` still reads the old `verify` key (a shortcut for jobs queued before the upgrade) → delete it once no queue holds such a job.
- `at=` stays a job key (extension contract): only `vibe queue add --at` is gone; the runner, status and page still read `at=`.
- `.claude/` placeholder files in the worktree root break `git add -A` → add files by name.
