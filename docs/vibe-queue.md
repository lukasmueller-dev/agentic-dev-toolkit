# Vibe queue

One queue, always on. Skills add jobs and your approval starts them; timers add jobs; `vibe-queue.service` runs
each as a headless agent in its own worktree and opens a draft PR. You review
and refill it whenever you like.

| Skill | Does |
| --- | --- |
| [`/dev-queue-add`](../skills/dev-queue-add/SKILL.md) | the work just discussed: one item, a `SPEC.md` branch, or items that wait on each other (`wait=`); your approval starts it (`vibe queue stage --start`); "hold" only stages it |
| [`/dev-queue-review`](../skills/dev-queue-review/SKILL.md) | one review of every open row of `vibe queue state`; per repo, per row start, merge, keep, retry, fix, drop, archive |
| [`/dev-queue-babysit`](../skills/dev-queue-babysit/SKILL.md) | the babysit session ([Babysit](#babysit)): news as it comes, one step per message, the row rules of the review |
| 01:00 timer | adds due recurring jobs: [`vibe-jobs.md`](vibe-jobs.md) |

## Requirements

- `gh` logged in, systemd user services; `systemd-run --user` for the memory cap.
- The repos trusted once (`docs/remote-sessions.md` step 1).
- Node 22 with `npm` on the units' PATH (`~/.local/bin`, `~/bin`, `/usr/bin`). Node under nvm only: `ln -s ~/.nvm/versions/node/<v>/bin/{node,npm,npx} ~/.local/bin/`.
- A sandbox that starts: `bwrap --ro-bind / / --unshare-net true` exits 0.
  Jobs exit instead of running unsandboxed (`failIfUnavailable`).

## 1. Configure

```bash
mkdir -p ~/.config/vibe
```

`~/.config/vibe/queue.conf`, optional — the defaults:

```ini
review_rounds=2
review_trivial=20
review_model=sonnet
review_level=high
after=code,unslop,blast-radius  # the step list (Review below); empty: no step
memory_max=12%     # per job, default 100% ÷ 8 jobs; a systemd size (6G) or infinity
web_port=7341      # the page endpoint, 127.0.0.1 only (step 3)
web_login=         # your tailnet login; empty: every page read gets 403
```

Optional: a token for the jobs that does not expire with the claude.ai login. The job adapters export it as `CLAUDE_CODE_OAUTH_TOKEN`, which the job's sandboxed commands do not see. Remote Control and your sessions keep the login.

```bash
claude setup-token                                 # prints a token, valid one year
(umask 077 && cat >~/.config/vibe/claude-token)    # paste the token, then Ctrl-D
```

Optional, per repo: a gate the job sandbox cannot run (docker, hardware).
Commit it to the default branch; the runner reads it from there on `origin`.

```bash
echo 'tools/test.sh --docker' >.vibe-jobs/gate    # a shell command; runs unsandboxed in the job's worktree
```

## 2. Install the runner

Server machine only (`~/.config/vibe/role` holds `server`).

```bash
systemctl --user link ~/.claude/systemd/vibe-queue.service
systemctl --user enable --now vibe-queue.service
```

## 3. Page

The page is the React build in `~/.local/state/vibe/web/`; `install.sh` builds it from `web/` when the committed `web/` changed (`web.tree` beside it).
A missing npm or a failed build fails `install.sh` and `agentic-dev update`. The last page stays. Fix: [What breaks it](remote-sessions.md#what-breaks-it).
Build by hand: `cd web && npm ci && npm run build`, then copy `web/dist/` there. Tests: `npm test` (Vitest), `npx playwright test`.
Serve it on the tailnet once:

```bash
sudo tailscale serve --bg --set-path /dev ~/.local/state/vibe/web              # root: a path, not a port
sudo tailscale serve --bg --set-path /queue ~/.local/state/vibe/web-redirect   # the old path sends the browser to /dev/
```

On a phone, tap Share in Safari, then Add to Home Screen. The new icon opens the page full screen.

The page is a read-only monitor. A session acts on the queue: `dev-queue-add` adds and starts on approval; `dev-queue-review` starts a held job, retries, answers and archives.

- Parts: the UI kit in `web/src/ui/`. Its README tells how another app imports it.
- Desk, 1024 px and wider: a top bar over the full width, then Home, Recurring or Settings. The page fills the screen width.
- Top bar, one 56 px row: "agentic-dev" in mono, the tabs Home, Recurring and Settings as grey pills, a grey "Paused" while the queue is paused, the counts, then the babysit link. "agentic-dev" links to Home.
  The first tab's text starts at the job area's text edge. Below about 1120 px, or 1180 px with "Paused", the tabs move left, so the bar fits.
  The Recurring tab shows the date of the next recurring run, `Dec 12`. Its hover text names the job and the repo. If all recurring jobs are invalid, the tab shows their number, for example `3 invalid`.
  The counts: need you, running, waiting and merged today. Need you is a filled ink chip while it is above 0.
- Home: the job list at the left, 280 px wide, and the job area. The page opens on Home with no job open.
  A click on a job row opens the job. A click on the open job's row, on the Home tab or on "agentic-dev" closes it.
  A filter does not open or close a job. A poll does not open a job. A poll that drops the open job from the queue state closes it.
- Recurring: one table of the recurring jobs, with a group row per repo. A phone shows a flat list per repo.
- Settings: Queue, Toolkit and Session servers. Each group is a mono label over key/value lines, with no box.
- Job list, top to bottom: the label "Jobs", the filters, one group per repo, then "Read-only · updated HH:MM".
  - Filters: Running, Open and Archived, with counts. One filter is always on; Open is the default. The Archived filter shows `archived`, `merged` and `closed` jobs, newest first.
  - Repo group: the name in mono capitals with its row count, then "Next merge: …" if a ready PR has no block other than `manual`. A click on the name folds the rows. The Archived filter hides "Next merge".
  - Job row, two lines: the mark, the title and the state word, then the stage name and the time. The open job's row is grey.
- Babysit link: "Babysit session" links the babysit session. Its dot blinks while the session is `busy`, is ink when `idle` and grey when `unknown`. Desk: `claude://claude.ai/code/<id>`; phone: `https://claude.ai/code/<id>`.
  No babysit or a `gone` one: "New babysit session" opens `claude://code/new?q=<start prompt>`; a phone copies the start prompt and opens `https://claude.ai/code`.
- Row order in a repo: needs you or failed; running; queued or staged; done; newest id first within each.
- Next merge: the repo's ready PRs in the order of the last merge pass. A manual PR reads "by hand".
- Home with no job open, top to bottom:
  - The header: the line "<n> repos" in mono, where n counts the repos of the jobs in the Open filter, above the title "All jobs".
  - The Pipeline: a band over the full width with a box per stage of the jobs in the Open filter. If the Open filter is empty, it has a box per stage of all jobs. With no job in the queue, "No job yet." replaces the band.
    Order: Agent, Checks after Agent, `/code-review`, `/unslop`, `/verify-*`, `/blast-radius`, other skills in the order found, Checks before PR, PR, Merge. A stage that is `skip` in a job adds no box.
    A box shows the stage icon, the name, the count and a mark per job. A click on a mark opens its job. A box with a count of 0 has muted text.
    The count: a job in the Open filter that started counts in the stage that its job row names. A done job that waits for its merge counts in PR. A queued or staged job is in no box.
    The link into a box with a running job is an animated dashed line.
    A pointer or keyboard focus on a job row draws a ring around the job's mark. Each box of a stage that the job does not have gets a dashed border.
    A pointer on a mark gives its job row a grey background. Focus on a mark does not.
  - Jobs running, last 24 h: a strip of 48 cells of 30 min. A cell with no running job is light grey. A cell gets darker with more running jobs.
    A cell reaches its darkest at 8 jobs, the `RUN_MAX` of `bin/vibe`.
    Under the strip: a grey mark per PR merged in the 24 h, then the times 00:00, 06:00, 12:00, 18:00 and "now". The strip leaves out a time label in its first 3 % or its last 7 %.
- Job area, top to bottom:
  - The header: the repo name in mono above the title. The buttons "Config and prompt" and "PR #n ↗" are at the right of the first title line. Under the title is a grey line with the `source` of a job that a session did not add (see `from=` in Layout). A job a session added has none. Below that are the job badge and a mono line with the branch, the stage and the time.
  - "Config and prompt" opens a window with each `key=value` line of the `job` file, then `spec.md` if the job has one, and `prompt.md`. Esc, the `Esc ×` button and a click outside close the window.
  - A queued job also shows whether it waits for a free slot or for the merge of the job in `wait=`.
  - One Needs-you box per item.
  - The Pipeline: a graph band over the full width of the job area. The open box shows the stage's evidence.
  - The live log, closed by default. A click on its mono label opens or closes it.
  - The PR text in a panel: Changed, Why and Trust, with the details folded.

- Needs you (`needs_you[]` of `vibe queue state`): `line`, an open line of a job's `needs-you` file with options at its end as `[a] [b]` (one item per line); `failed`, a job that ended failed, blocked or skipped, whose verify step failed, or whose push or PR failed; `merge`, a PR the merge pass blocks; `conflict`, a PR whose conflict repair failed.
- Notes (`notes[]`): an open `needs-you` line without options. The page shows it in a grey box. It needs no answer and blocks no merge.
- Pipeline: Agent, Checks, one box per skill of the job in step order, then Checks, PR and Merge. `stages()` in `web/src/lib/view.ts` builds them from `steps[]`, `pr` and `merge`.
  A skill box is named `/<skill>`: `code` reads `/code-review`, `app` reads `/verify-*`. It shows its round count and each round's result. A skill the job lacks gets no box.
  `app` and `blast-radius` run as one verify step with one verdict, so both boxes read "shared verdict". With no `verify-*` skill in the repo, `/verify-*` reads "no verify skill".
  The Checks box after Agent shows the gate and `check=` that run before the first review or verify step. It reads `repaired` when the checks pass after a repair. A job with no review or verify step, or with no gate and no `check=`, does not have this box.
  The Checks box before PR holds `gate` and `check`; a job with no check shows this box dashed. A report job's PR box reads `report`. A dashed box with no label reads "not in this job".
  The page opens the first box that needs you, has failed or is running. If there is none, it opens the last done box.
  The content of the job area is at most 1680 px wide.
- Graph, desk only: the boxes in one row on a dot grid, joined by links. A closed box shows the name, the label and the note. A box with no label shows the state word in place of the label. The open box is twice as wide and shows the evidence below a horizontal line.
  A click on a closed box opens it, and a click on the open box closes it. One box is open at a time.
  Links: a link from a done box to a running box is a moving dashed ink line. A link between two done boxes is grey, and any other link is light.
  Zoom and pan: `+`, `−` and the wheel zoom between 0.35× and 1.6×. A drag on the empty background pans, and `Fit` fits the row again. The view fits by itself until you zoom or pan.
  A drag on a box moves it, and it moves back on release. A hover on a box dims the boxes and links not joined to it. With reduced motion, nothing animates.
  `web/src/lib/graph.ts` computes the box positions, the forces, the fit and the zoom.
- Marks are plain dots. Done: a grey disc. Failed and waits for you: an ink disc; the row's state word tells them apart. Running: an empty ink ring that pulses. Queued: a thin grey ring. To do: a thin light ring. Not in this job: a dashed ring.
  The job badge is an outlined word in mono capitals. It has an ink border while the job runs and a grey border when it is done. It is dashed while the job is queued or staged, and filled ink when it failed or needs you.
  No state colors: labels, marks, badges, graph links and the phone's pipeline line are ink or grey. Blue marks only hyperlinks, focus, the open box and the current phone tab.
  The page is flat, with 4 px corners. Only the open box and the window have a shadow.
- Stage evidence: the open box shows it. The page fetches it when the box opens, and every 3 s while the step runs. Without evidence, the page reads "No evidence yet." Agent: the `result` line. A review skill: each round's section of `round-details.md`. `app`, `blast-radius`: the `**V**` section. Checks after Agent: the last 20 lines of `gate-agent.log` and `check-agent.log`. Checks before PR: the same of `gate.log` and `check.log`. PR: a pointer to the PR text; a report job: `report.md`. Merge: the merge line in words.
- Phone, below 1024 px (`usePhone()` of the kit): a list screen, a job screen and a tab bar at the bottom for Home, Recurring and Settings. Each tab screen starts with a 22 px title row. A tab opens at its top.
  Home: the title row "agentic-dev" in mono with the babysit link, one line of counts as in the top bar, then the job list at the full width.
  Recurring: the title row, a muted line with the next recurring run, then the flat groups. Settings: the title row, then the groups.
  The job screen: "‹ Home", the repo line over the title, the buttons "Config and prompt" and "PR #n ↗" under the title, the badge and a vertical pipeline.
  The "Config and prompt" window fills the screen, and its close button shows only ×. A tap on a stage row shows its evidence below it. Back, "‹ Home" and Home in the tab bar close the job screen.

The API, server only: `bin/vibe-web` answers GET only; set `web_login` in `queue.conf` first.

```bash
systemctl --user link ~/.claude/systemd/vibe-web.service
systemctl --user enable --now vibe-web.service
sudo tailscale serve --bg --set-path /dev/api http://127.0.0.1:7341   # web_port
curl -s -H 'Tailscale-User-Login: <web_login>' http://127.0.0.1:7341/settings   # {"commit": ...}
```

- Every GET needs `Tailscale-User-Login` = `web_login`, else 403: job logs hold code.
- Every GET needs a `Host` of `127.0.0.1`, `localhost`, `::1` or `*.ts.net`, with or without a port. Any other `Host` gets 403 `{"error": "host"}`, so a web page whose domain resolves to `127.0.0.1` (DNS rebinding) cannot read the queue.
- `tailscale serve` forwards the browser's own `Host`, `<machine>.<tailnet>.ts.net`, so the page at `https://<machine>.<tailnet>.ts.net/dev/` passes the check.
- A POST gets 501. No route writes.
- The page reads `GET state` (`vibe queue state`) every 3 s. Routes: [Page reads](#page-reads).

## 4. Verify

```bash
vibe queue state                                    # the queue as one JSON document: docs/queue-state.schema.json (bin/vibe-state)
vibe queue settings                                 # the Settings page's facts as JSON: commit, toolkit, servers, conf, login (the jobs' Claude login)
vibe queue wait                                     # blocks until news, then one line each: `fault <text>`, `warn <text>`, `<state> <id> <pr|->`, `needs-you <id> <text>`, `note <id> <text>`
vibe queue babysit https://claude.ai/code/<id>      # records the babysit session for the page; a new call writes over it
journalctl --user -u vibe-queue -f                 # the runner's log
vibe queue run --claude --drain                     # by hand, without the service: until nothing can start
```

## Rules the runner keeps

- FIFO by id `<YYYYMMDD-HHMMSS>-<repo>-<branch>`; a follow-up starts once its job has an `ended` file. `vibe queue archive` skips a final job that has a `pid` file and no `ended` file: its process still writes.
- At most 8 jobs run at once (`RUN_MAX` in `bin/vibe`). One job per branch at a time.
- `vibe queue add --now` starts the job before the other queued jobs. `vibe queue pause`: no new start; running jobs finish.
- Breaker: 3 jobs in a row end `failed`, each less than 5 min after its start. Then `paused` gets `<id>: <note>` of the third job, and no job starts. The runner counts these failures in `fails`. A stop leaves the count unchanged, and any other end sets it to 0. Only `vibe queue resume` deletes `paused`.
- A job file with `wait=<job id>` starts once job `<id>` (with its review rounds and verify step) ended `done` and its PR, if any, is `MERGED`; any other end (failed, skipped, PR closed unmerged, no such job) ends it `blocked`, note `waits for <id>, which ended without a merge`. `retry` drops `wait=`.
  - While the PR is open, the waiting job stays `queued` as long as the queue has a `queued`, `running` or `done` job on the repo and branch of job `<id>`, such as a `fix` job. A `queued` job with its own `wait=` does not count. If no job counts, the waiting job ends `blocked`.
- `vibe queue conf <key>=<value>` sets one `queue.conf` key: `after`, `review_*`, `memory_max`; other keys and bad values are refused.
- `vibe queue stage [--start] <dir>...` queues the dirs as `add` does, with status `staged`. The runner starts a staged job only after `vibe queue start <id>...` makes it `queued`. `--start` queues the dirs at once. A session adds a job and starts it on approval; "hold" only stages it.
- `vibe queue set <id> now=1|after=`, `cancel <id>`: queued or staged jobs only. `cancel`: `skipped`, note `cancelled`.
- `vibe queue retry <id> [<note>]`: a `blocked`, `failed` or `skipped` job, or a `done` job with no PR, again as a new job (job file, `prompt.md`, its own worktree); the old one is archived. A note ends the task as `Note: <note>`. A `blocked` job needs one; with a `HANDOFF.md` the note replaces its Next action and Blockers (`Answer: <note>`, commit, push).
- `vibe queue choose <id> <n> [<option>]`: answers line `n` of the job's `needs-you` and records it in `answered`. `skip` on a `done` job only records the answer. Another option queues `vibe queue fix <pr-url> "<line> → <option>"` for a `done` job with a PR on the branch, and `vibe queue retry <id> <option>` for any other job. No option clears a line, a note included.
  - An `output=report` job: `fix` queues one fix job from its `fix-draft.md`. `skip` and `discuss` only record the answer. `choose` archives a `done` report job when no line with options is open. A note does not keep it in the queue.
  - `fix` runs `vibe queue new` with the report job's repo and model and the default steps. The branch is `<report branch without jobs/>-fix-<YYYY-MM-DD>`. From `fix-draft.md` it takes only text: title, done-when, task. No `fix-draft.md`: `fix` fails and the line stays open.
- `vibe queue stop <id>`: a running job gets a `stop` file; the runner's next pass sends TERM to the agent, and the job ends `failed`, note `stopped`. No requeue, no gate, no push, no WIP commit. A recurring job does not count it as a fail.
- `vibe queue unlimit` removes `limit`: jobs start again.
- `vibe queue new [--title <t>] [--from "<kind> <ref>"] <repo> <branch> <done-when> <task>`: a job from [`job-prompt.md`](../skills/dev-queue-add/references/job-prompt.md). No `--title`: the first `**bold**` line of the task. No done-when, or a job on the branch queued or running: refused. `--from` writes `from=`. Only `choose … fix` of a report job passes `--from`.
- Usage limit (a `rejected` `rate_limit_event` in the log): the job goes back to `queued` in its own worktree, nothing pushed; no job starts until the reset. The retry resumes the saved session.
- Environment fault (refused login, failed login, unknown CLI option or unavailable sandbox, from `claude/vibe-fault.sh`): the job, review round or verify step goes back to `queued` as for a usage limit, and `fault` gets the cause. A result with `api_error_status` 401 or 403 is the fault `Claude login refused: <text>`. A round runs again whole. If a repair session faults and leaves no uncommitted edits, the runner undoes what the gate and `check=` changed in tracked files, and the job runs again from the checks. If it faults and leaves uncommitted edits, the job fails with no push, and the runner still writes `fault`. If a fix session faults and leaves uncommitted edits, the round fails and the runner still writes `fault`. If a verify run faults after it changed the worktree, the step ends `V: dirty` and the runner still writes `fault`. Changes that the gate or `check=` made to tracked files before a session do not count as its edits. The third fault of one job or round ends it `failed`, and so does the fifth usage limit or API error.
- Preflight before a start, at most every 5 min: `claude/vibe-preflight.sh` checks the Claude login. `gh auth status` checks the GitHub login when `gh` exists. `df` checks for 10 GB free in `$HOME`. A failed check writes `fault`. While `fault` exists, the runner runs the preflight and one `haiku` test call every 5 min. It makes no test call while `limit` is active, and a usage limit from the test call goes to `limit`. When all pass, it deletes `fault`.
  The preflight writes a warning to `warn` 7 days before the claude.ai login expires and 30 days before the token file is one year old. A warning stops no start.
- Gate: the runner runs `.vibe-jobs/gate` with `bash -c` in the job's worktree after the agent. With a review or verify step due, the runner runs the gate again after the last such step, before the PR. The script comes from a fresh fetch of `origin/<default>`, never from the job's branch. Exit code and last 20 lines go to the PR body. No gate file: no step.
- `check=<one shell line>` in the job file: the job's done-when as a command. After the gate it runs in the worktree, unsandboxed; exit code in `check`, output in `check.log` and the PR body.
- Check files: with a review or verify step due, the run after the agent writes `gate-agent`, `check-agent` and their logs. The final run writes `gate`, `check`.
- Repair: a red gate or check after a `done` agent or the last review round resumes the job's session once with the command and its last 40 lines, then runs both again. Still red: push, a draft PR, `failed`, note `check failed after repair: <command>`.
- Hang guard: the runner kills the agent, review, gate or check when the job's logs get no new output for 1 h (`VIBE_HANG` s). The commits go out with a draft PR; `failed`, note `no output for 1 h`. A hung fix session or a verifier that moved HEAD: no push, note `…; fix cut off, no push`.
- A job pushes nothing itself; the runner pushes and opens a draft PR (label `agent`) when it committed, or replaces the body of the PR open on the branch.
- Archive: every minute one `gh pr list --state all --label agent` per repo; a settled job whose PR merged or closed (its review rounds and verify step too) gets `merged` or `closed` (epoch s), then moves to `archive/<YYYY-MM>/`. After a `merged` archive, the runner fetches, then removes the job's worktree and local branch with `dev-worktree-cleanup/cleanup.sh remove`. It skips this while a job on the branch is not settled. A `closed` job keeps both. A refusal, an error or a timeout is one log line. `vibe queue state` keeps the archived job in `jobs[]` for 1 day after its end or its PR's merge or close, the later one. It also keeps the job while a queued job names it in `wait=`. The runner deletes each job dir 30 days after its archive. It also deletes each empty month dir except the current one. After the runner deletes a job dir, `vibe queue fix` on that job's PR says `no job has PR`, and a job with `wait=<that id>` ends `blocked`.
- Merge-in: before the final gate and check (no review round follows, or after the last one), the runner merges `origin/<base>` into the branch. On a conflict the runner aborts the merge, pushes the branch as it is and queues the conflict repair. The job ends `done`, note `origin/<base> conflicts → repair <id>`.
- Ready: a `done` job with a green gate and check gets `gh pr ready`. An open `SPEC.md` milestone keeps the draft until the last one.
- Blocks keep a ready PR open: `line` (an open `needs-you` line with options in a job dir of the branch; a note does not block), `findings` (the last review round of a fix step left one open, or failed), `protect`, `manual` (`merge=manual` in the job file, by `dev-queue-add`), `checks` (a red GitHub check, or `SPEC.md` or `HANDOFF.md` in the diff), `conflict` (its one repair did not hold), `merge` (GitHub refused the merge; the next PR in order gets its turn). A pending check waits. A PR also waits until 60 s after its job ends, because GitHub lists new checks late.
- Merge pass: every minute per repo, over the ready `agent` PRs whose newest job ended `done` and whose branch has no live job. Order 1 merges clean onto `origin/<default>` (`git merge-tree`), order 2 onto that plus order 1, and so on. Each job gets a `merge` file (`mode`, `blocks`, `order`, `conflicts`), then `gh pr merge --merge --delete-branch` takes the first unblocked PR in order, one per pass. A PR that conflicts with `main` gets one repair job, `vibe queue fix <pr-url> merge origin/main, keep the intent of both sides` on `model=sonnet`.
- Protect file: `.vibe-jobs/protect` on `origin/<default>`, one git pathspec per line, `#` a comment. A PR whose diff touches one gets block `protect`.
- A failed push writes `push failed` (git-lfs: `push failed (git-lfs: push by hand)`) to `pr`; a failed `gh pr create` writes `PR not created`. The `done` job is in `needs_you[]` with that note.
- Each runner git call on a job's tree and the checkout of a resumed branch run with `core.hooksPath=/dev/null` (`agent_git` in `skills/_lib/lib.sh`): no repo hook runs, the job's own hooks included. A relative `core.hooksPath` would run them unsandboxed. `agent_push` refuses a push when `git-lfs` is installed and a commit to push adds or changes a path that `filter=lfs` maps (any `.gitattributes`, `.git/info/attributes`): the pre-push hook that uploads the LFS objects is off. A push that changes no LFS path goes through.
- Steps: `after=` is the ordered step list, comma-separated; default `code,unslop,blast-radius`. Each entry once; the check steps last.
  - `code` (or `review`): `/code-review <review_level> origin/<base>...HEAD` inside a prompt (a bare slash command returns no findings).
  - `unslop`: the reviewer reads `~/.claude/skills/unslop/SKILL.md` and checks `pr.md` and the prose lines the diff adds (`*.md`, comments, docstrings). The repo's writing rules win. Its fix session may change `pr.md`. No skill file → `review failed`.
  - `app`, `blast-radius`: check steps, a verdict and no fix (Verify below).
- Review: a `done` job with commits ahead of its base queues `<id>-review1` (key `step=`, the first fix step) before any push. A fresh read-only session runs `claude/vibe-review.sh` with the step. The job's own session fixes or rejects each finding.
- Another round of the same step (`<id>-review<N+1>`) runs only when the round found something and its fix changed a file outside `*.md` or more than `review_trivial` lines. `review_rounds` caps the rounds per step; what stays open goes to the PR body. Then the first fix step with no round yet gets round N+1.
- The last review round, or the verify step after it, pushes and opens the PR. PR body: the `**Changed:**` line of `pr.md`, then the runner's `**Why:** <context=>` and `**Trust:** <gate and check, a repair> · <R<n>: … · V: …> · <merge auto, or blocks: …>`. Findings, verdicts, verify checks and the gate and check logs sit inside `<details>`.
- No `structured_output` → `R<n>: review failed` (`R<n> unslop: …` for an unslop round). The next step runs; after the last one the PR opens.
- A fix session with a non-zero exit, or with an error result (a 429 spend limit) → `failed`, note `R<n>: … → fix failed: API error 429; <worktree> has uncommitted changes`. No PR; `vibe queue retry <id>` adopts the worktree.
- No review for `blocked` or `failed` jobs, `output=report` jobs, or a job without commits. `after=` empty in `queue.conf` or the job file turns it off. `vibe queue add` and `vibe queue conf` refuse an unknown step, a step twice and a fix step after a check step.
- Verify: a check step in `after=` (`blast-radius` by default, `app` on request) queues `<id>-verify` after the last review round, or after the agent with no fix step. A fresh read-only session runs `claude/vibe-verify.sh` with `review_model`.
- `app` follows the repo's `.claude/skills/verify-*/SKILL.md` (a human writes it: `/create-verification-skill`); none → `V: no verify skill`. `blast-radius` follows the vendored skill.
- Verify reports only. A moved HEAD or a changed tracked file gives `V: dirty`, even if the change is older than the verifier. `V: dirty` means no gate, no push and no PR, and the worktree stays as it is. `V: fail`, `dirty` or `verify failed` put a `done` job under "Needs you".
- A `SPEC.md` job that ticks a milestone and leaves one open queues the next, with the same prompt.
- A restart of the service stops only the runner (`KillMode=process`); running jobs finish and write their own status.
- Memory: each agent, and the gate, runs in its own systemd scope with `MemoryMax=<memory_max>`, no swap. Past it the kernel kills the biggest process in that scope; oomd picks one scope too. The agent killed: `failed`, `agent killed (SIGKILL)`; a test it ran: the agent sees the kill and goes on. Other jobs and the runner keep running. `memory_max` is read at runner start.

## Fault, limit and pause files

The queue root holds the `limit`, `fault`, `paused` and `warn` files. A second runner that shares the queue root obeys `limit` and `fault` and ignores `paused`.
It reads its agent's log with `<agent>/vibe-fault.sh LOG`, which prints `fault <text>`, `limit <epoch>` or nothing.

| File | Holds | Written by | Deleted by | Effect |
| --- | --- | --- | --- | --- |
| `limit` | an epoch | any runner: a usage-limit reset, or now + 15 min after an API 5xx or a connection error; the later epoch stays | `vibe queue unlimit` | no runner starts an agent call before the epoch |
| `fault` | one line: the fault and its fix | any runner: a fault in an agent log; `vibe queue run`: a failed preflight check or test call | `vibe queue run` only, when the preflight and the test call pass | no runner starts an agent call |
| `paused` | empty, or `<id>: <note>` from the breaker | `vibe queue pause`, the breaker | `vibe queue resume` only | `vibe queue run` starts no job |
| `warn` | one warning per line | `vibe queue run`: the preflight | `vibe queue run`: a preflight with no warning | none: news for `vibe queue wait` |

## Page reads

| Where | Route | Source |
| ----- | ----- | ------ |
| Every view | `GET state`, `GET settings` | `vibe queue state`; `vibe queue settings` as `{commit, toolkit, servers, conf, login}`; `login` (`claude/vibe-login.sh`, `null` without `claude`): `{loggedIn, method: token\|login, email, org, plan, expires}`, a field the CLI does not report is `null` |
| Job: Log | `GET job/<id>/log/stream` | SSE: one `data: "<text>"` per agent text or tool call of `log`, the last 30 first; `event: end` once the job stops. A stopped job: the last 30, then `end` |
| Job: Config and prompt | `GET job/<id>/<file>` | `job`, `spec.md`, `prompt.md` as text, when the window opens |
| Job: Pipeline, PR text | `GET job/<id>/<file>` | `report.md`, `pr.md`, `pr-body.md`, `gate.log`, `check.log`, `gate-agent.log`, `check-agent.log`, `round-details.md`, `result`, `note` as text; a log: its last 64 KiB from a line start; a job in `archive/` too |

Not on the page: every write. A session runs it: `vibe queue start|retry|choose|archive` through `dev-queue-review`, `vibe queue conf`, `agentic-dev update`.

## Layout

`~/.local/state/vibe/`

| Path | Holds |
| --- | --- |
| `queue/<id>/job`, `prompt.md` | `repo=` `branch=` `model=` `effort=` `check=` `context=` `now=` `wait=` `follow=` `parent=` `after=` `review=` `step=` `review_model=` `from=`; the job prompt |
| `from=<kind> <ref>` in `job` | What made the job. `follow_dir` does not copy it. State `source` is `{kind, ref}` from `from=`. When `from=` is missing, it is kind `recurring` from `recurring=`. When both are missing, it is `null`. Kinds: `fix` (`queue fix`, `choose` with a fix; PR URL), `repair` (conflict repair; PR URL), `retry` (`queue retry`, `choose` with a retry; old job id), `report` (`choose … fix` of a report job; report job id) |
| `queue/<id>/status`, `note` | `staged` `queued` `running` `done` `blocked` `failed` `skipped`; why |
| `queue/<id>/worktree`, `base`, `log`, `pr`, `milestones` | worktree, base branch, agent stream-json, PR URL, open `SPEC.md` milestones at start |
| `queue/<id>/spec.md` | a copy of the worktree's `SPEC.md` at start; it stays after the end action deletes `SPEC.md` |
| `queue/<id>/agent/` | `$VIBE_JOB_DIR`, the one job-state dir the job sandbox may write; copies of `job`, `base`, `worktree`, fresh each session |
| `queue/<id>/result`, `pr.md`, `report.md` | the agent's `done:`/`blocked:`/`failed:` line; PR title + body (`templates/job-pr.md`); findings (`templates/job-report.md`). The runner copies them, `fix-draft.md`, `verdicts` and `needs-you` from `agent/` after each session, plain files only |
| `queue/<id>/fix-draft.md` | a report job's draft of one fix job (`templates/job-fix.md`): title, done-when, task; `choose … fix` queues it |
| `queue/<id>/gate`, `gate.log`, `check`, `check.log` | the gate's or check's exit code; `$ <command>`, then its output; a multi-line gate script: `$ .vibe-jobs/gate`, the script, then its output |
| `queue/<id>/gate-agent`, `gate-agent.log`, `check-agent`, `check-agent.log` | the same for the run after the agent, when a review or verify step follows |
| `queue/<id>/check-repair` | the command that was red when the runner resumed the session to repair it |
| `queue/<id>/session` | the agent's `session_id`; a usage-limit retry, a review fix and a repair resume it |
| `queue/<id>/agent-pid`, `stop` | the running agent's pid; `vibe queue stop` asked to stop it |
| `queue/<id>/waits-for` | a queued job: the runner's answer at its last start pass, `slot` (a free slot) or `merge` (the merge of the `wait=` job); state `waits_for` |
| `queue/<id>/requeued` | time the runner queued the job again after its process died; a second death ends it `failed` |
| `queue/<id>-review<n>/` | review round `n`: `review.json` (reviewer stream-json, then its result event), `findings`, `verdicts` (`<n>=fixed <sha>` / `rejected <reason>` / `open`), `rounds`, `round-details.md` |
| `queue/<id>-verify/` | the verify step: `verify.json` (checker stream-json, then its result event), `verify` (the `V:` verdict text), `verify-verdict` (`pass` or `fail`, the one word `vibe queue state` reads), `verify-skip` (`no verify skill` or empty, written before the checker starts), `agent/evidence/` (screenshots, logs) |
| `archive/<YYYY-MM>/<id>/` | reviewed jobs (`vibe queue archive`); the runner deletes each after 30 days |
| `web/` | the queue page: the React build of the repo's `web/` (`install.sh`) |
| `paused`, `fails` | `vibe queue pause`, or the breaker's `<id>: <note>`; the count of quick failures in a row |
| `limit` | no starts before this epoch: the latest usage-limit reset, or 15 min after an API 5xx or a connection error |
| `fault` | no starts: one line, the environment fault or the failed check; only the runner deletes it |
| `warn` | the preflight's warnings, one per line |
| `wait-seen` | the news lines of the last `vibe queue wait` read: the next `wait` starts from them |
| `babysit` | the babysit session's URL (`vibe queue babysit`); `vibe queue state` adds its `busy`/`idle`/`gone`/`unknown` from the agent's `sessions/*.json` |

The job finds its dir in `$VIBE_JOB_DIR` (`queue/<id>/agent/`). Job settings:
[`claude/vibe-job-settings.json`](../claude/vibe-job-settings.json) — no
unsandboxed retry, no push to `main`/`master`, no `gh pr merge`, no `ssh`/`scp`/`sftp`, no read of `~/.ssh`.
Its `env` sets `GIT_ALLOW_PROTOCOL=https:file` and `RSYNC_RSH=false`, so `git` and `rsync` start no ssh unless a command overrides them.
The job settings deny a Bash command that names `GIT_ALLOW_PROTOCOL`, `RSYNC_RSH` or `GIT_SSH`, a `git commit -m` message included.
The deny rules do not match a clustered short flag such as `rsync -ave ssh`, so that rsync command still starts ssh. File tools
(Write, Edit, NotebookEdit) are fenced to the worktree and the job dir by
`blockWritesOutsideWorkingDirectories`; the runners pass `--add-dir "$VIBE_JOB_DIR"`.
The sandbox may not write `queue/` or `~/.local/state/gpu-queue`: the runner runs git in `worktree` and TERMs `agent-pid` unsandboxed.
The Gemini adapter, [`gemini/vibe-job.sh`](../gemini/vibe-job.sh), reads none of these settings: its head comment holds its fence, [`gemini/README.md`](../gemini/README.md) its traps.

## Babysit

One chat session watches the whole queue and takes the reviews. Sessions that add a job stop after `queued <id>`.

- Start prompt: `Babysit the vibe queue: use the dev-queue-babysit skill.` (the page's "New babysit session" link).
- It runs `vibe queue babysit <its URL>`, then keeps `vibe queue wait` running in the background.
- News: a job ends `done`, `failed`, `blocked` or `skipped`; its PR is `merged` or `closed`; a new `needs_you[]` or `notes[]` entry; a new `fault`, once until the runner deletes it; a new `warn` line. `wait` reads the state every 30 s (`VIBE_WAIT_EVERY`) and prints the lines not in `wait-seen`, the lines of its last read. A failed read exits 1.
- One `wait` at a time: two share `wait-seen` and split the news.
- Per batch of news: one short message and one push notification. A batch of only `warn` lines gets no push. No news: it says nothing.
- Alone it only reads. It merges, retries, answers, starts or cancels on your word only.

## Turns and minutes per job

The PR footer line ends with the job's size, from the last `result` event of `queue/<id>/log`:

```text
40 turns · 11m
```

- `turns` is `num_turns`; `m` is `duration_ms` in minutes.

## What breaks it

- `fault` names the Claude login or token → run `claude /login`, or write a new token file (step 1). Settings shows the account the jobs use. After an update, `-p` can default to `--bare`, which does not read the login: give `claude/vibe-job.sh` the opt-out.
- `paused` holds a note → 3 jobs in a row failed, each in under 5 min; read their logs, repair the cause, run `vibe queue resume`.
- `fault` names the sandbox → AppArmor blocks bwrap; add its profile (code.claude.com/docs/en/sandboxing).
- `fault` names the Claude CLI → a `claude` update changed or removed a flag; change the call in the `claude/vibe-*.sh` adapters.
- A job `failed`, note `agent killed (SIGKILL)` → past its memory cap, or oomd under memory pressure; raise `memory_max=`, then restart the runner.
- `no systemd user manager` in the runner log → `systemd-run --user --scope true` fails there; jobs run uncapped in the service's cgroup, where one oomd kill takes them all.
- A job `failed`, note `job process died twice` → the process died on both runs (reboot, oomd); read `runner.log` and `log`, then queue it again.
- A job `skipped`, note `uncommitted changes` → that worktree is dirty; commit or clean it.
- Your `pre-push` hook does not run on the runner's push → move a test into `.vibe-jobs/gate`. A push that adds or changes an LFS-tracked file: the runner refuses it (`git-lfs: push by hand`) → push the branch yourself.
- `vibe queue run` started inside a sandboxed session → its jobs inherit that sandbox; use the service.
- `/dev` returns 404 → no serve path yet; step 3. `401 ... must be root` → run it with `sudo`.
- The Home Screen icon opens the page with browser controls → you added it at `/queue/`; remove it, then add a new one from `/dev/`.
