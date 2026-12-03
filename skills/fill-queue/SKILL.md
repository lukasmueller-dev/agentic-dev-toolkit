---
name: fill-queue
description: "Fills the vibe queue with unattended work across the active repos: shows the queue, asks for big work, proposes the items of each extension route file and up to 3 other items (each grilled into a SPEC.md, a route's work order, or a feature when it spans several repos), sweeps roadmap items and handoff next actions, keeps only what can run without a human, ranks it, groups related light items into a lane (one branch, one PR), and after approval adds one headless agent job per item, ending in a draft PR. Use when the user says 'fill the queue', 'queue work', 'what can run unattended', 'plan the night', 'keep the agents busy', or has spare agent or GPU time."
disable-model-invocation: true
argument-hint: "[<repo>...]"
---

# Fill queue

Show the queue, sweep the active repos, gate and rank what can run
unattended, get approval, add the jobs. Runner and layout:
`docs/vibe-queue.md` in the toolkit.

## Hard boundaries — never do these

- **Never add a job without explicit approval of the list.**
- **Never change a repo yourself.** You write only job dirs, and in Phase 1 a branch's `SPEC.md` or a route's work order, its `HANDOFF.md` and a feature file; the jobs do the work.
- **Never write a `SPEC.md` or a route's work order without a grilling the user took part in.**
- **Never list an item that fails the gate.** Show it under "Rejected" with the reason.
- **Never queue an item whose branch is already queued or running.** The sweep marks it `QUEUED`. The jobs of one new lane share their new branch.
- **Never add an item to a lane branch that is queued or has an open PR.** A lane closes when its last item finishes.

## Phase 0 — Queue

Run `vibe queue status`. Show its header, and per repo the jobs that are
queued or running: id, context.

## Phase 1 — Big work

The user says skip → go to Phase 2.

1. Ask for the user's big work items: a feature, a migration, a GPU run, an open question.
2. Propose up to 3 items per route file first, one line each: `vibe ext lines routes` prints one route file per line.
   Its `## Propose` section names the sources and the line form; it may name `## open questions` of `sweep.sh` (Phase 2; run it now).
   A proposal needs a done-when a command checks (Phase 3 rule 1) and what `## Propose` asks; else it goes under "Rejected".
   Route file form and the files to skip: `../enqueue/SKILL.md`.
3. Propose up to 3 more from the repos' goals, roadmaps and gaps, one line each.
4. An item of a route file the user picks: read `../enqueue/SKILL.md` and do its Phases 3 to 6 with that route, once per item.
   It keeps its own approval gate and queues the job; steps 5 to 7 do not apply.
5. An item on 2 or more branches that merge together, most often in several repos, is a feature:
   do `references/feature.md` steps 1–3 for it instead of steps 6 and 7.
6. For each other item the user picks, run the `grilling` skill with the user until every
   section of `templates/SPEC.md` (toolkit) has an answer.
7. Outside the sandbox: `git -C <repo> worktree add -b <slug> <repo>/.claude/worktrees/<slug>`.
   Write `SPEC.md` from the template and `HANDOFF.md` from `templates/HANDOFF.md`;
   its next action is the first milestone with its done-when.
   Commit `docs(spec): <slug>`, push. The sweep then finds it as a handoff.

## Phase 2 — Sweep

Run `sweep.sh [<repo>...]` from this skill's directory. It reads the
arguments, else `~/.config/vibe/repos` (one repo per line, highest
rank first). With neither, ask for the repos and offer to write that file.
It fetches each repo and reads goal and roadmap from `origin`'s default branch.
If it prints `gh failed` or `fetch failed`, run it again outside the sandbox.

## Phase 3 — Gate

An item or handoff next action passes only when all are true:

1. Its done-when names a check a command can make: a test, a metric, a file.
2. It names no person, no physical hardware, no `Blocked` marker, no "with <name>".
3. It changes only its own repo.
4. It needs no login and no secret. A GPU run has a command or config that runs as written.
5. No open PR already carries it, unless it is that PR's handoff.
6. Its worktree is not `DIRTY` and not `QUEUED`.

## Phase 4 — Rank and plan

1. Order by the repo's rank, then by order in the repo: handoffs first, then roadmap items top to bottom.
2. Propose up to 3 new next steps from a repo's goal and roadmap gaps; mark them `new`. Each one must pass the gate.
3. Per job: branch slug (a handoff keeps its branch), model, kind, one-line done-when, timeout,
   and the context: what the work is about in plain words — the problem, the idea — at most 25 words, no detail.
   Kind `gpu`: the job prepares the code and queues the run; a follow-up job finishes after it.
4. Timeout: 2h. More only for a `SPEC.md` milestone, GPU prep, or work the user calls big.
5. Propose Opus only for a job that needs design judgment; say why.
6. A worktree with `SPEC.md`: one job. Its task is "the first open milestone of `SPEC.md`"; the runner
   queues the next milestone when one is done.
7. Lanes: group 2 or more related items into one lane — one branch, one PR, one review.
   Take the items of one tag (`[health]`) or one roadmap heading. Only kind `code` with a 2h timeout; no `SPEC.md`, no GPU.
   Give the lane a new branch slug, a one-line lane context (same rules as the context) and an item slug per item.
   The other items stay one job each.
8. Review: `code` (`/code-review` only) when the result is a number or a verdict (experiment, gate, sweep, eval)
   and no other code imports the job's code; else `full` (`/code-review` + `lean-review`).
   `-` (no review) only on the user's request. A lane takes one value for all its items.
9. Verify: `-`, unless the user asks for a check after the last review round:
   `app` (drives the app with the repo's `.claude/skills/verify-*` skill), `blast-radius`, or `app,blast-radius`.
   Never on a lane item or a report job: `vibe queue add` refuses it.

## Phase 5 — Approve

Show one table per repo, in rank order: `# · task · context · source · kind · timeout · model · branch · lane · feature · review · verify · done-when`.
The `lane` column holds the lane context, or `-` for a job alone; rows with the same value share one branch.
The `feature` column holds the feature whose file (`~/.local/state/vibe/features/*.md`) lists the row's repo and branch, or `-`.
The user moves an item in or out of a lane by changing that column.
Below it, fold "Rejected" (item → failed rule). **Stop and wait for
approval.** Apply every change the user asks for, then show the tables again.

## Phase 6 — Add

For each approved job, in rank order, write a fresh dir (`mktemp -d`):

- `job` — `repo=<absolute path>`, `branch=<slug>`, `model=<sonnet|opus>`, `context=<context>`, `timeout=<timeout>`; `effort=<level>` only when the user names one;
  `after=code` for review `code`, `after=` for `-`, nothing for `full`; `verify=<verify>` only when the row's verify is not `-`.
  A lane item adds `lane=<lane context>` and `item=<item slug>`; every item of the lane has the lane's `branch`.
- `prompt.md` — `references/job-prompt.md` with every `<…>` filled.
  The two template slots take `templates/job-pr.md` and `templates/job-report.md` from the toolkit, verbatim.
  For a lane item, `<context>` is the lane context and the task is that item only.

Then, outside the sandbox: `vibe queue add <dir>...` in rank order. A job the user wants
before the rest: `vibe queue add --now <dir>`.

## Done

Done when `vibe queue add` printed one `queued` line per approved job. Report
in 2 lines: jobs added, lanes and features among them, `vibe queue status`.
