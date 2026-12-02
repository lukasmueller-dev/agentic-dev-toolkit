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

`SPEC.md` is written; no code changed. The research extension, `workspaces/`, the research skills and their suites are still here. A sibling branch imports them into `agentic-research-toolkit`.

## Next action

Milestone 1 of `SPEC.md`: pass `VIBE_TOOLKIT` to each extension call, make `/enqueue` and `/fill-queue` read the route files of `vibe ext lines routes`, and add both rows to `docs/vibe-extensions.md`. Done when the checks of the milestone pass.

## Blockers

None.

## Gotchas (unpromoted)

- The route file form is a contract row of the feature: the sibling branch writes the files, so write the form into `docs/vibe-extensions.md` in this milestone.
- The research suites leave in milestone 2; `tests/vibe-ext.bats` stays and keeps the contract with stub extensions.
- A file in `docs/` that links into `workspaces/` or `docs/workspaces/` needs a new target or no link.
