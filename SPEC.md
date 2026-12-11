# Spec — agentic-dev-toolkit / env-faults

> The work order for one big work item, written in a grilling session before
> the work starts. It holds what and why; `HANDOFF.md` holds where the work
> stands. Change it only when the plan changes. Its last milestone is its end
> action, so it never reaches the default branch.

- **Repo:** agentic-dev-toolkit
- **Branch:** `env-faults`
- **Written:** 2026-12-11

## Goal

An environment fault (expired login, API outage, changed CLI flag, broken sandbox, `gh` auth, full disk) pauses the queue and requeues the job: no job fails or loses a round to it, and the user gets one push.

## Non-goals

- The research loop: job `env-faults` in agentic-research-toolkit, after this one.
- Faults of research runs: cluster SSH, rented machine balance, wandb.
- A Gemini `vibe-fault.sh`: the generic breaker covers Gemini.
- A check that a job's Bash sees the token: it needs the real token; a session checks after the merge.

## Decisions

- Token: `~/.config/vibe/claude-token` (mode 600, token only, from `claude setup-token`); `claude/vibe-job.sh`, `vibe-review.sh`, `vibe-verify.sh` export it as `CLAUDE_CODE_OAUTH_TOKEN` when the file exists. One change covers queue jobs, recurring jobs and research agents. Rejected: `EnvironmentFile=` in 3 units of 2 repos.
- Remote Control servers and interactive sessions keep the claude.ai login: the token has scope `user:inference` only.
- A job's Bash may see the token variable: accepted, a job can read `~/.claude/.credentials.json` today. Rejected: `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`, it forces permission mode `default` and breaks `--permission-mode auto`.
- Read-deny on the token file in `claude/settings.json` (permissions and sandbox) and `claude/vibe-job-settings.json`; the adapters read it outside the sandbox.
- Classifier per agent: `claude/vibe-fault.sh LOG` prints `fault <text>`, `limit <epoch>` or nothing. `limit_reset` moves into it. The research loop calls it too.
- Patterns: auth failure, unknown CLI option, sandbox unavailable → `fault`; API 5xx or 529 left after Claude's own retries → `limit` now + 15 min; usage limit → `limit` at `resetsAt`.
- Contract: `limit` (epoch) and `fault` (one line) in the queue root. Both toolkits write them; no runner starts an agent call while one is active; only the vibe runner clears `fault`. Documented in `docs/vibe-queue.md`.
- On a fault: requeue as for a usage limit (worktree and session kept), write `fault`, start no job; running jobs go on.
- A review or verify round with a fault runs again whole: least code, the cost is one reviewer pass.
- Preflight before a start, at most every 5 min: Claude auth (no token file: `loggedIn` and `loginExpiresAt` in the future, from `claude auth status` with the token variable unset; token file: not empty), `gh auth status`, ≥ 10 GB free in `$HOME`.
- While `fault` is active, every 5 min: the preflight plus one test call through `claude/vibe-job.sh` (`haiku`, a temp dir, max 2 turns, prompt "Run the Bash command `true`, then reply ok"); all pass → delete `fault`. The checks alone miss a bad token, a revoked login and a changed CLI flag.
- Generic breaker: 3 jobs in a row end `failed`, each in under 5 min → write `paused` with the last note; only `vibe queue resume` clears it. The research loop ignores `paused`.
- Warnings: 3 days before `loginExpiresAt` (Remote Control needs the login); 30 days before the token file's mtime + 365 days (the CLI shows no token date).
- News: `vibe queue state` fields `fault` and `warn` (schema); `vibe queue wait` lines `fault <text>` and `warn <text>`; `dev-queue-babysit` sends a phone push for a fault and a report line for a warn.

## Milestones

- [x] Token and classifier: the three adapters export the token file, the read-deny rules, `claude/vibe-fault.sh` with the five patterns, `bin/vibe` reads the usage limit through it — done when bats tests pass for the token with and without the file (stub `claude`), one log fixture per pattern plus a clean log, and the existing usage-limit tests.
- [x] Runner: fault requeue, the `fault` file, no start while active, review and verify rounds again, preflight, test call and clear — done when bats tests with stub `claude`, `gh` and `df` show: an auth-fault job is `queued` with worktree and session kept; a faulted review round runs again; no job starts while `fault` exists; a failed check blocks a start; all checks pass → `fault` is gone.
- [ ] Breaker, warnings, news: `paused` after 3 quick failures, `warn` and `fault` in `vibe queue state` and `vibe queue wait`, the babysit rule, the contract in `docs/vibe-queue.md` — done when bats tests cover the breaker, both state fields against `docs/queue-state.schema.json` and both `wait` lines, and `./bin/skill-lint --strict skills` passes.
- [ ] End action — done when `SPEC.md` and `HANDOFF.md` are gone from the branch.

## End action

`delete`: the contract is in `docs/vibe-queue.md` after milestone 3; each decision moves to the PR body.
