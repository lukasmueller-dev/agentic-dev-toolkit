# Recurring jobs

A job is a prompt plus a schedule. At 01:00 `vibe job due` adds every due job
to the vibe queue (`docs/vibe-queue.md`); `/dev-queue-review` shows the result.
Catalogue and prompt: [`jobs/`](../jobs/).

## Requirements

- The vibe queue running (`docs/vibe-queue.md`).
- Repos sit under `~/github` (`VIBE_ROOT`). A repo with `.vibe-jobs/*.md` is opted in.

## 1. Opt a repo in

Commit one file per job in `<repo>/.vibe-jobs/`:

- `<catalogue job>.md` (e.g. `codebase-health.md`): runs that catalogue entry as it is; the file's content is ignored.
- `<other name>.md`: a full job. Frontmatter `schedule` (`daily`, `weekly`, `monthly`), `day` (`mon`…`sun`, optional), `output` (`pr`, `report`), then the task as the body. Shape: `jobs/_template.md`.

## 2. Install the timer

Server machine only (`~/.config/vibe/role` holds `server`).

```bash
systemctl --user link ~/.claude/systemd/vibe-jobs.service ~/.claude/systemd/vibe-jobs.timer
systemctl --user enable --now vibe-jobs.timer
```

Each `agentic-dev update` stops and disables a linked `vibe-triage.timer`, because triage is gone.

## 3. Verify

```bash
vibe queue state | jq .recurring         # repo × job: schedule, day, output, last_run, next_run, state (due, not due, queued, invalid)
vibe job due --dry                       # what the next 01:00 run queues
vibe job run <repo> <job>                # one job now
systemctl --user list-timers vibe-jobs.timer
```

The page's Recurring tab shows the same rows, read-only. A session runs `vibe job run`.

## Catalogue

| Job | Schedule | Output | Does |
| --- | --- | --- | --- |
| `codebase-health` | weekly, sat | pr | `dev-codebase-health` unattended: docs-drift fixes as commits |
| `toolkit-check` | weekly, sat | report | toolkit repo: `install.sh doctor`, `plug verify`, upstream vendor commits, lint, tests |
| `sota-digest` | weekly, sat | pr | toolkit repo: the week's `docs/sota/<week>.md` by the repo-local `sota-digest` skill |
| `quality-review` | weekly, sat | report | `thermo-nuclear-code-quality-review` over last week's merges and the files they touch; a `fix-draft.md` for the plain code fixes |

New entry: copy `jobs/_template.md`.

## Layout

| Where | Holds |
| --- | --- |
| `jobs/<job>.md` | catalogue: frontmatter `schedule` `day` `output` `model` `after`, then the task |
| `jobs/job-prompt.md` | the prompt every recurring job gets, the task filled in |
| `<repo>/.vibe-jobs/<job>.md` | opt-in: a catalogue name, or a full job with the same keys |
| `~/.local/state/vibe/jobs/<repo>/<job>/last-run`, `last-result` | epoch the job was last queued; the last `done:` result line, the prompt's **Last run** |
| `~/.local/state/vibe/queue/<id>/` | the queued job (`docs/vibe-queue.md`) |
| `job` | `repo=` `branch=jobs/<job>` `model=` `recurring=<job>` `output=pr\|report` `context=Recurring <schedule> job <job>.` `after=` (only when set) |

Rules the dispatcher keeps:

- Due: 1 (`daily`), 7 (`weekly`) or 28 (`monthly`) days after the date of `last-run`, on `day` when set.
- `last-run` is written when the job is queued, by the timer or `vibe job run`: a weekly job stays on its day.
- A job with an unfinished copy in the queue (`queued`, `running`) is not queued again; its state is `queued`.
- One branch per job, `jobs/<job>`, reused while its PR is open; the runner replaces the PR body.
- A reused worktree that is clean and has no commits outside `origin/<default>` moves to `origin/<default>` before each run. A report job never commits, so it reads the newest tree.
- `after`: the review steps before the PR opens. A job without it gets the queue's default ([steps](vibe-queue.md)). `after:` empty skips them; `sota-digest` does, a digest has no correctness to review.
- A job whose PR merged or closed: the runner archives it ([archive](vibe-queue.md)).
- A report job may end with `Fix <n> findings in one PR? [fix] [skip]` and a `fix-draft.md`. The answer `fix` queues one fix job ([choose](vibe-queue.md)).

## What breaks it

- State `invalid` → `vibe job run <repo> <job>` prints why: no catalogue entry and no `schedule`, a bad `schedule` or `day`, no body, a bad `after`.
- The timer fired, nothing ran → `~/.config/vibe/role` is not `server`, or `vibe job due --dry` lists nothing, or `vibe-queue.service` is not running.
