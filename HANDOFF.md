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

Milestone 1 of `SPEC.md` is done: `vibe` passes `VIBE_TOOLKIT`, `/enqueue` and `/fill-queue` read route files, `docs/vibe-extensions.md` has both rows. The route file form is in `skills/enqueue/SKILL.md`. The research extension here prints no `routes` line yet; the sibling branch adds them in `routes/`.

## Next action

Milestone 2 of `SPEC.md`: delete `extensions/research/`, `workspaces/`, the research docs, skills, templates, prompt blocks and suites; update the CI guards, `CLAUDE.md`, the READMEs and each link to a deleted file. Done when `test ! -e extensions/research -a ! -e workspaces -a ! -e skills/research-experiment-setup`, `bats tests/` passes and `./bin/skill-lint --strict skills` passes.

## Blockers

None.

## Gotchas (unpromoted)

- `tests/vibe-ext.bats` tests 2, 13, 15 use `extensions/research/`: rewrite them with stub extensions, or drop them, when the extension goes.
- `docs/vibe-extensions.md` still names the `research` extension in its intro, its `../..` file table and the job-key and file notes; delete them with the extension.
- A file in `docs/` that links into `workspaces/` or `docs/workspaces/` needs a new target or no link.
