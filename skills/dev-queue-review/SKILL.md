---
name: dev-queue-review
description: "Reviews the whole vibe queue one time from its state document (`vibe queue state`): proposes one action per row that needs the human, has a PR to review or waits staged — start, merge, keep, retry, fix, drop, archive — one decision for a SPEC.md chain, walks the repos one at a time and carries out only the approved actions with `vibe` commands. Use when the user says 'review the jobs', 'review the queue', 'check in', 'what did the agents do', 'start the staged jobs', or wants the queue's results checked. The babysit session (`dev-queue-babysit`) applies its row rules."
disable-model-invocation: true
---

# Queue review

Turn the queue's state into decisions and carry them out: one pass over every open row, in any session.
Queue layout: `docs/vibe-queue.md` in the toolkit; the document's fields: `docs/queue-state.schema.json`.
`dev-queue-babysit` applies the boundaries, "How to ask", Phase 1 and Phase 2 to each row it reports.

## Hard boundaries — never do these

- **Never merge a PR or mark it ready without the user's word.** The runner does both by itself; `jobs[].merge` shows what keeps a PR open.
- **Never carry out a row the user did not approve.** A staged job is a row: it starts only on approval.
- **Never change code or a job's files.** The user's words go through `vibe queue retry` or `fix`.
- **Never archive a row you did not carry out.** A skipped row stays for the next review.
- **Change the queue and the PRs only with `vibe` commands.** One exception: a merge on the user's word uses `gh pr merge` (no `vibe` command merges).

## How to ask

Before each question, write its context as a message to the user. A progress note or the text of a box is not enough.
The user opened no report and no PR ("Before you ask" in the global memory).

- Per job, 2 or 3 lines: what the job did. For a PR: what keeps it open.
- Per row with one sensible action: one or two sentences in plain words, then `→` and the action. A `skip` or a `drop` gives its reason. The row number comes last, in brackets.
  Example: "A comment says that the check logs one time per second, but the code logs on each call. → A fix job corrects the comment. (row 7)"
- Per row where the user chooses or gives a fact: a block of at most 6 lines. What, why the user must decide, the effect of each answer, what waits for the answer.
- One box holds one question. Its context is directly above it.
- A question names its things in words: never only a row number, a job id or a PR number.
- A reason comes from the job's files or from the code. If neither gives it, say so.

Ask each decision as a multiple-choice question (a box) when the agent has a tool for it; else as a typed reply.
A box answers one row or one step, and approves that row or step only.

- A needs-you line with options (`[a] [b]`): one option per bracket; the text of the line is the question.
- A merge: the options "Not now", then "Merge". Mark neither "(Recommended)".
- Any other box: the recommended option first, marked "(Recommended)".
- One option: add "Not now". More than 4 options, or a label too long for a box: use the typed reply.
- After a box, only a chosen option is the user's word. Any other result is not: free text, an empty answer, a cancel, an error.
  Do nothing for that row; ask again.
- A typed reply is the user's word where no box was asked: no box tool, Phase 3 step 2 (approval of a repo's rows with a plan), step 6 ("Next: `<repo>`?").
  A typed approval at step 2 covers the actions of those rows, not a merge. A merge needs its own word: the "Merge" option, or a typed reply that names the PR.
- An answer holds for the state it asked about. After it, run `vibe queue state` again.
  If the row changed, or the PR has a new head, drop the answer and ask again.

## Phase 1 — Read

1. Run `vibe queue state` outside the sandbox. It prints one JSON document.
2. Show one header line: `paused`, `limit` (a reset time), `fault`, `warn`, `machines[]` busy.
3. The rows:
   - each entry of `needs_you[]` (`kind`, `id`, `text`, `options`);
   - each job of `jobs[]` with state `staged`;
   - each job with state `done`, `pr` null, no dir in `needs_you[]` and no running or queued group: a report to read.

   Each entry of `notes[]` (`id`, `text`) is not a row. Show it with the row of its job, or on a line of its own when its job has no row.
   A note needs no answer and blocks no merge.
4. Commands take job dirs only. A `line` `id` is `<dir>:<line number>`.
   The dirs of a job are the distinct `dir` values of its `steps[]`, in order: steps share a dir, and `vibe queue archive` stops at a repeated one.
5. For each row, read the last dir of the job (the last of step 4) under `~/.local/state/vibe/queue/` (under `$XDG_STATE_HOME` when set):
   `pr.md` (title and Changed line), `pr-body.md` (its Why and Trust lines), `report.md`, `fix-draft.md`, `result`, and the tail of `log` for `failed`.

## Phase 2 — Propose

One action per row:

| Row | Actions | Command |
| --- | --- | --- |
| staged job | `start`, `cancel` | `vibe queue start <id>...`, `vibe queue cancel <id>` |
| `line` | `choose` an option, `clear` | `vibe queue choose <dir> <n> [<option>]`: `skip` on a done job only records it; another option on a done job with a PR gets a fix job, else a retry; no option clears it; a report job below |
| `failed`, job state `blocked` | `retry` with the answer, `drop` | `vibe queue retry <id> <answer>`: it sends the answer to a `HANDOFF.md` |
| `failed`, job state `failed` or `skipped` | `retry` with the cause, `drop` | `vibe queue retry <id> [<note>]` |
| `failed`, job `pr` `push failed` or `PR not created` | `retry`, `drop` | `vibe queue retry <id>`: the new job keeps the worktree; its runner pushes and opens the PR |
| `failed`, text `V: fail` or `V: verify failed` | `fix`, `drop` | `vibe queue fix <pr-url> <the failed check>` |
| `failed`, text `V: dirty` (nothing pushed) | `retry`, `drop` | `vibe queue retry <id>`, after the user settles the verifier's change (below) |
| `merge` | `merge`, `keep`, `fix`, `drop` | `gh pr merge <n> -R <repo URL> --merge --delete-branch`; `vibe queue fix <pr-url> <what>` |
| `conflict` | `fix`, `drop` | `vibe queue fix <pr-url> <merge the base in>` |
| done job, no PR | `ack` | none |

- `merge`: only on the user's own word for that PR (How to ask). The runner archives the job after the merge.
- `keep`: the runner merges the PR once `merge.blocks` is empty; the row stays in the queue.
- `drop`: the user closes the PR on GitHub (give the link); then archive the row.
- `ack`: a report to read, or nothing left to do; the row is archived.
- `V: dirty`: the verifier left an uncommitted change, and this skill changes no code.
  Show the worktree (the `worktree` file of the job dir) and `git -C <worktree> status`. The user commits or discards the change; then `retry`.
- A `line` of a report job (`output=report`): ask the lines of one job in file order.
  - `fix`: `choose` queues one fix job from `fix-draft.md`. Show its title and its done-when before you ask.
  - `skip`: `choose` records the answer only.
  - `discuss`: start a session in the job's repo and give its link. If you have no tool for that, show the start prompt as text.
    The start prompt holds the line and its finding from `report.md`, and one warning line if the finding touches a hardware limit or user data. It says:
    - write no code before the design is settled;
    - read the code for this finding first;
    - the first reply is a decision brief with all 5 lines, because an agent raised the topic ("Before you ask" in the global memory);
    - a diff or `file:line` refs come only when the user asks;
    - the user queues the result;
    - a decision to keep the code as it is goes to `PROJECT_STATUS.md`.

    The prompt does not tell the session to show a diff.
    After you start the session or show the prompt, run `vibe queue choose <dir> <n> discuss`.
  - `choose` archives a `done` report job when no line with options is open. A note does not keep it in the queue.
- A chain (`groups[]`) is one decision. A job of it queued or running: no action; show its `progress`.
- After a row is carried out: `vibe queue archive` with every dir of its job (Phase 1 step 4) for `drop`, `ack`, `fix` and `cancel`.
  For a group: each done job of it. `retry` archives the dir it names; archive the other dirs of its job after it.
  `start`, `skip`, `keep` and `merge` archive nothing.

Number the rows in repo order. A row has a plan when it has one sensible action.
Show an overview, not a table: one line with the number of rows and repos, then one line per repo.
A repo line gives its number of rows, how many have a plan, and how many need a choice or a fact from the user.
Example: "`repo-a`: 6 rows. 5 have a plan, 1 needs a fact from you."
Show the table of all rows only when the user asks: one `### <repo>` heading per repo,
then `# · id · kind · title · context · Changed · action · why`. Do not ask for approval yet.

## Phase 3 — Walk each repo

For each repo, in the order of the row numbers:

1. Write its rows with a plan as text (How to ask).
2. **Stop and wait for one approval of these rows.** Apply every change the user asks for, then write the rows again.
3. Each row where the user chooses or gives a fact gets its block and its own question (How to ask), for example the question a `blocked` job waits on.
   Each `merge` gets its own question too, because the approval of step 2 does not cover it.
4. Carry out the approved and answered rows top to bottom. An answer holds only for the state of its question (How to ask).
   Report each row as one line. A failed command stops that row only: report the error and go on.
5. Archive as Phase 2 says.
6. **Stop and wait before the next repo.** Ask only: "Next: `<repo>` (`<n>` rows)?"
   On yes, start at step 1 for it. On no, skip it; its rows stay for the next review.

## Done

Done when every repo the user said yes to is walked and its approved rows are carried out.
Report in at most 6 lines: started, merged, retried, archived, and `Decisions/risks:`.
Leftover worktrees: suggest the `dev-worktree-cleanup` skill.
