# Spec — agentic-dev-toolkit / research-move-out

> The work order for one big work item, written in a grilling session before
> the work starts. It holds what and why; `HANDOFF.md` holds where the work
> stands. Change it only when the plan changes. Its last milestone is its end
> action, so it never reaches the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `research-move-out`
- **Written:** 2026-12-02

## Goal

The toolkit holds no research extension, outside tool, research skill or research suite, and `vibe` works with and without an extension.
Feature: ~/.local/state/vibe/features/research-move.md

## Non-goals

See the feature file.

## Decisions

See the feature file.

## Milestones

- [x] Contract: the queue passes `VIBE_TOOLKIT`; `/enqueue` and `/fill-queue` read route files and hold no research text; `docs/vibe-extensions.md` has both rows — code — done when `bats tests/vibe-ext.bats` passes and `grep -ciE 'research|workspace|tool run' skills/enqueue/SKILL.md skills/fill-queue/SKILL.md` prints 0 for each file.
- [x] Delete: `extensions/research/`, `workspaces/`, the research docs, skills, templates, prompt blocks and suites; update the CI guards, `CLAUDE.md`, the READMEs and each link to a deleted file — code — done when `test ! -e extensions/research -a ! -e workspaces -a ! -e skills/research-experiment-setup`, `bats tests/` passes and `./bin/skill-lint --strict skills` passes.
- [ ] End action: remove the roadmap item for the move and the NCBF item, update the status line — code — done when `test ! -e SPEC.md` and the "Before committing" gate of `CLAUDE.md` passes.

## End action

`delete`. Each decision moves to the PR body.
