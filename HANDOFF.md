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

Milestones 1 and 2 are done. The desk (1024 px and wider) shows `Sidebar.tsx` and `JobView.tsx`. The phone still shows the old `Home.tsx` list and the `JobPanel.tsx` sheet.

## Next action

Build milestone 3 of `SPEC.md`, the phone page (list and job screens), as in `SPEC-design/phone.dc.html`. Done when `cd web && npx playwright test --trace off -g Phone` passes.

## Blockers

None.

## Gotchas (unpromoted)

- `SPEC-design/*.dc.html` are design-canvas files: markup with `{{ }}` holes, `<sc-for>`/`<sc-if>`, and a `renderVals()` script with sample data. Read them for sizes, colors and copy; never serve them.
- Line icons and badges are `Line` and `Badge` in `web/src/components/Icon.tsx`; the old `Icon` and its `Mark` names serve only the phone.
- `JobView.tsx` imports `Evidence` and `useJobLog` from `JobPanel.tsx`: move them before you delete `JobPanel.tsx`.
- Phone-only code in `view.ts` after milestone 3 may have no caller: `summary`, `summaryLine`, `stateGroups`, `mergeLines`, `MARK`. Delete what the new phone does not use.
- Theme colors in `style`/`var()` are empty unless a class uses them: Tailwind emits only used theme variables. Use classes (`fill-on-ink`).
- `--radius-*: initial` in `theme.css`: `rounded-md`/`rounded-lg` give nothing; use `rounded-[8px]`.
- A `fullPage: true` screenshot on the desk resizes the viewport and remounts `JobView` (the stage pick and the log reset). Take viewport screenshots there.
- The `open()` e2e helper waits for "Sweep the learning rate": a state without that job must not use it.
