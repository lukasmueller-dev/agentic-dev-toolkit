---
name: dev-queue-review
description: "Reviews the vibe queue from its state document (`vibe queue state`): proposes one action per row that needs the human, has a PR to review or waits staged — start, ready, answer, retry, fix, hold, drop, archive — one decision for a lane, a SPEC.md chain or a feature, walks the features and then the repos one at a time, carries out only the approved actions with `vibe` commands and gives the merge order; the user merges. Use when the user says 'review the jobs', 'review the queue', 'check in', 'what did the agents do', 'start the staged jobs', 'merge the agent PRs', or wants the queue's results triaged."
disable-model-invocation: true
---

# Queue review

Turn the queue's state into decisions and carry them out. Queue layout:
`docs/vibe-queue.md` in the toolkit; the document's fields:
`docs/queue-state.schema.json`.

## Hard boundaries — never do these

- **Never merge a PR.** You mark it ready and give the merge order; the user merges.
- **Never carry out a row without approval of its repo's rows**, or of its feature.
- **Never start a staged job the user did not approve.**
- **Never mark ready one PR of a feature alone.** `vibe queue ready --feature` marks all its PRs, after the user says the human test passed.
- **Never change code or a job's files.** The user's words go through `vibe queue answer`, `retry` or `fix`.
- **Never archive a row you did not carry out.** A skipped row stays for the next review.
- **Change the queue and the PRs only with `vibe` commands.** `vibe queue ready` refuses a PR with a failing check or a `SPEC.md` or `HANDOFF.md` in its diff.

## Phase 1 — Read

1. Run `vibe queue state` outside the sandbox. It prints one JSON document.
   On a client it stops with "the queue runs on the server": tell the user to run the review on the server.
2. Show one header line: `paused`, `limit` (a reset time), `machines[]` busy of slots.
3. The rows:
   - each entry of `needs_you[]` (`kind`, `id`, `text`);
   - each job of `jobs[]` with state `staged` or `held`. A held job is not in `needs_you[]`; its note is the `held` file of its dir;
   - each job with state `done`, `pr` null, no dir in `needs_you[]` and no running, `gpu` or queued group: a report to read.
     Skip it when its `job` file has `card=<ext>` and `vibe ext list` names `<ext>`: that extension's card holds the job;
   - each `- ` line of `~/.local/state/vibe/triage.md`, when it exists: a PR problem of `vibe job triage` (a conflict, red CI, a comment).
4. Commands take job dirs only. A `needs_you[]` `id` can be a group key (`<repo>#<branch>`) or a feature slug instead:
   - a group key: the jobs of its `groups[]` entry (`jobs`);
   - a feature slug: each job of `jobs[]` whose `group` is the slug;
   - a `review` row of a job: each job of `jobs[]` with the same `pr`; a `/fix` job on the branch shares its PR.
   The dirs of a job are the distinct `dir` values of its `steps[]`, in order: steps share a dir, and `vibe queue archive` stops at a repeated one.
5. For each row, read the last dir of the job (the last of step 4) under `~/.local/state/vibe/queue/` (under `$XDG_STATE_HOME` when set):
   `pr.md` (title, TL;DR and the `**Review:**` line of a review round), `report.md`, `result`, and the tail of `log` for `failed` or `timeout`.
   A feature: its `features[]` entry and the feature file `~/.local/state/vibe/features/<slug>.md`.

## Phase 2 — Propose

One action per row:

| Row | Actions | Command |
| --- | --- | --- |
| staged job | `start`, `cancel` | `vibe queue start <id>...`, `vibe queue cancel <id>` |
| held job | any action of its kind, after the user reads the note | as below |
| `review` | `ready`, `fix`, `hold`, `drop` | `vibe queue ready <pr-url>...`; `vibe queue fix <pr-url> <what>` |
| `blocked` | `answer`, `hold`, `drop`; text `contract …`: `contract` | `vibe queue retry <id> <answer>`: it sends the answer to a `HANDOFF.md` |
| `failed`, `timeout`, `skipped` | `retry` with the cause, `drop` | `vibe queue retry <id> [<note>]` |
| `skipped`, note `stopped after 2 failures` | `reset`, `drop` | the `vibe job reset <repo> <job>` of the note |
| `checks` | `fix`, `hold`, `drop` | `vibe queue fix <pr-url> <the failed check>` |
| `checks`, job `pr` null (`V: dirty`: nothing pushed) | `restage`, `hold`, `drop` | `restage` below; first the verifier's uncommitted change |
| `no_pr` | `restage`, `hold`, `drop` | `dev-queue-stage` |
| `held` (a feature member) | any action of its member's job | as above |
| `test` | ask "Did your human test pass?" (the feature file's `Human test:` line): yes → `ready`, no → `skip`, or `fix` with what failed | `vibe queue ready --feature <slug>`; `vibe queue fix <pr-url> <what failed>` |
| `merge` | `archive` when each member PR is merged | `vibe feature archive <slug>` |
| done job, no PR | `ack` | none |
| triage line | `fix`, `skip` | `vibe queue fix <pr-url> <the line>` |

- `hold`: `vibe queue hold <id> <the user's note>` for each job of the row; the job stays a row in every review.
- `drop`: the user closes the PR on GitHub (give the link); then archive the row. A feature: `vibe feature archive <slug>` after its PRs close.
- `ack`: a report to read, or nothing left to do; the row is archived.
- `skip`: nothing. A triage line comes back while the problem stays; a `test` row comes back at the next review.
  Never `hold` a `test` row: no command removes a hold, and a held member blocks `vibe queue ready --feature`.
- `restage`: the runner could not push or open the PR. `dev-queue-stage` one job on the same branch; its runner pushes and opens the PR.
  A feature member with no job: `dev-queue-stage` a job for its first milestone.
  `V: dirty` with an uncommitted change: `dev-queue-stage` refuses the worktree, and this skill changes no code.
  Show the worktree (the `worktree` file of the job dir) and `git -C <worktree> status`. The user commits or discards the change; then `restage`.
- `contract`: show the proposal. Write the user's answer into the contract table of the feature file, outside the sandbox.
  Then `vibe queue answer <id> <the new row>`, and `dev-queue-stage` one job per other member whose repo holds a copy: make the copy match the new row.
- A lane or chain (`groups[]`) is one decision. A job of it queued, running or `gpu`: no action; show its `progress`.

Show the features first, then the whole action table grouped by repo: one `### <repo>` heading per repo,
`held` rows first, then `# · id · kind · title · context · TL;DR · action · why`. Do not ask for approval yet.

## Phase 3 — Walk the features, then each repo

For each feature, then each repo in table order:

1. Show its rows again with the full context: the `Context` line, the TL;DR, the Verify line of a PR, the blocker of a blocked job.
2. For an `answer` row, ask the question the job is blocked on.
3. **Stop and wait for approval of these rows.** Apply every change the user asks for, then show the rows again.
4. Carry out the approved rows top to bottom. Report each as one line. A failed command stops that row only: report the error and go on.
5. `vibe queue archive` with every dir of each job (Phase 1 step 4) of each `ready`, `drop`, `ack`, `fix`, `restage`, `reset` and `cancel` row carried out.
   For a group or a feature: each done job of it. A lane on `fix`: nothing; the fix job writes the lane PR from the lane jobs in the queue. `answer` and `retry` archive the dir they name; archive the other dirs of its job after them; `hold`, `start`, `contract` and `skip` archive nothing.
6. After `ready`: `vibe queue merge-order <repo>` gives the order. Show it, one line per PR, and name the PRs that can conflict.
   A feature: one order across its repos; a repo that owns a contract row merges first.
7. **Stop and wait before the next feature or repo.** Ask only: "Next: `<repo>` (`<n>` rows)?"
   On yes, start at step 1 for it. On no, skip it; its rows stay for the next review.

## Done

Done when every feature and repo the user said yes to is walked and its approved rows are carried out.
Report in at most 6 lines: started, marked ready, answered or retried, held, archived, and `Decisions/risks:`.
Leftover worktrees: suggest the `dev-worktree-cleanup` skill.
