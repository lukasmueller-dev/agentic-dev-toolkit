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

Milestones 1 (Layout) and 2 (Graph) of `SPEC.md` are done and ticked. The desk shows the pipeline graph with the evidence in the open box. The job head has no `Config and prompt` button yet.

## Next action

Milestone 3 of `SPEC.md` (Overlay). Done when the suite passes, `grep -q "Config and prompt" web/e2e/page.spec.ts` holds, and `bats tests/vibe-web.bats -f prompt.md` and `bats tests/vibe-queue.bats -f spec.md` each run one test or more and pass.

## Blockers

None.

## Gotchas (unpromoted)

- `spec-mock/*.html` show system fonts until `npm ci` ran in `web/`.
- `npm` in the sandbox: set `npm_config_cache=$TMPDIR/npm-cache`, else `EROFS` on `~/.npm`.
- `web/e2e/page.spec.ts` counts the buttons of the page in two tests: the desk count is now `3 + 8 + 4 + 3` (the 3 graph zoom buttons). The overlay button adds one more.
- `pill()` in the e2e file finds the status pill by `data-testid="pill"`.
- A desk screenshot right after a click catches a running border transition: pass `animations: "disabled"`.
- `page.screenshot` fails now and then with "Unable to capture screenshot" in the sandbox; a rerun passes.
