# Handoff — agentic-dev-toolkit / queue-page-redesign

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `queue-page-redesign`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/queue-page-redesign
- **Last updated:** 2026-12-10 · turing

## State

Milestones 1 to 4 are done. `docs/vibe-queue.md` step 3 describes the new page. The desk (1024 px and wider) shows `Sidebar.tsx` and `JobView.tsx`. The phone shows `Phone.tsx`. The list screen is `Sidebar` with the `phone` prop. The job screen is `JobView` with the `phone` prop.

## Next action

Do milestone 5 of `SPEC.md`, the end action: delete `SPEC.md`, `HANDOFF.md` and `SPEC-design/`; move each decision to the PR body. Done when `test ! -e SPEC.md && test ! -e HANDOFF.md && test ! -e SPEC-design`.

## Blockers

None.

## Gotchas (unpromoted)

- `SPEC-design/*.dc.html` are design-canvas files: markup with `{{ }}` holes and a `renderVals()` script with sample data. Read them for copy; never serve them.
- The page has no tab bar now. On a phone, Recurring and Settings are icon links in the top bar of the list, with a "‹ vibe queue" link back.
- `--radius-*: initial` in `theme.css`: `rounded-md`/`rounded-lg` give nothing; use `rounded-[8px]`.
- A `fullPage: true` screenshot on the desk resizes the viewport and remounts `JobView`. Take viewport screenshots there.
