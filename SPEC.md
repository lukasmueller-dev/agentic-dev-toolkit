# Spec — agentic-dev-toolkit / queue-page-polish

> The work order for one big work item, written in a grilling session before
> the work starts. It holds what and why; `HANDOFF.md` holds where the work
> stands. Change it only when the plan changes. Its last milestone is its end
> action, so it never reaches the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `queue-page-polish`
- **Written:** 2026-12-11

## Goal

The queue page (`web/`) looks and works like the approved mockup in `spec-mock/`: a summary band, a shorter job list, the pipeline as a graph with the evidence in the open box, and an overlay window with a job's config, spec and prompt.

## Non-goals

- No colour change: `web/src/theme.css` keeps each colour token. No state colour.
- No new dependency: the graph is own code.
- No write route: the page stays read-only.
- No change to the words `web/src/lib/view.ts` makes (names, labels, notes, state and time words).
- Recurring and Settings keep their content; they get only the mockup's corners, borders and shadows.
- The phone gets no graph: it keeps its two screens and its stage rows.

## Decisions

**Mockup**

- `spec-mock/*.html`, drawn at 1440 px: `running-7-boxes`, `report-4-boxes`, `needs-you`, `open-box-review`, `open-box-log`, `overlay`. Run `npm ci` in `web/` first (fonts), then open a file in a browser.
- The mockup wins for sizes, spacing, corners and shadows; this text wins for behaviour. The mockup is static.

**Layout, desk (1024 px and wider)**

- Summary: a band on top of the middle column of Home, in each Home state ("No job yet." too). Cells: Need you, Running, Waiting, PRs merged today, Failed today; at the right "Next recurring run" with the value the Summary gives now. Reason: permanent, and out of the job list.
- Job list: starts with the filters. No job count beside a repo. No "Next merge" line when it reads "none". A row's second line is the stage name and the time, without the stage label. Reason: less text.
- Job head: icon tile, title and status pill in one row. The Status, Stage, Time and Merge list goes, on the phone too: the list row and the graph show the same. Below the title: one button, `Config and prompt`.
- Path row: the Job page and PR links stay, as buttons at the right.
- Log: closed by default, as now. It gets the mockup's look (`needs-you` shows it open).
- Shadows and the overlay backdrop are ink with alpha. No new colour token.

**Graph, desk**

- A band across the middle column, edge to edge, with a dot grid. Height: 32 px + the highest box + 60 px. Reason: at 1440 px, 7 boxes with one open fit at full size only on the full width.
- One box per stage, in pipeline order, in one row, top edges in line.
- Closed box, 124 × 88 px: icon and name; state dot and label (the state word without a label); the note, 2 lines at most. A stage not in the job has a dashed border.
- Open box, 248 px wide, as high as its content: the same three lines uncut, a rule, then the evidence the stage panel shows now. Line 3 is the note, or the state word when the stage has a label and no note. Evidence higher than 240 px scrolls in the box. No panel below the graph.
- One box is open at a time. Start: the focus stage. A click on a closed box opens it; a click on the open box closes it.
- A box is a button with `aria-expanded`. The evidence is not inside the button.
- Links join neighbours: done → running is dashed ink and moves; done → done is muted; else line-strong. A link is a cubic curve from a box's right edge to the next box's left edge, 44 px below each top edge (straight at rest).
- Camera: pan and a zoom `k` on the row; the dot grid follows. `k` stays in 0.35–1.6.
  - `+` / `−`: k × 1.25 / k × 0.8 about the band centre.
  - Wheel on the band: k × exp(−deltaY × 0.0015) about the pointer; the page does not scroll then. A wheel on evidence that can scroll moves the evidence.
  - Drag on the ground: pan.
  - `Fit`: k = min(1, (band width − 40) / row width, (band height − 40) / row height), row centred.
  - The view keeps the fit until the user zooms or pans. After that, only `Fit` or a new job fits again.
- Pull: a drag of more than 4 px on a box moves it with the pointer, its neighbours follow, and it floats back on release. A press with no drag is the click.
- Forces, per frame, with a heat `a`:
  - heat: `a` moves 3.5 % per frame to its target (0.3 while a box is held, else 0). A pull or a release sets a ≥ 0.3; an open or a close sets a ≥ 0.5. The loop stops when a < 0.004 and each box is in its column.
  - link: a spring between neighbours, rest length the distance of their homes, strength 0.16·a.
  - repel: pairs nearer than 340 px, 420·a / (d² + 100).
  - home row: vy += (home y − y) · 0.05 · a.
  - column: velocity × 0.6 per frame, then x += vx + (home x − x) · 0.12.
  - no overlap, 3 passes: two boxes keep 12 px apart; a held or an open box does not move.
- Home: x from the box widths and a 14 px gap; y in one row. At a start, a new job, an open, a close and a resize: find the rest places, then glide there.
- Hover on a box: the boxes and links not joined to it go to opacity 0.3.
- `prefers-reduced-motion`: no glide, no pulse, no moving link.
- The pure parts (homes, force step, fit, zoom limits) are in `web/src/lib/graph.ts`, with unit tests. Reason: e2e cannot check the motion.

**Overlay**

- `Config and prompt` opens a modal `<dialog>`. Esc, the `Esc ×` button and a click on the backdrop close it; the focus goes back to the button. Desk: 760 px wide, the body scrolls. Phone: full screen.
- Head: "Config and prompt", then the job title.
- Config: each `key=value` line of the job file, in file order; key in the label style, value in mono. No box, no rule, no selected list.
- Spec: `spec.md` as Markdown, only for a job that has one. Prompt: `prompt.md` as Markdown. Each in a ground-colour panel. Order: Config, Spec, Prompt.
- The page gets the three files when the overlay opens, from the job's own dir.
- `bin/vibe-web`: `FILES` gets `job`, `prompt.md` and `spec.md`.
- `bin/vibe`: where a job start writes `milestones`, it copies the worktree's `SPEC.md` to `spec.md` in the job dir. Reason: the end action deletes `SPEC.md`; the copy stays readable.

**Phone (below 1024 px)**

- List screen: the band on top, its cells wrap; then the job list with the same cuts.
- Job screen: no Status, Stage, Time and Merge list; the pill beside or below the title; the `Config and prompt` button; stage rows and evidence as now.

**Docs and tests**

- Each milestone keeps `docs/vibe-queue.md` (step 3, Page; Layout) and the page line of `PROJECT_STATUS.md` true.
- An e2e test that holds a button count or the old markup changes with the page; each behaviour it checks stays checked.
- The suite: `cd web && npm ci && npm run build && npm test && npm run e2e -- --trace off`.

## Milestones

- [x] 1. Layout: band, job list, job head, path row, log look, PR text panel, Recurring and Settings look, phone parts — done when the suite passes and `grep -q "Summary band" web/e2e/page.spec.ts` holds.
- [ ] 2. Graph: band, boxes, open box with the evidence, links, camera, pull, forces, hover — done when the suite passes, `test -f web/src/lib/graph.test.ts` holds and `grep -q "open box" web/e2e/page.spec.ts` holds.
- [ ] 3. Overlay: button, dialog, the three files, server and runner — done when the suite passes, `grep -q "Config and prompt" web/e2e/page.spec.ts` holds, and `bats tests/vibe-web.bats -f prompt.md` and `bats tests/vibe-queue.bats -f spec.md` each run one test or more and pass.
- [ ] 4. End action — done when `! test -e SPEC.md && ! test -e spec-mock && ! test -e HANDOFF.md` holds and the suite passes.

## End action

`delete`: `SPEC.md` and `spec-mock/`. Each decision moves to the PR body.
