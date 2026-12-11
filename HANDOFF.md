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

Milestones 1 (Layout), 2 (Graph) and 3 (Overlay) of `SPEC.md` are done and ticked. The job head has the `Config and prompt` button; its window shows the job file, `spec.md` and `prompt.md`. `bin/vibe-web` serves the three files; `bin/vibe` copies `SPEC.md` to `spec.md` at job start.

## Next action

Milestone 4 of `SPEC.md` (End action): delete `SPEC.md` and `spec-mock/`, move each decision of `SPEC.md` to the PR body (`pr.md`), delete this file. Done when `! test -e SPEC.md && ! test -e spec-mock && ! test -e HANDOFF.md` holds and the suite passes.

## Blockers

None.

## Gotchas (unpromoted)

- `spec-mock/*.html` show system fonts until `npm ci` ran in `web/`.
- `npm` in the sandbox: set `npm_config_cache=$TMPDIR/npm-cache`, else `EROFS` on `~/.npm`.
- `web/e2e/page.spec.ts` counts the buttons of the page in two tests: the desk count is `3 + 8 + 4 + 3 + 1` (3 graph zoom buttons, 1 `Config and prompt`).
- `pill()` in the e2e file finds the status pill by `data-testid="pill"`.
- A desk screenshot right after a click catches a running border transition: pass `animations: "disabled"`.
- `page.screenshot` fails now and then with "Unable to capture screenshot" in the sandbox; a rerun passes.
- A Tailwind class loses to the unlayered `.prose-entry` rules in `theme.css` → add `!` (`[&_.prose-entry>:first-child]:mt-0!`).
- An e2e API request with no `page.route` goes to the vite proxy: `ECONNREFUSED 127.0.0.1:7341` lines in the output, and the page gets an error (`useJobFile` gives null). This noise is not a failure.
