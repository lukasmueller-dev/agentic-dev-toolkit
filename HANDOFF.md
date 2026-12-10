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

Milestone 1 is done: `stages(state, job)` in `web/src/lib/view.ts` gives the six stages, the job badge and `focus` (the stage the page opens on). The components do not use it yet.

## Next action

Milestone 2 of `SPEC.md`: the desk page (sidebar, job area, line icons and badges) as `SPEC-design/desk.dc.html`. Done when `cd web && npm run build && npx playwright test --trace off -g Desk` passes.

## Blockers

None.

## Gotchas (unpromoted)

- `SPEC-design/*.dc.html` are design-canvas files: markup with `{{ }}` holes, `<sc-for>`/`<sc-if>`, and a `renderVals()` script with sample data. Read them for sizes, colors and copy; never serve them.
- The icon paths and badge shapes are in the `SETS` and `BADGE` constants of `SPEC-design/desk.dc.html`; `Badge` in `view.ts` uses the same seven keys.
- The Needs-you filter shows each job with badge `ask` or `fail`, unless `finished(job)` is true. A closed job also has the `fail` badge.
