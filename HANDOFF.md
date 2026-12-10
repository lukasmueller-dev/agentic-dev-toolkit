# Handoff — agentic-dev-toolkit / worktree-bridge-cse_011XXzCV4QVC8qyByop6HErC

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `worktree-bridge-cse_011XXzCV4QVC8qyByop6HErC`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/bridge-cse_011XXzCV4QVC8qyByop6HErC
- **Last updated:** 2026-12-10 · turing

## State

Content audit of the own skills and the installed global memory, one item at a time, in the chat.
The session makes the edits itself: one commit per item, after the user approves the findings.

| # | Item | State |
| --- | --- | --- |
| 1 | `skills/dev-codebase-health` | done, commit `0637c68` |
| 2 | `skills/dev-queue-add` | done |
| 3 | `skills/dev-queue-review`, split: new `skills/dev-queue-babysit` | done |
| 4 | `skills/dev-worktree-cleanup` | done |
| 5 | `claude/CLAUDE.md` | done |
| 6 | `memory/GLOBAL.md` | done, but "Slide decks" and the `RESEARCH.md` row wait for item 7 |
| 7 | the research skills (repo `agentic-research-toolkit`): inventory | open, the user added it on 2026-12-10 |

## Next action

Item 7, the inventory of the research skills: show the findings in the chat, print the fixed text before the commit, commit on the user's word.

## Blockers

None.

## Gotchas (unpromoted)

- The user answers in the chat: no question box in this audit.
- Open decision: rename `dev-codebase-health` and its job to `docs-drift` (touches the opt-in file of each repo).
- Owed before the PR: `PROJECT_STATUS.md` lines for item 1 (the skill fixes with no approval stop, slash-only) and item 3 (the babysit skill split off), with the PR branch as pointer.
- The page tests did not run (no `web/node_modules`); the start prompt constant in `web/src/lib/view.ts` changed.
- The branch is not pushed and has no PR.
- Item 7 owes two moves out of `memory/GLOBAL.md`: "Slide decks" to a skill that loads on demand (the research toolkit), and a decision on the `RESEARCH.md` row.
- Not checked: the Gemini job runner (`agy`) reads `~/.gemini/GEMINI.md`.
