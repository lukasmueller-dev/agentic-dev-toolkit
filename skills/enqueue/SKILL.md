---
name: enqueue
description: "Puts the one item just discussed in this session on the vibe queue as a single headless job that ends in a draft PR. Use when the user says 'enqueue this', 'queue this', 'put this on the queue', 'let the queue run this', or a discussion has scoped one feature or task that an unattended agent should do instead of this session. A small item becomes a job prompt; a big item (several milestones, a GPU run) becomes a SPEC.md on its own branch; work on several branches that merge together becomes a feature, one job per member; an item that fits a route file of a vibe extension takes that route. Adds one item; never sweeps the repos."
disable-model-invocation: true
argument-hint: "[<task name>]"
---

# Enqueue

Queue the one item the conversation just settled. `/fill-queue` is the batch
version; this is the single-item version. Runner and layout:
`docs/vibe-queue.md` in the toolkit. Gate, job dir and prompt template:
`skills/fill-queue/SKILL.md` — this skill points there and copies nothing.

## Hard boundaries — never do these

- **Never add a job without explicit approval of the full draft.**
- **Never create, write or push anything before that approval.**
- **Never queue more than one item**: one job, or one job per member of one feature. Never sweep or rank other items.
- **Never write a `SPEC.md` or a route's work order for a section the user did not settle** — grill the gap first.
- **Never queue an item that fails the gate** (`fill-queue` Phase 3). Show the failed rule and stop.
- **Never queue a branch that is already queued or running** (`vibe queue status`).
- **Never change the repo yourself** on the small route.

## Phase 1 — Harvest

The raw material is the discussion. Collect the goal, the decisions and the
rejected options with the reason, the files that matter, the constraints and
the first step. If the discussion settled no item, say so and stop.

- Repo: the main checkout of the current repo, as an absolute path. In a worktree, use the parent of `git rev-parse --git-common-dir`.
- Source: `PROJECT_ROADMAP.md:<line>` when the item is on the roadmap; else `new`.
- Task name: `$ARGUMENTS`, else a short slug. It becomes the branch.

## Phase 2 — Route

- **Small:** one done-when. Route: prompt only.
- **Big:** several milestones, or a GPU run. Route: `SPEC.md`.
- **Feature:** 2 or more branches that merge together, most often in several repos. Route: `skills/fill-queue/references/feature.md`.
- **Route file:** `vibe ext lines routes` prints one route file per line. Read each. An item that fits its first paragraph takes that route.
  Two route files fit: show both and ask the user.
  A route file that fits wins over Small and Big.

Propose the route in the draft. The user may change it.

## Route files

An extension adds a route with a `routes <file>` describe line (`docs/vibe-extensions.md` in the toolkit).
The file is markdown. Its links resolve from its own directory.
Skip a line that is no absolute path, no readable file, or lacks `## Draft`, `## Approve` or `## Add`; tell the user which and why.

| Part | Holds | Phase |
| ---- | ----- | ----- |
| `# <route>` | line 1: the route name | 2 |
| the first paragraph | when an item takes the route | 2 |
| `## Draft` | required: the fields of the draft, more gate rules, the sections to grill | 3 |
| `## Approve` | required: what the draft shows | 4 |
| `## Stage` | the worktree, files and commit before the add; no section: no stage | 5 |
| `## Add` | required: the job keys and files of the job dir | 6 |
| `## Propose` | how `/fill-queue` Phase 1 proposes items of the route; no section: none | `fill-queue` 1 |

## Phase 3 — Draft

Check `vibe queue status` and the gate. Then fill the draft:

- Task, verbatim for the job. Context: the problem and the idea, ≤25 words.
- Done-when: a check a command can make. Kind: `code` or `gpu`.
- Branch slug, model, timeout. Defaults and the Opus rule: `fill-queue` Phase 4. `effort=` only when the user names one.
- Review: `full`, `code` or `-`. The rule: `fill-queue` Phase 4 step 8.
- Verify: `-`, unless the user asks for it. Values and limits: `fill-queue` Phase 4 step 9.
- Small: add the harvest (decisions, rejected options, files, first step) to the Task section of the prompt.
- Big: the full `SPEC.md` from `templates/SPEC.md`. Take each section from the conversation. Run the `grilling` skill on the sections it left open, and on those only. The gate applies to each milestone.
- Feature: the feature file and each member's `SPEC.md`, per the reference's step 1; grill only the open sections.
- Route file: do its `## Draft` section; grill only the open sections.

## Phase 4 — Approve

Show the draft as one piece: route, job line, and for a big item the whole
`SPEC.md`; for a feature the feature file and each member's `SPEC.md`; for a route file what its `## Approve` names. **Stop and wait for explicit approval.** Apply each change the user
asks for, then show the draft again.

## Phase 5 — Stage (big, feature and route file)

Big: do `fill-queue` Phase 1 step 7: worktree and branch, `SPEC.md`, `HANDOFF.md`
(next action: the first milestone with its done-when), commit
`docs(spec): <slug>`, push. Feature: the reference's steps 2 and 3. Route file: its `## Stage` section.

## Phase 6 — Add

Write one job dir (`mktemp -d`) as `fill-queue` Phase 6 describes: `job` and
`prompt.md` from `skills/fill-queue/references/job-prompt.md`, every `<…>`
filled; `after=` and `verify=` as `fill-queue` Phase 6 says for the draft's review and verify.
Route file: add what its `## Add` section names. A feature: one job dir per member with a `SPEC.md`. Then, outside the
sandbox: `vibe queue add <dir>...`. Add `--now` only when the user asked for it.

## Done

Done when `vibe queue add` printed one `queued` line per job. Report in 2 lines:
the job ids and route, `vibe queue status`.
