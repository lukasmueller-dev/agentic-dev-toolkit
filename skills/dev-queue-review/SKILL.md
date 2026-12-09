---
name: dev-queue-review
description: "Reviews the vibe queue from its state document (`vibe queue state`): proposes one action per row that needs the human, has a PR to review or waits staged — start, ready, retry, fix, drop, archive — one decision for a SPEC.md chain, walks the repos one at a time, carries out only the approved actions with `vibe` commands and gives the merge order; the user merges. Use when the user says 'review the jobs', 'review the queue', 'check in', 'what did the agents do', 'start the staged jobs', 'merge the agent PRs', or wants the queue's results triaged."
disable-model-invocation: true
---

# Queue review

Turn the queue's state into decisions and carry them out. Queue layout:
`docs/vibe-queue.md` in the toolkit; the document's fields:
`docs/queue-state.schema.json`.

## Hard boundaries — never do these

- **Never merge a PR.** You mark it ready and give the merge order; the user merges.
- **Never carry out a row without approval of its repo's rows**.
- **Never start a staged job the user did not approve.**
- **Never change code or a job's files.** The user's words go through `vibe queue retry` or `fix`.
- **Never archive a row you did not carry out.** A skipped row stays for the next review.
- **Change the queue and the PRs only with `vibe` commands.** `vibe queue ready` refuses a PR with a failing check or a `SPEC.md` or `HANDOFF.md` in its diff.

## Phase 1 — Read

1. Run `vibe queue state` outside the sandbox. It prints one JSON document.
   On a client it stops with "the queue runs on the server": tell the user to run the review on the server.
2. Show one header line: `paused`, `limit` (a reset time), `machines[]` busy of slots.
3. The rows:
   - each entry of `needs_you[]` (`kind`, `id`, `text`);
   - each job of `jobs[]` with state `staged`;
   - each job with state `done`, `pr` null, no dir in `needs_you[]` and no running, `gpu` or queued group: a report to read.
     Skip it when its `job` file has `card=<ext>` and `vibe ext list` names `<ext>`: that extension's card holds the job;
   - each `- ` line of `~/.local/state/vibe/triage.md`, when it exists: a PR problem of `vibe job triage` (a conflict, red CI, a comment).
4. Commands take job dirs only. A `needs_you[]` `id` can be a group key (`<repo>#<branch>`) instead:
   - a group key: the jobs of its `groups[]` entry (`jobs`);
   - a `review` row of a job: each job of `jobs[]` with the same `pr`; a `/fix` job on the branch shares its PR.
   The dirs of a job are the distinct `dir` values of its `steps[]`, in order: steps share a dir, and `vibe queue archive` stops at a repeated one.
5. For each row, read the last dir of the job (the last of step 4) under `~/.local/state/vibe/queue/` (under `$XDG_STATE_HOME` when set):
   `pr.md` (title, TL;DR and the `**Review:**` line of a review round), `report.md`, `result`, and the tail of `log` for `failed` or `timeout`.

## Phase 2 — Propose

One action per row:

| Row | Actions | Command |
| --- | --- | --- |
| staged job | `start`, `cancel` | `vibe queue start <id>...`, `vibe queue cancel <id>` |
| `review` | `ready`, `fix`, `drop` | `vibe queue ready <pr-url>...`; `vibe queue fix <pr-url> <what>` |
| `blocked` | `retry` with the answer, `drop` | `vibe queue retry <id> <answer>`: it sends the answer to a `HANDOFF.md` |
| `failed`, `timeout`, `skipped` | `retry` with the cause, `drop` | `vibe queue retry <id> [<note>]` |
| `skipped`, note `stopped after 2 failures` | `reset`, `drop` | the `vibe job reset <repo> <job>` of the note |
| `checks` | `fix`, `drop` | `vibe queue fix <pr-url> <the failed check>` |
| `checks`, job `pr` null (`V: dirty`: nothing pushed) | `restage`, `drop` | `restage` below; first the verifier's uncommitted change |
| `no_pr` | `restage`, `drop` | `dev-queue-stage` |
| done job, no PR | `ack` | none |
| triage line | `fix`, `skip` | `vibe queue fix <pr-url> <the line>` |

- `drop`: the user closes the PR on GitHub (give the link); then archive the row.
- `ack`: a report to read, or nothing left to do; the row is archived.
- `skip`: nothing. A triage line comes back while the problem stays.
- `restage`: the runner could not push or open the PR. `dev-queue-stage` one job on the same branch; its runner pushes and opens the PR.
  `V: dirty` with an uncommitted change: `dev-queue-stage` refuses the worktree, and this skill changes no code.
  Show the worktree (the `worktree` file of the job dir) and `git -C <worktree> status`. The user commits or discards the change; then `restage`.
- A chain (`groups[]`) is one decision. A job of it queued, running or `gpu`: no action; show its `progress`.

Show the whole action table grouped by repo: one `### <repo>` heading per repo,
then `# · id · kind · title · context · TL;DR · action · why`. Do not ask for approval yet.

## Phase 3 — Walk each repo

For each repo in table order:

1. Show its rows again with the full context: the `Context` line, the TL;DR, the Verify line of a PR, the blocker of a blocked job.
2. For a `blocked` row, ask the question the job is blocked on.
3. **Stop and wait for approval of these rows.** Apply every change the user asks for, then show the rows again.
4. Carry out the approved rows top to bottom. Report each as one line. A failed command stops that row only: report the error and go on.
5. `vibe queue archive` with every dir of each job (Phase 1 step 4) of each `ready`, `drop`, `ack`, `fix`, `restage`, `reset` and `cancel` row carried out.
   For a group: each done job of it. `retry` archives the dir it names; archive the other dirs of its job after it; `start` and `skip` archive nothing.
6. After `ready`: `vibe queue merge-order <repo>` gives the order. Show it, one line per PR, and name the PRs that can conflict.
7. **Stop and wait before the next repo.** Ask only: "Next: `<repo>` (`<n>` rows)?"
   On yes, start at step 1 for it. On no, skip it; its rows stay for the next review.

## Done

Done when every repo the user said yes to is walked and its approved rows are carried out.
Report in at most 6 lines: started, marked ready, retried, archived, and `Decisions/risks:`.
Leftover worktrees: suggest the `dev-worktree-cleanup` skill.
