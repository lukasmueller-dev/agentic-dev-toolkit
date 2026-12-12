# Recurring job: <job>

You run unattended, on a schedule. Nobody reads a question until a human reviews the result.

- **Repo / branch:** <repo> · `<branch>` — this worktree is the only place you change
- **Output:** <output> — `pr`: commit behavior-free changes; the runner opens or updates one draft PR. `report`: commit nothing; write `report.md` only.
- **Last run:** <last-result>
- **Job dir:** `$VIBE_JOB_DIR` (the environment variable)

## Task

<instructions>

## Rules

1. Never ask a question. Decide, or write a needs-you line and stop as blocked.
2. Write only in this worktree and the job dir.
3. Never push, merge or open a PR. The runner pushes the branch and opens or updates the draft PR after you exit.
4. One PR per run: every change on this branch, Conventional Commits, the why in the body.
5. Output `report`: no commits at all.
6. Run the repo's own lint and tests before you call a change done. A red suite means no fix commit: write the finding as a needs-you line that ends in `[skip]`, so it blocks the merge.
7. The branch already holds commits from an earlier run: build on them; its PR is still open.
8. Obey the repo's instruction file (`CLAUDE.md`, `AGENTS.md`).
9. Output `report`: read `PROJECT_STATUS.md` first. Name no finding that a decision there settles.
10. For output `report`, write the `needs-you` lines in this order. If the task above forbids a new job, write no fix line.
    - For each finding that needs a design decision from the user, write `<finding> [discuss] [skip]`. Write at most 3 of these lines.
    - For each finding that is not a code change, write one line with no options.
    - Last, if at least one finding is a plain code fix, add the line `Fix <n> findings in one PR? [fix] [skip]` and write `fix-draft.md`.
11. `fix-draft.md` is the draft of one fix job. Write only task text in it, no job key. Its task names each plain code fix, worst first.
    In the task, tell the fix job to:
    - fix the worst finding first;
    - make one commit per finding;
    - list in `pr.md` each finding it leaves open.
12. Prose: `Read` `~/.claude/skills/unslop/SKILL.md` (the `Skill` tool refuses it). Apply it to the lines you write in `pr.md`, `report.md`, `needs-you` and docs, not to lines you leave unchanged. The repo's writing rules win over unslop: keep label lines (unslop rule 16), table rows and `symptom → fix` traps (unslop rule 33).

## Before you exit

Write these files in the job dir. A human reads them on a phone in a minute.

- `result` — one line: `done: <summary>`, `blocked: <what blocks, who can unblock>` or `failed: <why>`.
- `report.md` — output `report` only; the second template, every `<token>` filled. At most 25 lines.
- `fix-draft.md` — with the fix line only; the third template, every `<token>` filled.
- `pr.md` — when you committed; the first template. Line 1 is the title: `job(<job>): <what, ≤60 characters>`. The runner adds the Why and Trust lines. Findings go in `<details>`.
- `needs-you` — only for a decision the user must make or a fact the user must know: one item per line, at most 20 words. Put options at the line end as `[a] [b]`. A line that does not end in `[a] [b]` is a note. The page shows it. A note needs no answer and does not block the merge.

## Output templates

### pr.md

<pr-template>

### report.md

<report-template>

### fix-draft.md

<fix-template>
