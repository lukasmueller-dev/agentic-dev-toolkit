---
name: dev-queue-add
description: "Adds the work this session just settled to the vibe queue as headless jobs that each end in a draft PR; the user's approval of the draft starts them or holds them. Use when the user says 'queue this', 'put this on the queue', 'let an agent do this', 'stage this', or a discussion has scoped work that an unattended agent should do instead of this session. A big item becomes a SPEC.md on its own branch."
disable-model-invocation: true
argument-hint: "[<task name>]"
---

# Queue add

Add the work the conversation settled to the queue. The user's approval of the draft adds the jobs: started, or held (Phase 5).
Runner and layout: `docs/vibe-queue.md` in the toolkit.

## Hard boundaries — never do these

- **Never add a job without explicit approval of its full draft** (Phase 5).
- **Never create, write or push anything before that approval.**
- **Never start a job on a hold approval.**
- **Never add an item that fails the gate** (Phase 3). Show the failed rule and stop.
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

One job per item, each on its own branch. Per item:

- **Small:** one done-when. Route: prompt only.
- **Big:** several milestones. Route: `SPEC.md`.

An item that needs the result of another gets `wait=` (Phase 7).
Propose the route in the draft. The user may change it.

## Phase 3 — Gate

Run `vibe queue state`. An item passes only when all are true:

1. Its done-when names a check a command can make: a test, a metric, a file.
2. It needs no person and no physical hardware.
3. It changes only its own repo.
4. It needs no login and no secret.
5. No open PR does this work already. Exception: the job continues the branch of that PR.
6. Its branch has no job that is `staged`, `queued` or `running`. A worktree of that branch has no uncommitted change.

## Phase 4 — Draft

Per job:

- Task, verbatim for the job. Context: the problem and the idea, at most 25 words, no detail.
- Done-when: a check a command can make.
- Check: the done-when as one shell line that exits 0 when it holds. The runner runs it unsandboxed, after the agent and after the last review round.
- Branch slug and model. `effort=` only when the user names one.
  - Model: pick it yourself. `opus` for design judgment or a large cut; else `sonnet`.
- Steps: the queue's default. Another list only on the user's request:
  `code`, `unslop`, then the check steps `blast-radius` and `app`; `-` for no step. What each step does: the `Steps` rule in `docs/vibe-queue.md`.
- Small: add the harvest (decisions, rejected options, files, first step) to the task.
- Big: the full `SPEC.md` from `templates/SPEC.md` (toolkit). Take each section from the conversation.
  Run the `grilling` skill on the sections it left open, and on those only. The gate applies to each milestone.
  One job; its task is "the first open milestone of `SPEC.md`". The runner queues the next milestone when one is done.

## Phase 5 — Approve

Show the draft as one piece: the route, then 5 lines per job, no table:

1. The task.
2. The done-when.
3. The check command. The runner runs it unsandboxed.
4. The branch and its `wait=`.
5. Only the non-defaults: `opus`, an own step list, `merge=manual`.

Add the whole `SPEC.md` for a big item.
**Stop and wait for explicit approval.** Two answers are approval: **start** adds the jobs and starts them; **hold** adds them held.
The user starts a held job later through `dev-queue-review`.

- The agent has a tool for a multiple-choice question: ask one, with the options "Approve (start)", then "Approve, hold".
  Keep both labels exact and mark neither "(Recommended)". Only a chosen option is approval.
  Any other result is not: free text (even "approve"), an empty answer, a cancel, an error.
- No such tool: end the draft with: "approve" starts it, "approve, hold" holds it.
  Only the exact reply "approve" or "approve, hold" is approval.
  Any other reply is not: "yes", "ok", "go", "approve, but use opus".
- No approval: add nothing. Apply each change the user asks for, show the draft again, ask again.

## Phase 6 — Prepare (big only)

Outside the sandbox: `git -C <repo> worktree add -b <slug> <repo>/.claude/worktrees/<slug>`.
Write `SPEC.md` from the template and `HANDOFF.md` from `templates/HANDOFF.md` (toolkit);
its next action is the first milestone with its done-when. Commit `docs(spec): <slug>`, push.

## Phase 7 — Add

Per approved job, in the order of the draft, write a fresh dir (`mktemp -d`):

- `job`: `repo=<absolute path>`, `branch=<slug>`, `model=<model>`, `context=<context>`, `check=<check>`.
  Only when the draft has it: `effort=<level>`, `after=<steps>` (`after=` for `-`), `merge=manual` (the runner then never merges the PR).
- `prompt.md`: `references/job-prompt.md` with 7 slots filled, each in every place:
  `<task title>`, `<task, verbatim from its source>`, `<context>`, `<done-when>`, `<repo>`, `<branch>`,
  and `<the pr template, verbatim>` (`templates/job-pr.md` from the toolkit).
  Leave every other `<…>`: the job fills those.

Then, outside the sandbox:

- start: `vibe queue stage --start <dir>...`. It prints `queued <id>`.
- hold: `vibe queue stage <dir>...`. It prints `staged <id>`.

A job that waits for another: add the first; then put `wait=<id>` from the printed line in the `job` of the second, and add it.

## Done

Done when `vibe queue stage` printed one `queued` or `staged` line per job. Report in 2 lines:
the job ids and the route; for a held job, that `dev-queue-review` starts it (`vibe queue start <id>...`).
Then this session stops. Tell the user that the babysit session (`dev-queue-babysit`) reports on the job.
Do not watch the job.
