# Spec — agentic-dev-toolkit / queue-page-redesign

> The work order for one big work item, written in a grilling session before
> the work starts. It holds what and why; `HANDOFF.md` holds where the work
> stands. Change it only when the plan changes. Its last milestone is its end
> action, so it never reaches the default branch.

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `queue-page-redesign`
- **Written:** 2026-12-10

## Goal

The queue page (`web/`) shows a repo sidebar and one job in focus, with its six-stage review pipeline in the center, as in `SPEC-design/`.

## Non-goals

- `bin/vibe-web`, the API and `docs/queue-state.schema.json` stay as they are.
- Recurring and Settings keep their content; only their place changes.
- No new dependency; icons stay inline SVG.
- No dark mode; the `web/src/theme.css` tokens stay.

## Decisions

- Reference: `SPEC-design/desk.dc.html`, `phone.dc.html`, `legend.dc.html` give the look (sizes, spacing, copy); their sample data is not real.
- Desk: a sidebar (repos) and a main area (one job); the page opens on the first job that needs you, else the first running job, else the newest.
- Sidebar: "vibe queue", a grey "Paused" after it when paused, the Babysit link; filters Needs you and Running (toggles with counts); links Recurring and Settings; per repo its name, count, "Next merge: …" and job rows (badge + title); footer "Read-only · updated HH:MM".
- Finished jobs (merged, closed, archived): one collapsed "Finished · n" row at the end of each repo.
- Job area: repo / title and the PR link; the stage icon with the job badge; the title; Status, Stage, Time, Merge in words; the Needs-you box; the pipeline; the evidence of the selected stage; the live log; the PR text.
- Pipeline: six stages, Agent → Review → Verify → Checks → PR → Merge; all review rounds are one stage ("code ×2 · unslop ×1"); a stage the job lacks reads "not in this job".
- Stage evidence: what today's step rows open (agent result, the rounds' `round-details.md` sections, the `**V**` section, gate and check logs); a click on a stage shows it.
- Icons: line icons for the six stages and the four views only (bot head, comment bubble, target, checklist, arrow up from a tray, fork; tray, play, loop, sliders); none for repos or jobs.
- Badges: the shape gives the state: done ✓ on a light grey disc; running ▶ in an ink ring that pulses; failed ✕ and waits-for-you ? on filled ink; queued clock; to do empty ring; not in the job dashed ring.
- No state colors: status labels, badges, the pipeline line and live dots are ink or grey; blue only for links, focus and the selected stage; no red.
- Removed: the Summary block, the Running/Open/Finished filter row, the step table with its cmd column, the id/branch line, the mono merge line.
- Phone (below 1024 px): a list screen (top bar, filter chips, repo groups with two-line rows) and a job screen (back link, vertical pipeline; a tap on a stage shows its evidence below it); back closes the job screen, as the sheet does now.
- Read-only stays: the only buttons are the filters, job rows, Finished rows and stage cards; the e2e test that counts buttons lists them.

## Milestones

- [x] Stage model: `stages()` in `web/src/lib/view.ts` maps `steps[]`, `pr` and `merge` to the six stages (state, label, note, steps) and gives the job badge state — done when `cd web && npx vitest run -t stages` passes with a case for each of the seven badge states
- [x] Desk page: sidebar, job area, line icons and badges, as `SPEC-design/desk.dc.html` — done when `cd web && npm run build && npx playwright test --trace off -g Desk` passes
- [x] Phone page: list and job screens, as `SPEC-design/phone.dc.html` — done when `cd web && npx playwright test --trace off -g Phone` passes
- [x] Docs: the page part of `docs/vibe-queue.md` describes the new page — done when `! grep -q 'Steps: a table' docs/vibe-queue.md && grep -q 'Pipeline' docs/vibe-queue.md`
- [ ] End action — done when `test ! -e SPEC.md && test ! -e HANDOFF.md && test ! -e SPEC-design`

## End action

`delete` SPEC.md, HANDOFF.md and SPEC-design/; each decision moves to the PR body.
