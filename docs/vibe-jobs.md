# Recurring jobs

A job is a prompt plus a schedule. At 01:00 `vibe job due` adds every due job
to the vibe queue (`docs/vibe-queue.md`); `/dev-queue-review` shows the result. Each
hour `vibe job triage` checks the open agent PRs and archives the jobs whose PR
is merged or closed. Catalogue and prompt: [`jobs/`](../jobs/).

## Requirements

- The vibe queue running (`docs/vibe-queue.md`).
- Repos sit under `~/github` (`VIBE_ROOT`). A repo with `.vibe-jobs/*.md` is opted in.

## 1. Opt a repo in

Commit one file per job in `<repo>/.vibe-jobs/`:

- `<catalogue job>.md` (e.g. `codebase-health.md`): runs that catalogue entry as it is; the file's content is ignored.
- `<other name>.md`: a full job. Frontmatter `schedule` (`daily`, `weekly`, `monthly`), `day` (`mon`…`sun`, optional), `output` (`pr`, `report`), then the task as the body. Shape: `jobs/_template.md`.

## 2. Install the timers

Server machine only (`~/.config/vibe/role` holds `server`).

```bash
systemctl --user link ~/.claude/systemd/vibe-jobs.service ~/.claude/systemd/vibe-jobs.timer \
  ~/.claude/systemd/vibe-triage.service ~/.claude/systemd/vibe-triage.timer
systemctl --user enable --now vibe-jobs.timer vibe-triage.timer
```

Each `vibe update-toolkit` links and enables `vibe-triage.timer` on a server with `vibe-jobs.timer` enabled and no triage timer linked; a linked one stays as it is.

## 3. Verify

```bash
vibe queue state | jq .recurring         # repo × job: schedule, day, output, last_run, next_run, state (due, not due, queued, invalid)
vibe job due --dry                       # what the next 01:00 run queues
vibe job run <repo> <job>                # one job now
vibe job triage [<repo>...]              # agent PRs now; lines also in ~/.local/state/vibe/triage.md
systemctl --user list-timers vibe-jobs.timer vibe-triage.timer
```

The page's Recurring tab shows the same rows, with Run.

## Catalogue

| Job | Schedule | Output | Does |
| --- | --- | --- | --- |
| `codebase-health` | weekly, sat | pr, 2h | `dev-codebase-health` unattended: docs-drift fixes as commits |
| `toolkit-check` | weekly, sat | report, 30m | toolkit repo: `install.sh doctor`, `plug verify`, upstream vendor commits, lint, tests |
| `sota-digest` | weekly, sat | pr, 2h | toolkit repo: the week's `docs/sota/<week>.md` by the repo-local `sota-digest` skill |

New entry: copy `jobs/_template.md`.

## Layout

| Where | Holds |
| --- | --- |
| `jobs/<job>.md` | catalogue: frontmatter `schedule` `day` `output` `model` `timeout` `after` `kind`, then the task |
| `jobs/job-prompt.md` | the prompt every recurring job gets, the task filled in |
| `<repo>/.vibe-jobs/<job>.md` | opt-in: a catalogue name, or a full job with the same keys |
| `~/.local/state/vibe/jobs/<repo>/<job>/last-run`, `last-result` | epoch the job was last queued; the last `done:` result line, the prompt's **Last run** |
| `~/.local/state/vibe/queue/<id>/` | the queued job (`docs/vibe-queue.md`) |
| `job` | `repo=` `branch=jobs/<job>` `model=` `timeout=` `recurring=<job>` `output=pr\|report` `after=` (only when set) |

Rules the dispatcher keeps:

- Due: 1 (`daily`), 7 (`weekly`) or 28 (`monthly`) days after the date of `last-run`, on `day` when set.
- `last-run` is written when the job is queued, by the timer or `vibe job run`: a weekly job stays on its day.
- A job with an unfinished copy in the queue (`queued`, `running`, `gpu`) is not queued again; its state is `queued`.
- One branch per job, `jobs/<job>`, reused while its PR is open; the runner replaces the PR body.
- `after`: `review` (the default) queues a review before the PR opens (`docs/vibe-queue.md`). `after:` empty skips it; `sota-digest` does, a digest has no correctness to review.
- `kind: gpu`: the job queues its run with `vibe queue gpu`; the follow-up `<id>-gpu` finishes it (`docs/vibe-queue.md`). `last-result` changes when the follow-up ends, not when the queuing session does.

Rules triage keeps (every repo under `VIBE_ROOT`, open PRs labelled `agent`):

- `mergeable: CONFLICTING` → merge the base in a scratch worktree, push the head. A real conflict, a running job on the branch, or unpushed local commits: no push, one line.
- Your `/fix <text>` comment or review, or your "Request changes" review → one fix job (`vibe queue fix`). Its prompt gets the text and your inline comments since the last non-merge commit.
- `event=<id>` in the job file keeps it to one job per event. When the job ends, one `**Fix job**` comment on the PR carries its `result`.
- A later non-merge commit answers an event. The commits of a fix job answer only the events of that job.
- Your login: `pr_login=` in `queue.conf`, else `gh api user`. No login: no fix job.
- Another login: a triage line. Its text reaches no prompt.
- A job queued or running on the branch, a PR with no job, or no text: a `no fix job:` line. The next triage tries again.
- A failed check, and other comments or reviews newer than the last non-merge commit: one line each.
- The lines replace `triage.md`; the report shows them under `## Triage`, the page's Jobs tab in its PR problems fold. Nothing to report: no file.
- An ended job whose PR is merged or closed → the archive, one `gh pr view` per PR. A held job, a research job and a feature member stay. With `<repo>`: that repo's jobs only.

## What breaks it

- State `invalid` → `vibe job run <repo> <job>` prints why: no catalogue entry and no `schedule`, a bad `schedule` or `day`, no body, a bad `after`.
- The timer fired, nothing ran → `~/.config/vibe/role` is not `server`, or `vibe job due --dry` lists nothing, or `vibe-queue.service` is not running.
- A conflicted PR has no triage line → GitHub reports `mergeable` `UNKNOWN` until it computes it; the next hour catches it.
- `needs a hand merge` → a real text conflict; merge by hand, or requeue the task.
- The triage header shows `01:00` only, `/fix` starts nothing → `vibe-triage.timer` is not linked: Update toolkit on the page (`vibe update-toolkit`), or step 2.
- `/fix` starts nothing → triage runs each hour; the comment must start with `/fix`; a commit after it answers it, so write it again.
- "Request changes" is off → GitHub refuses it on your own PR, and the runner's `gh` login opens the PRs. Use `/fix <text>`, or run `gh` as a second account with `pr_login=<you>`.
