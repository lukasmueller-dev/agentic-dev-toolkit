---
name: queue-review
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
3. The rows: each entry of `needs_you[]` (`kind`, `id`, `text`), and each job of `jobs[]` with state `staged`.
   `id` is the queue dir to act on (a review round or a verify step too), a group key (`<repo>#<branch>`) or a feature slug.
4. For each row, read the job dir `~/.local/state/vibe/queue/<id>/` (under `$XDG_STATE_HOME` when set):
   `pr.md` (title and TL;DR), `report.md`, `result`, and the tail of `log` for `failed` or `timeout`.
   A group key: the jobs of its `groups[]` entry. A feature slug: its `features[]` entry and members.

## Phase 2 — Propose

One action per row:

| Row `kind` | Actions | Command |
| --- | --- | --- |
| staged job | `start`, `cancel` | `vibe queue start <id>...`, `vibe queue cancel <id>` |
| `review` | `ready`, `fix`, `hold`, `drop` | `vibe queue ready <pr-url>...`; `vibe queue fix <pr-url> <what>` |
| `blocked` | `answer`, `hold`, `drop` | `vibe queue answer <id> <answer>` |
| `failed`, `timeout`, `skipped` | `retry` with the cause, `drop` | `vibe queue retry <id> [<note>]` |
| `checks` | `fix`, `hold`, `drop` | `vibe queue fix <pr-url> <the failed check>` |
| `no_pr` | `retry`, `hold`; a feature member: `queue-stage` a job for it, or `drop` | as above |
| `held` | any action above, after the user's note | as above |
| `test` | ask "Did your human test pass?" (the feature file's `Human test:` line): yes → `ready`, no → `hold` | `vibe queue ready --feature <slug>` |
| `merge` | `archive` when each member PR is merged | `vibe feature archive <slug>` |

- `hold`: `vibe queue hold <id> <the user's note>`; the row stays first in every review.
- `drop`: the user closes the PR on GitHub (give the link); then archive the row. A feature: `vibe feature archive <slug>` after its PRs close.
- `ack`: a report to read, or nothing left to do; the row is archived.
- A lane or chain (`groups[]`) is one decision. A job of it queued or running: no action; show its `progress`.

Show the features first, then the whole action table grouped by repo: one `### <repo>` heading per repo,
`held` rows first, then `# · id · kind · title · context · TL;DR · action · why`. Do not ask for approval yet.

## Phase 3 — Walk the features, then each repo

For each feature, then each repo in table order:

1. Show its rows again with the full context: the `Context` line, the TL;DR, the Verify line of a PR, the blocker of a blocked job.
2. For an `answer` row, ask the question the job is blocked on.
3. **Stop and wait for approval of these rows.** Apply every change the user asks for, then show the rows again.
4. Carry out the approved rows top to bottom. Report each as one line. A failed command stops that row only: report the error and go on.
5. `vibe queue archive <id>...` for every `ready`, `drop` and `ack` row carried out; for a group, each done job of it.
   `answer`, `retry` and `fix` archive or keep their own jobs; `hold`, `start` and `cancel` archive nothing.
6. After `ready`: `vibe queue merge-order <repo>` gives the order. Show it, one line per PR, and name the PRs that can conflict.
   A feature: one order across its repos; a repo that owns a contract row merges first.
7. **Stop and wait before the next feature or repo.** Ask only: "Next: `<repo>` (`<n>` rows)?"
   On yes, start at step 1 for it. On no, skip it; its rows stay for the next review.

## Done

Done when every feature and repo the user said yes to is walked and its approved rows are carried out.
Report in at most 6 lines: started, marked ready, answered or retried, held, archived, and `Decisions/risks:`.
Leftover worktrees: suggest the `worktree-cleanup` skill.
