# Handoff — agentic-dev-toolkit / env-faults

> The baton. Present tense only: where the work stands *now* and what the
> next session should do. Overwrite it each session — never append. History
> lives in git and rationale in commit bodies, not here. Before the task
> ends, promote anything durable (project status, repo instructions, commit
> body) and delete this file from the branch: a finished task hands
> nothing off, and merged, a leftover baton strays onto the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `env-faults`
- **Worktree:** /home/lukas-mueller/github/agentic-dev-toolkit/.claude/worktrees/env-faults
- **Last updated:** 2026-12-11 · turing

## State

Milestones 1 to 3 of `SPEC.md` are done. The breaker (`breaker` in `bin/vibe`) writes `paused` after 3 quick failures. `claude/vibe-preflight.sh` prints `warn` lines, and `env_check` writes them to `warn`. `vibe queue state` has `fault` and `warn`; `vibe queue wait` prints both. `docs/vibe-queue.md` holds the contract table ("Fault, limit and pause files").

## Next action

Do the end action of `SPEC.md`:

1. Move each decision of `SPEC.md` to `pr.md` in the job dir, under `<details>`.
2. Add one line to the Key decisions of `PROJECT_STATUS.md`: environment faults requeue the job and pause starts; pointer to the PR.
3. Promote the gotchas below that still hold to `CLAUDE.md`, or drop them.
4. `git rm SPEC.md HANDOFF.md` and commit.

## Blockers

None.

## Gotchas (unpromoted)

- The real token file `~/.config/vibe/claude-token` exists on the workstation (mode 600). Tests use a stub file under `$BATS_TEST_TMPDIR`, never the real one.
- A result event does not always start with `"type":"result"`: grep the key anywhere in the line, as `job_result` does.
- A stub `claude` must answer `auth status` before it writes `claude.log`; else line-count assertions break. `stub_preflight` (tests/helper.bash) stubs `df`.
- The runner checks on its first pass: a test that keeps a `fault` must make the stub test call fail (`fail_call`).
- A test that makes 3 jobs fail in under 5 min in a row pauses the queue: the breaker counts every quick `failed` end.
- shellcheck flags `$status` in a bats helper that sits after a `@test` (SC2030, SC2031): put helpers above the tests.
