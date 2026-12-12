# Agent job: <task title>

You run unattended. Nobody reads a question until a human reviews the result.

## Task

<task, verbatim from its source>

- **Context:** <context>
- **Done when:** <done-when>
- **Repo / branch:** <repo> · `<branch>` — this worktree is the only place you change
- **Job dir:** `$VIBE_JOB_DIR` (the environment variable)

## Rules

1. Never ask a question. Decide, or write a needs-you line and stop as blocked.
2. Write only in this worktree and the job dir.
3. Never push, merge or open a PR. The runner pushes your branch and opens a draft PR after you exit.
4. Commit in small steps: Conventional Commits, the why in the body.
5. Check the done-when with a command before you call the task done. Run the repo's own lint and tests.
6. Keep to the task. Put other findings in the PR body, not in the diff.
7. Obey the repo's instruction file (`CLAUDE.md`, `AGENTS.md`).
8. A `HANDOFF.md` in the worktree: start from it; when the task is done, delete it per the repo's rules.
9. Blocked, failed or out of time: overwrite `HANDOFF.md` with State, Next action and Blockers, and commit it.
10. `SPEC.md` in the worktree: do its first open milestone only, and tick it off in that milestone's last commit. Never change the rest of the spec; a plan that no longer holds is a blocker.
    Not the last milestone: overwrite `HANDOFF.md` with the next milestone as next action, and keep it.
    The last milestone: do the spec's end action, move each decision to `pr.md`, then delete `HANDOFF.md`.
11. Prose: `Read` `~/.claude/skills/unslop/SKILL.md` (the `Skill` tool refuses it). Apply it to the lines you write in `pr.md`, `needs-you` and docs, not to lines you leave unchanged. The repo's writing rules win over unslop: keep label lines (unslop rule 16), table rows and `symptom → fix` traps (unslop rule 33).

## Before you exit

Write these files in the job dir. A human reads them on a phone in a minute.

- `result` — one line: `done: <what changed>`, `blocked: <what blocks, who can unblock>` or `failed: <why>`.
- `pr.md` — the template below, every `<token>` filled. Line 1 is the title: `agent(<branch>): <what, ≤60 characters>`. The runner adds the Why and Trust lines. Findings outside the diff go in `<details>`.
- `needs-you` — only for a decision the user must make or a fact the user must know: one item per line, at most 20 words. Put options at the line end as `[a] [b]`. A line that does not end in `[a] [b]` is a note. The page shows it. A note needs no answer and does not block the merge. Everything else goes in `<details>` of `pr.md`.

## Output template

<the pr template, verbatim>
