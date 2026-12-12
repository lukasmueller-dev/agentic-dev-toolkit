# gemini/

One job adapter, [`vibe-job.sh`](vibe-job.sh): a headless session of the Antigravity CLI (`agy`).
The Gemini CLI takes no plan login. It is the twin of [`claude/vibe-job.sh`](../claude/vibe-job.sh).
Tool-agnostic files stay at the top level ([layout](../CLAUDE.md#layout-contract)).

## Requirements

- `agy` on the `PATH`, logged in.
- `jq`.
- An AppArmor profile that lets `agy` make user namespaces.

## Call

```bash
VIBE_JOB_DIR=<job dir> gemini/vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION]
```

Arguments and fence: the head comment and the `deny` list of [`vibe-job.sh`](vibe-job.sh).

| Variable | Holds |
| --- | --- |
| `VIBE_JOB_DIR` | the job dir; required |
| `VIBE_JOB_READ` | `:`-joined folders, read-only; `WORKTREE` and `VIBE_JOB_DIR` stay writable inside one |

## Traps

- The run stops with `has a submodule` → no deny rule covers `<submodule>/.git`; run no Gemini job on that repo.
- The runner's git runs a command of the job → the job rewrote `WORKTREE/.git`; keep its deny rule.
- A turn stops with exit 0 → an action left the fence; read `denied_actions` in its result row.
- A file tool gets `Matches user-configured deny rule` under an allow rule → any deny over a path wins for a file tool;
  keep `WORKTREE` and `VIBE_JOB_DIR` out of every deny rule.
- A write under `/tmp` passes → the sandbox keeps `/tmp` writable; list the folder in `VIBE_JOB_READ`.
  A read folder that holds `WORKTREE` or `VIBE_JOB_DIR` gets no deny, so keep such a folder out of `/tmp`.
- A commit fails with `Read-only file system` → `WORKTREE` is a main checkout, and its `.git` deny covers the git dir;
  use a linked worktree.
- A deny rule has no effect → its path is missing, and `agy` drops the rule; make the path before the run.
- A file tool writes in another repo → the call has `--sandbox` alone; keep `--mode accept-edits` with `proceed-in-sandbox`.
- A command leaves the sandbox → the call has `--dangerously-skip-permissions` or `--mode auto`; add neither.
- `agy` takes the next word as its prompt → the call has `--print`; leave it out.
- The agent's shell starts outside `WORKTREE` → the call has `--add-dir`; use a `write_file(<dir>)` rule.
- No skill of `~/.claude/skills` loads in `agy` → it skips a symlinked skill directory; `./install.sh gemini` mirrors each skill into `~/.gemini/config/skills/<name>/`.

## What `vibe queue run --gemini` lacks

| Missing | Because |
| --- | --- |
| review and verify steps | no `vibe-review.sh`, no `vibe-verify.sh` here |
| session resume, `HANDOFF.md` after a timeout | `bin/vibe` reads Claude events only; `agy` events differ |
| retry after a usage limit: the job fails, the next jobs hit the same limit | the same |
| turn count and run time | the same |

- A job names `model=sonnet` by default → `agy` gets that name; set `model=` to an `agy` model, or empty.
- A branch with earlier commits gets `review failed` → set `after=` (empty) in its job file.

## Open

- Checked with `agy` 1.5.27 on 2026-12-09, by a shell command in a linked worktree: `git commit` passes;
  each deny rule stops a write and a rename. Check again after an `agy` update.
- Checked the same day, with `WORKTREE` and `VIBE_JOB_DIR` inside a read folder: the edit and write tools and a shell
  command write there; the `WORKTREE/.git` and read-folder denies stop a file tool. Not checked: the git-dir denies.
- Not closed: a job can make `config.worktree` in a git dir (missing path). Git reads it once `extensions.worktreeConfig`
  is on; `git sparse-checkout` sets it.
- Not closed: a job can `git init` a folder in `WORKTREE`, commit in it and `git add` it (a gitlink). The runner's
  `git status` then runs its `core.fsmonitor`.
- Not checked: what `agy` does with `--model sonnet`.

## Install

`./install.sh gemini` links the shared global memory to `~/.gemini/GEMINI.md`.
It mirrors each skill of `skills/` and `vendor/skills/` as a real directory of symlinks in `~/.gemini/config/skills/<name>/`.
It never reads or writes `~/.gemini/config/skills.json`.
It links each other file here to `~/.gemini/<name>`, except these:

| Skipped | Why |
| --- | --- |
| `README.md` | documents the folder |
| `vibe-job.sh` | `vibe` runs it from the checkout |
| `settings.json` | the CLI writes it; merge it as `claude/settings.json` when the file appears |
