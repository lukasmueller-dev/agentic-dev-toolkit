# Spec — agentic-dev-toolkit / engine-two-clients

> The work order for one big work item, written in a grilling session before
> the work starts. It holds what and why; `HANDOFF.md` holds where the work
> stands. Change it only when the plan changes. Its last milestone is its end
> action, so it never reaches the default branch.

- **Repo:** /home/lukas-mueller/github/agentic-dev-toolkit
- **Branch:** `engine-two-clients`
- **Written:** 2026-12-07

## Goal

`vibe` is an engine with two clients: agent sessions of any provider (through 6 skills) and the UI.
A session stages a job; the human starts it. Both clients read one JSON state document.

## Non-goals

- The new UI, the skill library, any change to the look of the queue page.
- The page code (`page_*`, `status_card`, `feature_row`, `queue_web`, `templates/queue-page.*`, `bin/vibe-web` routes): it stays until the new UI replaces it.
- The extension contract (`docs/vibe-extensions.md`): describe lines, the 12 events, job keys and files, `vibe queue add|follow|archive|gpu|worker`, `vibe --help`, `VIBE_BIN`, `VIBE_STATE`, `VIBE_TOOLKIT`. No change.
- The text of `vibe queue status` and `vibe queue report`, and the client role: the research suites pin them (`tests/research-queue.bats`, `tests/vibe-ws.bats`). They go when the research extension goes.
- `bin/gpu-queue`, `claude/vibe-job.sh` (args, env, output), `skills/_lib/lib.sh`, `skills/_lib/doc-lib.sh`, `tests/helper.bash`, `tests/queue.bash`, `tests/web.bash`, `tests/page_check.py`: paths and the functions research uses stay.
- The jobs `experiment-hygiene`, `eval-regression`, `bib-check` and the 4 vendored writing skills: they stay until the research repo holds them.
- A lean `codebase-health`: it needs a `thermo-quality` comparison run first. Milestone 5 adds it to the roadmap.
- Any migration of `archive/`.
- `vendor/`: no hand edit.

## Decisions

- Clients: the human never runs `vibe` by hand. No new output is designed for a terminal.
- Read model: one Python file, standard library only, reads `$VIBE_STATE/queue` and `features/`; `vibe queue state` runs it. Reason: one implementation, a schema as the contract; a `uv` project breaks the symlink install.
- Schema: `docs/queue-state.schema.json` in git; a test fails when the document and the schema differ.
- Field names follow the research core: `state` (with `staged`), `needs_you[]` as `kind`, `id`, `text`; `machines[]` as `name`, `slots`, `busy`; a job has `id`, `repo`, `branch`, `state`, `title`, `context`, `pr`, `steps[]`, `group`, `kind`.
- Groups: a lane, a `SPEC.md` chain and a feature are `group` (the shared key) plus `kind` (`lane`, `chain`, `feature`) in the document. The engine code for them stays.
- Staged: status `staged`; `vibe queue stage <dir>...`, `vibe queue start <id>...`, `vibe queue stage --start <dir>...`. `vibe queue add` stays as it is: research calls it.
- What starts by itself: recurring jobs, `/fix` jobs, step follow-ups, limit retries. A job from a session is staged, or started when the human said so.
- Skills: `enqueue` → `queue-stage`, `review-jobs` → `queue-review`. Both name no agent product and call only `vibe` commands. `queue-stage` stages one item, a lane (2 or more items on one branch) or a feature.
- `job-prompt.md` and `feature.md` move to `skills/queue-stage/references/`. Research reads the old path: its change is listed in `pr.md` (milestone 5).
- Steps: `after=` is the ordered step list, comma-separated. `code` is `/code-review`; `review` is accepted as `code`; empty is no step. `app` and `blast-radius` are check steps (a verdict, no fix; today's `verify=`). Any other name is a skill in `skills/` or `vendor/skills/` whose findings the job's session fixes. Default: `code`. Reason: research writes `after=`; `lean-review` goes.
- `verify=` goes: its values are `after=` entries.
- Gone skills: `fill-queue`, `check-in`, `shutdown`, `handoff-brief`, `lean-audit`, `lean-review`, `codebase-map`, `implement-test-suite`, `project-status-scaffold`, `commit-push-pr`, `sync-with-main`.
- Kept skills: `queue-stage`, `queue-review`, `recurring-jobs`, `codebase-health`, `add-roadmap-item`, `worktree-cleanup`.
- Gone jobs: `lean-audit`, `codebase-map`, `stale-state`, `config-drift`, `dependency-update`, `flaky-tests`, `fresh-env`, `shortcut-debt`.
- `PROJECT_STATUS.md`, `PROJECT_ROADMAP.md`, `HANDOFF.md` and their templates stay as rules in `memory/GLOBAL.md`; no skill keeps them.
- Gone terminal comfort: `completions/`, `vibe queue add --at`, `vibe queue new --line`, `vibe queue roadmap`.
- The day in `memory/GLOBAL.md`: the UI or `queue-review` at any time; staged jobs replace the night fill; no handoff sweep.

## Milestones

- [ ] Read model: `vibe queue state` prints the state document (jobs with steps, groups, `needs_you`, features, `machines`, slots, paused, limit); the schema file; `tests/vibe-state.bats` covers a job in each state, a lane, a chain and a feature — code — done when `bats tests/vibe-state.bats` passes and `bats tests/vibe-ext.bats` passes.
- [ ] Staged state: `queue stage`, `queue start`, `stage --start`; `cancel` and `set` accept a staged job; the runner starts no staged job; `state` is `staged` in the document; the page shows a staged job under Queued with a Start button (route `start`) — code — done when `bats -f 'stage' tests/vibe-queue.bats` runs 4 or more tests and passes, and `bats tests/vibe-web.bats tests/vibe-state.bats` passes.
- [ ] Queue skills: `skills/queue-stage/` and `skills/queue-review/` per the decisions, `queue-review` on `vibe queue state`; `job-prompt.md` and `feature.md` moved, each reader in `bin/` and `tests/` changed; `fill-queue`, `check-in`, `shutdown` deleted — code — done when `./bin/skill-lint --strict skills` passes, `git grep -l 'fill-queue\|review-jobs\|enqueue' -- bin tests skills` prints nothing, and `bats tests/vibe-queue.bats tests/vibe-jobs.bats` passes.
- [ ] Step list: `after=` per the decisions; `claude/vibe-review.sh` takes the skill as an argument; `verify=` and `skills/lean-review/` deleted; the document's `steps[]` names each entry — code — done when `git grep -l 'lean-review\|verify=' -- bin claude skills` prints nothing and `bats tests/vibe-queue.bats tests/vibe-state.bats` passes.
- [ ] Deletes and docs: the other 7 gone skills with their suites and `_lib` code no reader needs; the 8 gone jobs and `.vibe-jobs/lean-audit.md`; `completions/`, `--at`, `new --line`, `queue roadmap`; `add-roadmap-item` reads the template itself; `README.md`, `PROJECT_STATUS.md`, `docs/`, `templates/README.md`, `CLAUDE.md`, `memory/GLOBAL.md` name no gone part; roadmap items for the lean `codebase-health` and for the deletes that wait for the research extension; `pr.md` lists each research change (the 2 moved paths, doc URLs) — code — done when the 6 commands of "Before committing" in `CLAUDE.md` pass in a clean clone, `ls skills | grep -vc '^_'` prints 6, and, where `~/github/agentic-research-toolkit` is readable, `VIBE_TOOLKIT=<this worktree> bats tests/` passes in a copy of it with the 2 paths changed (not readable: `pr.md` says "research suites not run").
- [ ] End action — code — done when `SPEC.md` and `HANDOFF.md` are gone and `pr.md` holds each decision.

## End action

`delete`. Each decision moves to the PR body.
