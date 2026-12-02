# Handoff — agentic-dev-toolkit / research-move-out

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `research-move-out`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/research-move-out
- **Last updated:** 2026-12-02 · turing

## State

Milestones 1 and 2 of `SPEC.md` are done. The toolkit holds no research extension, `workspaces/`, research skill, template, prompt block, doc or suite. `tests/vibe-ext.bats` and the completion tests in `tests/vibe.bats` use stub extensions. The smoke-scale rule now lives in `skills/codebase-map/SKILL.md` § Boundaries.

## Next action

Milestone 3 of `SPEC.md` (end action): delete the roadmap item "Move the `research` extension" and the NCBF item from `PROJECT_ROADMAP.md`; rewrite the 2026-11-20 line of `PROJECT_STATUS.md` (the extension now lives in the research repo); delete `SPEC.md`; move each decision of the feature file to `pr.md`; delete `HANDOFF.md`. Done when `test ! -e SPEC.md` and the "Before committing" gate of `CLAUDE.md` passes.

## Blockers

None.

## Gotchas (unpromoted)

- `./bin/plug verify` fails in the job sandbox (no network, read-only git config). `vendor/` is unchanged on this branch.
- Run the lint and `bats tests/` in a `git clone` in `mktemp -d`: the worktree holds sandbox placeholder files.
- The three "Workspace first runs" roadmap items left this roadmap in commit `5e924c4`: `/fill-queue` would queue them here, where `vibe ws` and `tool=` do not exist. Name them in `pr.md` for the research repo roadmap; full text: `git show 2a5d921:PROJECT_ROADMAP.md`.
