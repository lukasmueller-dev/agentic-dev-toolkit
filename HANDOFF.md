# Handoff — agentic-dev-toolkit / queue-page-polish

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `queue-page-polish`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/queue-page-polish
- **Last updated:** 2026-12-11

## State

Milestone 1 (Layout) of `SPEC.md` is done and ticked. The desk still shows the old pipeline boxes with the stage panel below them.

## Next action

Milestone 2 of `SPEC.md` (Graph). Done when the suite passes, `test -f web/src/lib/graph.test.ts` holds and `grep -q "open box" web/e2e/page.spec.ts` holds.

## Blockers

None.

## Gotchas (unpromoted)

- `spec-mock/*.html` show system fonts until `npm ci` ran in `web/`.
- `npm` in the sandbox: set `npm_config_cache=$TMPDIR/npm-cache`, else `EROFS` on `~/.npm`.
- `web/e2e/page.spec.ts` counts the buttons of the page in two tests; each new button (zoom, Fit) changes the counts.
- `pill()` in the e2e file finds the status pill by `data-testid="pill"`.
