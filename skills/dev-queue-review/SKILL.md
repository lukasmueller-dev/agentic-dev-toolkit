---
name: dev-queue-review
description: "Reviews the vibe queue from its state document (`vibe queue state`): proposes one action per row that needs the human, has a PR to review or waits staged — start, keep, retry, fix, drop, archive — one decision for a SPEC.md chain, walks the repos one at a time and carries out only the approved actions with `vibe` commands; the runner merges. Also runs the one babysit session: it waits on `vibe queue wait`, reports each batch of news and acts only on the user's word. Use when the user says 'review the jobs', 'review the queue', 'check in', 'what did the agents do', 'start the staged jobs', 'babysit the queue', or wants the queue's results checked."
disable-model-invocation: true
---

# Queue review

Turn the queue's state into decisions and carry them out. Queue layout:
`docs/vibe-queue.md` in the toolkit; the document's fields:
`docs/queue-state.schema.json`.
A start prompt with "Babysit" runs the `## Babysit` loop; it uses the phases below for each review.

## How to ask

Ask each decision below as a multiple-choice question when the agent has a tool for it; else as a typed reply.
A box answers one row or one step, and approves that row or step only.

- A merge approval: the options "Not now", then "Merge". Mark neither "(Recommended)".
- A needs-you line with options (`[a] [b]`): one option per bracket; the text of the line is the question.
- The babysit's one step for the user: the step is the question.
  A step with one action gets that action and "Not now".
- Put the recommended option first and mark it "(Recommended)", except for a merge.
- One option: add "Not now". More than 4 options, or a label too long for a box: use the typed reply.
- After a box, only a chosen option is the user's word. Any other result is not: free text, an empty answer, a cancel, an error.
  Do nothing for that row; ask again.
- A typed reply is the user's word where no box was asked: no box tool, Phase 3 step 3 (approval of a repo's rows), step 6 ("Next: `<repo>`?").
  A typed approval at step 3 covers the table's actions, not a merge. A merge needs its own word: the "Merge" option, or a typed reply that names the PR.
- A box answer holds for the state it asked about. After it, run `vibe queue state` again.
  If the row changed, or the PR has a new head, drop the answer and ask again.

## Hard boundaries — never do these

- **Never merge a PR or mark it ready without the user's word.** The runner does both; `jobs[].merge` shows what keeps a PR open.
- **Never carry out a row without approval of its repo's rows**.
- **Never start a staged job the user did not approve.**
- **Never change code or a job's files.** The user's words go through `vibe queue retry` or `fix`.
- **Never archive a row you did not carry out.** A skipped row stays for the next review.
- **Change the queue and the PRs only with `vibe` commands.** One exception: a merge on the user's word uses `gh pr merge` (no `vibe` command merges).

## Phase 1 — Read

1. Run `vibe queue state` outside the sandbox. It prints one JSON document.
2. Show one header line: `paused`, `limit` (a reset time), `machines[]` busy.
3. The rows:
   - each entry of `needs_you[]` (`kind`, `id`, `text`, `options`);
   - each job of `jobs[]` with state `staged`;
   - each job with state `done`, `pr` null, no dir in `needs_you[]` and no running or queued group: a report to read.
4. Commands take job dirs only. A `line` `id` is `<dir>:<line number>`.
   The dirs of a job are the distinct `dir` values of its `steps[]`, in order: steps share a dir, and `vibe queue archive` stops at a repeated one.
5. For each row, read the last dir of the job (the last of step 4) under `~/.local/state/vibe/queue/` (under `$XDG_STATE_HOME` when set):
   `pr.md` (title and Changed line), `pr-body.md` (its Why and Trust lines), `report.md`, `fix-draft.md`, `result`, and the tail of `log` for `failed`.

## Phase 2 — Propose

One action per row:

| Row | Actions | Command |
| --- | --- | --- |
| staged job | `start`, `cancel` | `vibe queue start <id>...`, `vibe queue cancel <id>` |
| `line` | `choose` an option, `clear` | `vibe queue choose <dir> <n> [<option>]`: a done job with a PR gets a fix job, else a retry; no option clears it; a report job below |
| `failed`, job state `blocked` | `retry` with the answer, `drop` | `vibe queue retry <id> <answer>`: it sends the answer to a `HANDOFF.md` |
| `failed`, job state `failed` or `skipped` | `retry` with the cause, `drop` | `vibe queue retry <id> [<note>]` |
| `failed`, job `pr` `push failed` or `PR not created` | `restage`, `drop` | `dev-queue-add` |
| `failed`, text `V: fail` or `V: verify failed` | `fix`, `drop` | `vibe queue fix <pr-url> <the failed check>` |
| `failed`, text `V: dirty` (nothing pushed) | `restage`, `drop` | `restage` below; first the verifier's uncommitted change |
| `merge` | `keep`, `fix`, `drop` | none; `vibe queue fix <pr-url> <what>` |
| `conflict` | `fix`, `drop` | `vibe queue fix <pr-url> <merge the base in>` |
| done job, no PR | `ack` | none |

- `keep`: the runner merges the PR once `merge.blocks` is empty; the row stays in the queue.
- `drop`: the user closes the PR on GitHub (give the link); then archive the row.
- `ack`: a report to read, or nothing left to do; the row is archived.
- `restage`: the runner could not push or open the PR. `dev-queue-add` one job on the same branch; its runner pushes and opens the PR.
  `V: dirty` with an uncommitted change: `dev-queue-add` refuses the worktree, and this skill changes no code.
  Show the worktree (the `worktree` file of the job dir) and `git -C <worktree> status`. The user commits or discards the change; then `restage`.
- A `line` of a report job (`output=report`): ask the lines of one job in file order.
  - `fix`: `choose` queues one fix job from `fix-draft.md`. Show its title and its done-when before you ask.
  - `skip`: `choose` records the answer only.
  - `discuss`: start a session in the repo of the job when the agent has a tool for it, and give its link; else show the start prompt as text.
    The start prompt holds the line and its finding from `report.md`. It says: discuss the design with the user; the user queues the result;
    a decision to keep the code as it is goes to `PROJECT_STATUS.md`.
    After you start the session or show the prompt, run `vibe queue choose <dir> <n> discuss`.
  - `choose` archives a `done` report job when you answer its last open line.
- A chain (`groups[]`) is one decision. A job of it queued or running: no action; show its `progress`.

Show the whole action table grouped by repo: one `### <repo>` heading per repo,
then `# · id · kind · title · context · Changed · action · why`. Do not ask for approval yet.

## Phase 3 — Walk each repo

For each repo in table order:

1. Show its rows again with the full context: the job's `context`, the Changed and Trust lines of a PR, the blocker of a blocked job.
2. For a `blocked` row, ask the question the job is blocked on (How to ask).
3. **Stop and wait for approval of these rows.** Apply every change the user asks for, then show the rows again.
4. Carry out the approved rows top to bottom. Report each as one line. A failed command stops that row only: report the error and go on.
5. `vibe queue archive` with every dir of each job (Phase 1 step 4) of each `drop`, `ack`, `fix`, `restage` and `cancel` row carried out.
   For a group: each done job of it. `retry` archives the dir it names; archive the other dirs of its job after it; `start` and `skip` archive nothing.
6. **Stop and wait before the next repo.** Ask only: "Next: `<repo>` (`<n>` rows)?"
   On yes, start at step 1 for it. On no, skip it; its rows stay for the next review.

## Done

Done when every repo the user said yes to is walked and its approved rows are carried out.
Report in at most 6 lines: started, retried, archived, and `Decisions/risks:`.
Leftover worktrees: suggest the `dev-worktree-cleanup` skill.

## Babysit

One babysit session watches the whole queue, reports, and takes the reviews.
Other sessions add jobs with `dev-queue-add` and stop. Any session can still run a review.

Start prompt: `Babysit the vibe queue: use the dev-queue-review skill.`

### Register

1. Get this session's id. In the desktop or web app: `jq -r '.bridgeSessionId // empty' ~/.claude/sessions/"$CLAUDE_PID".json`.
2. An id: run `vibe queue babysit https://claude.ai/code/<id>` outside the sandbox. The page links this session.
   No id: this is a terminal session. Tell the user that the page shows no link to it.
3. Name the session `Babysit: vibe queue` if the agent can rename it.
4. Run `vibe queue state`. Write one short message: what needs the user now (`needs_you[]`), and the one step for the user, asked as in How to ask.
   `wait` reports each change since the last `wait` of any session. Its first lines can repeat this message.

### Loop

1. Run `vibe queue wait` outside the sandbox as a background command with the longest timeout.
2. `wait` prints lines (`<state> <id> <pr>`, `needs-you <id> <text>`):
   - Run `vibe queue state`.
   - Write one short message: what changed, what needs the user, and the one step for the user, asked as in How to ask.
   - Send one push notification with the first line of the message.
   - Run `wait` again.
3. `wait` ends with no lines (its timeout): run it again and say nothing.
4. `wait` exits non-zero: tell the user its error. Do not run it again until the user answers.

### What it does alone

- Read only: the state, the PR, its diff, a clone of the PR head in `mktemp -d`, the PR's check line.
- On the user's word only (ask a merge as in How to ask): merge (`gh pr merge <n> -R <repo URL> --merge --delete-branch`, the one non-`vibe` write), `retry`, `choose`, `start`, `cancel`.
  The user's word for one row is its approval; carry out that row only.
  The runner still merges a PR with no `merge.blocks` by itself.
- Before each answer, run `vibe queue state` again. The state is the truth, not the chat.
- A review the user asks for: Phases 1–3 above.
