# Project Status — agentic-dev-toolkit

> Long-lived, one per repo. The durable *current* picture of the project:
> what it is for, how it is built, what was decided, what is open. A
> snapshot, not a log — git history is the log, so finished work is removed
> rather than archived here.

_Last updated: 2026-12-21 · install-size_

## Goal

Personal tooling for agentic development on one always-on workstation, driven
from the Claude app: one repo, installed by symlink, holding the skills,
hooks, templates and agent config every other repo's work runs on.

## Architecture

See `README.md` for the component map and `CLAUDE.md` for the layout
contract and the installer's auto-discovery rules.

## Key decisions

- 2026-12-22: **the runner removes the worktree and local branch of a merged job** through `cleanup.sh remove`, the
  skill's one set of guards; no `--force`, no recurring cleanup job, a closed PR keeps both. Decisions: PR for `archive-cleanup`.
- 2026-12-21: **the Gemini code stays in `install.sh`** (W&B writer, skill-mirror checks): no size rule, and the mirror
  checks sit in shared link and prune code. Move it to a sourced file when a second agent gets its own config writer.
  Decisions: quality review 2026-12-19.
- 2026-12-12: **a Gemini member reads W&B through an `mcp_config.json` entry**: `./install.sh gemini` writes the key into
  the entry, because `agy` expands no variable in an MCP header. All repos share one key. The job allows 16 W&B read
  tools by name, denies `read_file` of `mcp_config.json` and starts `agy` without `WANDB_API_KEY`.
  Traps: `gemini/README.md`; decisions: PR for `gemini-wandb`.
- 2026-12-12: **one phone look for the dev and research pages**: the kit's phone parts, up to 1023 px; a 22 px title
  row on each tab screen, flat lists, the desk counts in one line on Home. Decisions: PR for `phone-kit`.
- 2026-12-12: **the runner is the one source of the job model**: `bin/vibe-state` reads only the files and the environment
  the runner gives it, and the page only shows the JSON. `bin/vibe-web` keeps its own `qconf` for `web_port` and
  `web_login`, which the runner never reads. Decisions: PR for `job-model-one-source`.
- 2026-12-12: **plain-words context before each question** ("Before you ask", global memory): a decision brief
  for a design choice; the queue review shows an overview, not the table. Decisions: PR for `before-you-ask`.
- 2026-12-11: **an environment fault requeues the job and stops new starts**: login, CLI option, sandbox, `gh`, disk.
  The runner deletes `fault` after its checks and a test call pass. Contract: `docs/vibe-queue.md`. Decisions: PR for `env-faults`.
- 2026-12-11: **the queue page is named agentic-dev and is at `/dev/`**: `/queue/` redirects there; the `vibe` CLI
  and the job queue keep their names. Decisions: PR for `agentic-dev-name`.
- 2026-12-11: **the desk header is one bar**: brand, tabs, counts and babysit in one 56 px row. No page shows a
  failed-today count. Decisions: PR for `desk-one-bar`.
- 2026-12-11: **the queue page has a pipeline graph and a "Config and prompt" window**: the open box
  holds the evidence; the phone keeps its stage rows. Decisions: PR for `queue-page-polish`.
- 2026-12-10: **`dev-queue-babysit` is its own skill**: it reads the row rules of `dev-queue-review`,
  which is a one-time pass. A `merge` row has a `merge` action; `retry` replaces `restage`. Decisions: PR for `content-audit`.
- 2026-12-10: **the ASD-STE100 rule leads the global memory**: every agent, every chat reply, PR body
  and job report. The slide rules left the memory for `research-slides` (research toolkit). Decisions: PR for `content-audit`.
- 2026-12-10: **`agentic-dev update` updates the toolkit**, with no alias under `vibe`.
  A failed queue page build fails the update. Decisions: PR for `rename-update-commands`.
- 2026-12-10: **a report job proposes one fix job**: `choose … fix` queues the job from its `fix-draft.md`;
  design findings go to a session; the weekly `quality-review` job uses this path. Decisions: PR for `report-fix-pipeline`.
- 2026-12-10: **default review steps `after=code,unslop,blast-radius`**: `unslop` checks
  added prose; `blast-radius` gives a verdict, no fix. Decisions: PR for `review-pipeline`.
- 2026-12-09: **a choice is a selection box** (approve, merge, needs-you, babysit step);
  the typed reply is the fallback; only a chosen option counts. Decisions: PR for `select-box`.
  An answer in a discussion or a review stays typed (2026-12-10, PR for `content-audit`).
- 2026-12-09: **the queue is the only backlog**: no repo keeps a roadmap; the
  roadmap skill, template and file are gone. PR for `recurring-cuts`.
- 2026-12-09: **no human CLI**: the user never runs `vibe` by hand; `start`, `sync`,
  `status` and `--help` are gone. The server makes the worktrees; Settings shows the toolkit state.
  Decisions: PR for `drop-human-cli`.
- 2026-12-08: **`dev-codebase-health` checks docs drift only**: dedup, complexity
  and structure go to `thermo-nuclear-code-quality-review`. Comparison: PR for
  `lean-codebase-health`. It fixes with no approval stop and is slash-only; SQ13 has
  no exception (2026-12-10, PR for `content-audit`).
- 2026-12-08: **research jobs and academic-writing skills live only in
  `agentic-research-toolkit`**: a repo opts into a job with a copy of its job file;
  the plugin install loses the skills. Decisions: PR for `research-jobs-out`.
- 2026-12-08: **a Gemini job runner, `gemini/vibe-job.sh`**: headless `agy`
  under its own sandbox, same call as the Claude runner; a queue job cannot
  commit there yet. Fence: the script header; traps: `gemini/README.md`; decisions: PR #233.
- 2026-12-07: **`vibe` is an engine with two clients**: agent sessions through
  skills and the UI. A session adds a job and starts it on approval.
  `vibe queue state` prints one JSON document (`docs/queue-state.schema.json`);
  `after=` is the ordered step list. Decisions: PR for `engine-two-clients`.
- 2026-12-09: **research runs outside the queue**: `agentic-research-toolkit` runs
  on its own; the queue has no extension seam, GPU slot, client role, status or
  report, and names no research term. Decisions: PR for `research-out`.
- 2026-11-19: **agent tools come as Claude Code plugins from the baseline**:
  RunPod and Vast.ai pinned upstream, W&B MCP from `claude/marketplace/`; keys in
  `~/.config/vibe/secrets.env` (+ `secrets/<repo>.env`); `ask` guard on GPU CLIs.
  Recipe: `docs/claude-plugins.md`; decisions: PR #220.
- 2026-12-10: **the queue page shows one job in focus**: a top bar, the job list beside
  the job, a pipeline box per skill in a graph, plain-dot badges; no state colors.
  Decisions: PRs for `queue-page-redesign` and `queue-ui-fixes`.
- 2026-12-09: **the queue page is a read-only monitor**: no action button, no write;
  the only buttons are filters, job rows, stage boxes, the graph's zoom buttons,
  the log header and the "Config and prompt" button, which opens a read-only window. Sessions do every queue action (`dev-queue-add`,
  `dev-queue-review`). The React build of `web/` replaced the bash render (2026-12-09). Decisions: PR for `page-read-only`.
- 2026-12-09: **`dev-queue-add` replaces the stage skill; approval starts the job**:
  "approve" runs `vibe queue stage --start`, "approve, hold" only stages. Decisions: PR for `queue-add`.
- 2026-11-07: **no repo hook runs with your credentials**: every unsandboxed
  git call on an agent-written tree goes through `agent_git`/`agent_push`
  (`core.hooksPath=/dev/null`). Details: `docs/vibe-queue.md`; calls: PR body.
- 2026-11-02: **features across repos**: a job stays in one repo; a feature
  file links member branches in several repos into one row, one review
  decision and one merge batch after the human test. Design: PR body.
- 2026-10-29: **review before the PR**: a `done` job with commits gets up to 2
  fresh read-only review rounds (`<id>-review<n>`); the job's own session
  fixes or rejects; the last round opens the PR with `R<n>` lines. A
  usage-limit retry resumes the saved session. Design: PR body.
- 2026-12-09: **the runner checks its results**: `check=` and the gate run after
  the agent and the last review round, one repair session, then `failed`; a
  1 h hang guard replaces the timeout; triage is gone; the runner archives a
  job whose PR merged or closed. Design: PR for `trust-checks`.
- 2026-10-29: **the queue has a read-only phone page**: `tailscale serve`
  delivers it; the React build of `web/` replaced the bash render (2026-12-09). `bin/vibe-web`
  (`/dev/api`, your `web_login` only) answers GET only since 2026-12-09.
  Design: PR body.
- 2026-10-28: **the queue runs only on the server**: each unit runs only with
  `role` = `server`. Design: PR body.
- 2026-10-28: **vibe queue replaces the shifts**: one always-on queue
  (`vibe-queue.service`), at most 8 jobs at once, no day/night window (2026-10-29);
  `dev-queue-review` runs any time. Design: PR body.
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
  queue dir. The runner's `status`, `note` and `gate.log` there are
  plain writes. A fix needs a runner-owned state dir, or a sandbox that grants
  a job only its own dir. Detail: PR for `research-run`.
