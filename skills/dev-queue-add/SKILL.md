---
name: dev-queue-add
description: "Adds the work this session just settled to the vibe queue as headless jobs that each end in a draft PR, and starts them when the user approves the draft: a multiple-choice answer, or the reply 'approve' when the agent has no tool for one. Use when the user says 'queue this', 'put this on the queue', 'let an agent do this', 'stage this', or a discussion has scoped work that an unattended agent should do instead of this session. A big item becomes a SPEC.md on its own branch."
disable-model-invocation: true
argument-hint: "[<task name>]"
---

# Queue add

Add the work the conversation settled to the queue. Approval with "Approve (start)" (with no question tool: the reply "approve") starts the job.
"Approve, hold" only stages it; the user starts a held job later through
`dev-queue-review` (`vibe queue start <id>`). Runner and layout: `docs/vibe-queue.md` in the toolkit.

`vibe queue stage` adds a job. With `--start` it also starts the job. A rule below on "stage" covers both.

## Hard boundaries — never do these

- **Never stage a job without explicit approval of the full draft.**
- **Never create, write or push anything before that approval.**
- **Start a job only on "Approve (start)" (with no question tool: the reply "approve") to its full draft; "Approve, hold" only stages it.**
- **Never stage an item that fails the gate** (Phase 3). Show the failed rule and stop.
- **Never stage on a branch that has a job staged, queued or running** in `vibe queue state`.
- **Never write a `SPEC.md` section the user did not settle.** Grill the gap first.
- **Never change the repo yourself** on the small route.
- **Never write in the queue directory.** Only `vibe` commands change the queue.

## Phase 1 — Harvest

The raw material is the discussion. Collect the goal, the decisions and the
rejected options with the reason, the files that matter, the constraints and
the first step. If the discussion settled no item, say so and stop.

- Repo: the main checkout, as an absolute path. In a worktree, use the parent of `git rev-parse --git-common-dir`.
- Task name: `$ARGUMENTS`, else a short slug. It becomes the branch.

## Phase 2 — Route

- **Small:** one done-when. Route: prompt only.
- **Big:** several milestones. Route: `SPEC.md`.

Propose the route in the draft. The user may change it.

## Phase 3 — Gate

Run `vibe queue state`. An item passes only when all are true:

1. Its done-when names a check a command can make: a test, a metric, a file.
2. It names no person, no physical hardware, no `Blocked` marker, no "with <name>".
3. It changes only its own repo.
4. It needs no login and no secret.
5. No open PR already carries it, unless it is that PR's handoff.
6. Its worktree has no uncommitted change, and no job on its branch is `staged`, `queued` or `running` in `vibe queue state`.

## Phase 4 — Draft

Per job:

- Task, verbatim for the job. Context: the problem and the idea, at most 25 words, no detail.
- Done-when: a check a command can make.
- Check: the done-when as one shell line that exits 0 when it holds; the runner runs it after the agent and after the last review round.
- Branch slug, model, steps. `effort=` only when the user names one.
  - Model: pick it yourself. `opus` for design judgment or a large cut; else `sonnet`.
  - Steps: the ordered `after=` list, comma-separated. Default `code,unslop,blast-radius`:
    `code` runs `/code-review`; `unslop` checks the prose the diff adds, and the PR text.
    `blast-radius` checks for breakage outside the diff and gives a verdict.
    `app` drives the app with the repo's `.claude/skills/verify-*` skill and gives a verdict.
    `blast-radius` and `app` are check steps; they go last in the list.
    Add `app`, or use `-` (no step), only on the user's request.
- Small: add the harvest (decisions, rejected options, files, first step) to the task.
- Big: the full `SPEC.md` from `templates/SPEC.md` (toolkit). Take each section from the conversation.
  Run the `grilling` skill on the sections it left open, and on those only. The gate applies to each milestone.
  One job; its task is "the first open milestone of `SPEC.md`". The runner queues the next milestone when one is done.

## Phase 5 — Approve

Show the draft as one piece: the route, then 4 lines per job, no table:

1. The task.
2. The done-when.
3. The branch, its steps and its `wait=`.
4. Only the non-defaults: `opus`, `merge=manual`.

Add the whole `SPEC.md` for a big item.
**Stop and wait for explicit approval.** Two answers are approval: **start** and **hold**.

- The agent has a tool for a multiple-choice question: ask one, with the options "Approve (start)", then "Approve, hold".
  Keep both labels exact and mark neither "(Recommended)".
  Only a chosen option is approval. Any other result is not: free text (even "approve"), an empty answer, a cancel, an error.
  Start and stage nothing. Apply a change the user asked for, show the draft again, ask again.
- No such tool: end the draft with: "approve" starts it, "approve, hold" only stages it.
  Only the exact reply "approve" or "approve, hold" is approval.
  Any other reply is not: "yes", "ok", "go", and "approve, but use opus" start and stage nothing.
  Apply each change the user asks for, show the draft again, and ask for one of the two replies.

## Phase 6 — Prepare (big)

- Big: outside the sandbox, `git -C <repo> worktree add -b <slug> <repo>/.claude/worktrees/<slug>`.
  Write `SPEC.md` from the template and `HANDOFF.md` from `templates/HANDOFF.md` (toolkit);
  its next action is the first milestone with its done-when. Commit `docs(spec): <slug>`, push.

## Phase 7 — Add

Per approved job, in the order of the draft, write a fresh dir (`mktemp -d`):

- `job`: `repo=<absolute path>`, `branch=<slug>`, `model=<model>`, `context=<context>`, `check=<check>`;
  `effort=<level>` only when the user named one; `after=<steps>` always, `after=` for `-`;
  `merge=manual` only when the user says so at approval: the runner then never merges the PR.
- `prompt.md`: `references/job-prompt.md` with every `<…>` filled.
  The template slot takes `templates/job-pr.md` from the toolkit, verbatim.

Then, outside the sandbox:

- start: `vibe queue stage --start <dir>...`.
- hold: `vibe queue stage <dir>...`.

Two approved jobs that must run in order: add the first as above; then add `wait=<id>` from its `queued <id>` (or `staged <id>`) line to the second's `job`, and add it the same way.

## Done

Done when `vibe queue stage` printed one `queued` (or `staged`) line per job. Report in 2 lines:
the job ids and the route; for a held job, how to start it (`vibe queue start <id>...` through `dev-queue-review`).
After `queued <id>` this session stops. Tell the user that the babysit session (`dev-queue-review`) reports on the job.
Do not watch the job.
