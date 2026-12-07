---
name: queue-stage
description: "Stages the work this session just settled on the vibe queue as headless jobs that each end in a draft PR: one item, a lane (2 or more items on one branch, one PR) or a feature (branches that merge together, most often in several repos). The human starts the staged jobs. Use when the user says 'stage this', 'queue this', 'put this on the queue', 'let an agent do this', or a discussion has scoped work that an unattended agent should do instead of this session. A big item becomes a SPEC.md on its own branch; an item that fits a route file of a vibe extension takes that route."
disable-model-invocation: true
argument-hint: "[<task name>]"
---

# Queue stage

Stage the work the conversation settled. The human starts it: the Start
button of the queue page, or the `queue-review` skill. Runner and layout:
`docs/vibe-queue.md` in the toolkit.

## Hard boundaries — never do these

- **Never stage a job without explicit approval of the full draft.**
- **Never create, write or push anything before that approval.**
- **Never start a job unless the human said to start it.** Only then use `--start`.
- **Never stage an item that fails the gate** (Phase 3). Show the failed rule and stop.
- **Never stage on a branch that has a job staged, queued, running or `gpu`** in `vibe queue state`. The items of one new lane share their new branch.
- **Never write a `SPEC.md` or a route's work order for a section the user did not settle.** Grill the gap first.
- **Never change the repo yourself** on the small and lane routes.
- **Never write in the queue directory.** Only `vibe` commands change the queue.

## Phase 1 — Harvest

The raw material is the discussion. Collect the goal, the decisions and the
rejected options with the reason, the files that matter, the constraints and
the first step. If the discussion settled no item, say so and stop.

- Repo: the main checkout, as an absolute path. In a worktree, use the parent of `git rev-parse --git-common-dir`.
- Source: `PROJECT_ROADMAP.md:<line>` when the item is on the roadmap; else `new`.
- Task name: `$ARGUMENTS`, else a short slug. It becomes the branch.

## Phase 2 — Route

- **Small:** one done-when. Route: prompt only.
- **Lane:** 2 or more small items of one repo that one review can cover. One branch, one PR. Only kind `code`, no `SPEC.md`.
- **Big:** several milestones, or a GPU run. Route: `SPEC.md`.
- **Feature:** 2 or more branches that merge together, most often in several repos. Route: `references/feature.md`.
- **Route file:** `vibe ext lines routes` prints one route file per line. Read each. An item that fits its first paragraph takes that route.
  Two route files fit: show both and ask the user. A route file that fits wins over Small and Big.

Propose the route in the draft. The user may change it.

## Route files

An extension adds a route with a `routes <file>` describe line (`docs/vibe-extensions.md` in the toolkit).
The file is markdown. Its links resolve from its own directory.
Skip a line that is no absolute path, no readable file, or lacks `## Draft`, `## Approve` or `## Add`; tell the user which and why.

| Part | Holds | Phase |
| ---- | ----- | ----- |
| `# <route>` | line 1: the route name | 2 |
| the first paragraph | when an item takes the route | 2 |
| `## Draft` | required: the fields of the draft, more gate rules, the sections to grill | 4 |
| `## Approve` | required: what the draft shows | 5 |
| `## Stage` | the worktree, files and commit before the stage; no section: nothing | 6 |
| `## Add` | required: the job keys and files of the job dir | 7 |

## Phase 3 — Gate

Run `vibe queue state`. An item passes only when all are true:

1. Its done-when names a check a command can make: a test, a metric, a file.
2. It names no person, no physical hardware, no `Blocked` marker, no "with <name>".
3. It changes only its own repo. A feature member changes only its member's repo.
4. It needs no login and no secret. A GPU run has a command or config that runs as written.
5. No open PR already carries it, unless it is that PR's handoff.
6. Its worktree has no uncommitted change, and no job on its branch is `staged`, `queued`, `running` or `gpu` in `vibe queue state`.

## Phase 4 — Draft

Per job:

- Task, verbatim for the job. Context: the problem and the idea, at most 25 words, no detail.
- Done-when: a check a command can make. Kind: `code` or `gpu`; a `gpu` job prepares the code and queues the run.
- Branch slug, model, timeout, review, verify. `effort=` only when the user names one.
  - Model: `sonnet`. Propose `opus` only for a job that needs design judgment; say why.
  - Timeout: 2h. More only for a `SPEC.md` milestone, GPU prep, or work the user calls big.
  - Review: `code` (only `/code-review`) when the result is a number or a verdict and no other code imports the job's code; else `full` (the default steps). `-` (no review) only on the user's request.
  - Verify: `-`, unless the user asks for a check after the last review round: `app` (the repo's `.claude/skills/verify-*` skill drives the app), `blast-radius`, or `app,blast-radius`. Never on a lane item.
- Small: add the harvest (decisions, rejected options, files, first step) to the task.
- Lane: one lane context (same rules as the context), one new branch slug, one item slug per item. All items take the lane's review.
- Big: the full `SPEC.md` from `templates/SPEC.md` (toolkit). Take each section from the conversation.
  Run the `grilling` skill on the sections it left open, and on those only. The gate applies to each milestone.
  One job; its task is "the first open milestone of `SPEC.md`". The runner queues the next milestone when one is done.
- Feature: `references/feature.md` step 1.
- Route file: its `## Draft` section; grill only the open sections.

## Phase 5 — Approve

Show the draft as one piece: the route, and one row per job:
`# · task · context · kind · timeout · model · branch · lane · review · verify · done-when`.
Rows with the same lane share one branch. Add the whole `SPEC.md` for a big item, the feature file and
each member's `SPEC.md` for a feature, and what `## Approve` names for a route file.
**Stop and wait for explicit approval.** Apply each change the user asks for, then show the draft again.

## Phase 6 — Prepare (big, feature, route file)

- Big: outside the sandbox, `git -C <repo> worktree add -b <slug> <repo>/.claude/worktrees/<slug>`.
  Write `SPEC.md` from the template and `HANDOFF.md` from `templates/HANDOFF.md` (toolkit);
  its next action is the first milestone with its done-when. Commit `docs(spec): <slug>`, push.
- Feature: `references/feature.md` steps 2 and 3.
- Route file: its `## Stage` section.

## Phase 7 — Stage

Per approved job, in the order of the draft, write a fresh dir (`mktemp -d`):

- `job`: `repo=<absolute path>`, `branch=<slug>`, `model=<model>`, `context=<context>`, `timeout=<timeout>`;
  `effort=<level>` only when the user named one; `after=code` for review `code`, `after=` for `-`, nothing for `full`;
  `verify=<verify>` only when the verify is not `-`. A lane item adds `lane=<lane context>` and `item=<item slug>`.
- `prompt.md`: `references/job-prompt.md` with every `<…>` filled.
  The two template slots take `templates/job-pr.md` and `templates/job-report.md` from the toolkit, verbatim.
  For a lane item, `<context>` is the lane context and the task is that item only.
- Route file: add what its `## Add` section names.

Then, outside the sandbox: `vibe queue stage <dir>...`. The human said to start: `vibe queue stage --start <dir>...`.

## Done

Done when `vibe queue stage` printed one `staged` (or `queued`) line per job. Report in 2 lines:
the job ids and the route; how the human starts them (the Start button, or `vibe queue start <id>...` through `queue-review`).
