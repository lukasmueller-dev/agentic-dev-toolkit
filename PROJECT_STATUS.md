# Project Status — agentic-dev-toolkit

> Long-lived, one per repo. The durable *current* picture of the project:
> what it is for, how it is built, what was decided, what is open. A
> snapshot, not a log — git history is the log, so finished work is removed
> rather than archived here.

_Last updated: 2026-12-08 · gemini-job-runner_

## Goal

Personal tooling for agentic development on one always-on workstation, driven
from the Claude app: one repo, installed by symlink, holding the skills,
hooks, templates and agent config every other repo's work runs on.

## Architecture

See `README.md` for the component map and `CLAUDE.md` for the layout
contract and the installer's auto-discovery rules.

## Key decisions

- 2026-12-09: **the queue is the only backlog**: no repo keeps a roadmap; the
  roadmap skill, template and file are gone. PR for `recurring-cuts`.
- 2026-12-09: **no human CLI**: the user never runs `vibe` by hand; `start`, `sync`,
  `status` and `--help` are gone. The server makes the worktrees; Settings shows the toolkit state.
  Decisions: PR for `drop-human-cli`.
- 2026-12-08: **`dev-codebase-health` checks docs drift only**: dedup, complexity
  and structure go to `thermo-nuclear-code-quality-review`. Comparison: PR for
  `lean-codebase-health`.
- 2026-12-08: **research jobs and academic-writing skills live only in
  `agentic-research-toolkit`**: a repo opts into a job with a copy of its job file;
  the plugin install loses the skills. Decisions: PR for `research-jobs-out`.
- 2026-12-08: **a Gemini job runner, `gemini/vibe-job.sh`**: headless `agy`
  under its own sandbox, same call as the Claude runner; a queue job cannot
  commit there yet. Fence: the script header; traps: `gemini/README.md`; decisions: PR #233.
- 2026-12-07: **`vibe` is an engine with two clients**: agent sessions through
  6 skills and the UI. A session stages a job; the human starts it.
  `vibe queue state` prints one JSON document (`docs/queue-state.schema.json`);
  `after=` is the ordered step list. Decisions: PR for `engine-two-clients`.
- 2026-11-20: **research and `vibe ws` run as a `vibe` extension**: the
  extension lives in the private `agentic-research-toolkit` repo since
  2026-12-02; the queue names no research term. Contract:
  `docs/vibe-extensions.md`; decisions: PR for `extension-seam`, PR for `research-move-out`.
- 2026-11-19: **agent tools come as Claude Code plugins from the baseline**:
  RunPod and Vast.ai pinned upstream, W&B MCP from `claude/marketplace/`; keys in
  `~/.config/vibe/secrets.env` (+ `secrets/<repo>.env`); `ask` guard on GPU CLIs.
  Recipe: `docs/claude-plugins.md`; decisions: PR #220.
- 2026-11-17: **a research is a coordinator job and parallel workers**: only the
  coordinator writes `RESEARCH.md`; it starts up to `workers=` workers, one run
  each on turing, RunPod, vast or slurm. `usd=` and `deadline=` gate a start and
  never cut a run. A route of `/dev-queue-stage`, no new skill. Contract: the research
  repo; decisions: PR for `research-run`.
- 2026-11-18: **the queue page is a monitor with one-click decisions**: a
  centered top bar with five tabs, plain labels (`docs/vibe-queue.md` § Page
  words), a job panel open from 1200 px; specs, tasks and roadmap work stay in a
  session. Still the bash render of `vibe queue page`. Decisions: PR for `queue-page-v2`.
- 2026-11-19: **a research card reads one state line**: state first, box end last;
  progress from an optional `PROGRESS {…}` log line; spend counts the coordinator
  chain. Contract: the research repo; decisions: PR for `research-card-status`.
- 2026-11-15: **outside research tools run through `vibe ws`**: one folder per
  tool under `workspaces/`, each in a container; a service stays up with a link,
  a `kind=run` tool is a queue job (`tool=`) with stop, steer and a checked
  result. Contract: the research repo's `docs/workspaces.md`; decisions: PR for `ws-surface`.
- 2026-11-14: **the report is stdout only**: `vibe queue report` writes no file
  and has no `--week`; the page's Jobs tab shows the held jobs and the triage
  lines. Design: PR body.
- 2026-11-07: **no repo hook runs with your credentials**: every unsandboxed
  git call on an agent-written tree goes through `agent_git`/`agent_push`
  (`core.hooksPath=/dev/null`). Details: `docs/vibe-queue.md`; calls: PR body.
- 2026-11-02: **features across repos**: a job stays in one repo; a feature
  file links member branches in several repos into one row, one review
  decision and one merge batch after the human test. Design: PR body.
- 2026-10-29: **review before the PR**: a `done` job with commits gets up to 2
  fresh read-only review rounds (`<id>-review<n>`); the job's own session
  fixes or rejects; the last round opens the PR with `R<n>` lines. A timeout
  and a usage-limit retry resume the saved session. Design: PR body.
- 2026-10-28: **triage before dispatch**: at 01:00 `vibe job triage` merges
  the base into conflicted `agent` PRs (no agent) and writes red CI and new
  review comments as triage lines; then `vibe job due`. 2026-11-06: your
  `/fix` there starts one fix job and one summary comment; another login stays
  a triage line. 2026-11-17: hourly on `vibe-triage.timer`; it also archives
  ended jobs whose PR is merged or closed. Design: PR body.
- 2026-10-29: **the queue has a read-only phone page**: the runner writes
  `web/index.html` each pass, `tailscale serve` delivers it. 2026-11-04: its
  buttons post to the write endpoint `bin/vibe-web` (`/queue/api`, your
  `web_login` only; one route, one fixed argv). Design: PR body.
- 2026-10-28: **the queue runs only on the server**: a client's `role` is
  `client <host>`; `vibe queue status|state|report` run there
  over ssh, every other `queue`/`job` command stops. Design: PR body.
- 2026-10-28: **vibe queue replaces the shifts**: one always-on queue
  (`vibe-queue.service`), 4 slots, no day/night window (2026-10-29);
  `dev-queue-review` runs any time; a fresh report per review, no report timers. Design: PR body.
- 2026-10-27: **recurring jobs**: a job is a catalogue prompt plus a schedule;
  `vibe job due` (01:00 timer) adds due jobs to the vibe queue, one PR per
  run on `jobs/<job>`. 2026-12-09: minimal: no skip, stop, cap or merge of a
  repo file over the catalogue (`jobs/`); `last-run` is the queue time.
  Output contract for every job: `memory/GLOBAL.md`, `templates/job-*.md`.
  Design: PRs #99 and the `feat/recurring-jobs` PR.
- 2026-10-26: **unattended jobs**: headless Sonnet jobs under a fail-closed
  sandbox; the runner, not the agent, pushes and opens draft PRs. Design: PR body.
- 2026-10-25: **vibe returns, small**: `start`, `sync`, `status --<agent>` (removed 2026-12-09);
  work moves between machines through git, so the usage-audit line "no
  machine-to-machine git travel" no longer holds. Servers run only where
  `~/.config/vibe/role` says `server`. PR for `feat/vibe-sync`.
- 2026-10-24: **Research kit v1** — 10 decision cards, no run scripts; Go2
  path deferred to NCBF's hardware stage. Design in PR #82; NCBF facts and Go2
  estimates in PR #87.
- 2026-10-24: **vibe cut.** Sessions run as Claude Code Remote Control
  servers, one per repo, worktree mode, under a systemd user unit; the
  toolkit is skills, hooks, templates and memory only. Pre-cut state: tag
  `pre-vibe-cut`. Rationale in the PR for `cut-vibe`. See
  `docs/remote-sessions.md`.
- 2026-10-24: A global `WorktreeCreate` hook is ruled out: it replaces worktree
  creation for every subagent in every repo. PR for `cut-vibe`.
- 2026-10-24: **Usage-audit cut.** One workstation, no machine-to-machine git
  travel; cut `vibe loop/rc/park/sync`, `status --json`, `loop-brief`,
  `babysit-pr`, `weekly-report`, `repo-scaffold`, `team-up`, all subagents,
  ntfy/session-end/skill-lint-on-edit hooks. Pre-cut state: tag
  `pre-audit-2026-10-24`. Rationale in the PR for `toolkit-audit`.
- 2026-10-24: **Research audit.** Unused in practice: `research-lib.sh`
  (repo-kind, exec-context detection) and roadmap Track C cut. PR for
  `harness-agent-features`.
- 2026-10-24: A research skill whose writes stay in the target repo is
  model-invocable. See the research repo's `docs/research-skills.md` §1.
- 2026-10-24: `HANDOFF.md` and `PROJECT_STATUS.md` are
  the core: they carry context session to session.
- 2026-10-24: `sota-digest` runs weekly (Sunday) as a recurring vibe job that
  commits the digest to a draft PR, and on demand. See `docs/sota-watch.md`.
- 2026-10-06: Vendored skills may bundle on-demand scripts, never auto-run
  ones; each add/update gets a security review first. See
  `docs/vendoring-external-skills.md`.
- 2026-10-02: External skills are vendored by copy, pinned by SHA, verified
  offline by tree hash. See `docs/vendoring-external-skills.md`.
- 2026-07-26: `research-*` work ships as skills, not agents. See the research
  repo's `docs/research-skills.md`.
- 2026-07-26: `install.sh` prunes orphaned symlinks (resolve into this checkout
  *and* to nothing). PR for `prune-orphan-symlinks`.
- 2026-07-26: Second install path `.claude-plugin/`, a pure addition. See
  `docs/plugin.md`.
- 2026-07-26: MCP servers are never installed; `~/.claude.json` is untouched.
  See `CLAUDE.md`.
- 2026-07-21: Global memory is one portable file, `memory/GLOBAL.md`, reached
  from `claude/CLAUDE.md` by an `@` import. See `memory/README.md`.

## Open questions

- Each sandboxed job can write every job dir: the sandbox grants the whole
  queue dir. The runner's `status`, `note`, `cost` and `gate.log` there are
  plain writes. A fix needs a runner-owned state dir, or a sandbox that grants
  a job only its own dir. Detail: PR for `research-run`.
