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

No code changed yet. `SPEC.md` holds the plan; `SPEC-design/` holds the look.

## Next action

Milestone 1 of `SPEC.md`: `stages()` in `web/src/lib/view.ts` — done when `cd web && npx vitest run -t stages` passes with a case for each of the seven badge states.

## Blockers

None.

## Gotchas (unpromoted)

- `SPEC-design/*.dc.html` are design-canvas files: markup with `{{ }}` holes, `<sc-for>`/`<sc-if>`, and a `renderVals()` script with sample data. Read them for sizes, colors and copy; never serve them.
