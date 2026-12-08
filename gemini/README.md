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

| Argument | Is |
| --- | --- |
| `WORKTREE` | the folder the session starts in |
| `NAME` | unused: `agy` has no flag for it, nor for a turn limit |
| `MODEL` | `--model`; empty: the `agy` default |
| `PROMPT` | the prompt file |
| `EFFORT` | `--effort` |
| `SESSION` | `--conversation`: resumes that conversation |

| Variable | Holds |
| --- | --- |
| `VIBE_JOB_DIR` | the job dir; required |
| `VIBE_STEER` | a FIFO; each NUL-ended text in it is one more user message |
| `VIBE_JOB_READ` | `:`-joined folders, read-only |

## Fence

| What | Rule |
| --- | --- |
| a command | runs in the `agy` sandbox: no network, no prompt |
| a write | `WORKTREE` and `$VIBE_JOB_DIR` only |
| a `$VIBE_JOB_READ` folder | read; a write is denied |
| `sudo`, `gh pr merge`, `gh pr ready`, `runpodctl`, `vastai` | denied |

## Traps

- A turn stops with exit 0 → an action left the fence; read `denied_actions` in its result row.
- A write under `/tmp` passes → the sandbox keeps `/tmp` writable; list the folder in `VIBE_JOB_READ`.
- git fails in a linked worktree → the sandbox hides the main `.git`.
- A file tool writes in another repo → the call has `--sandbox` alone; keep `--mode accept-edits` with `proceed-in-sandbox`.
- A command leaves the sandbox → the call has `--dangerously-skip-permissions` or `--mode auto`; add neither.
- `agy` takes the next word as its prompt → the call has `--print`; leave it out.
- The agent's shell starts outside `WORKTREE` → the call has `--add-dir`; use a `write_file(<dir>)` rule.

## What `vibe queue run --gemini` lacks

| Missing | Because |
| --- | --- |
| commits, and so a PR | git fails in the job's worktree; the edits stay there |
| review and verify steps | no `vibe-review.sh`, no `vibe-verify.sh` here |
| session resume, `HANDOFF.md` after a timeout | `bin/vibe` reads Claude events only; `agy` events differ |
| retry after a usage limit: the job fails, the next jobs hit the same limit | the same |
| turn count and run time | the same |

- A job names `model=sonnet` by default → `agy` gets that name; set `model=` to an `agy` model, or empty.
- A branch with earlier commits gets `review failed` → set `after=` (empty) in its job file.

## Open

- No deny rule covers `WORKTREE/.git`. A rewritten one makes the runner's git run the agent's config.
  Not checked: that `agy` stops that write. Check it before you run untrusted work.
- Not checked: what `agy` does with `--model sonnet`.

## Install

`./install.sh gemini` links the shared global memory to `~/.gemini/GEMINI.md`.
It links each other file here to `~/.gemini/<name>`, except these:

| Skipped | Why |
| --- | --- |
| `README.md` | documents the folder |
| `vibe-job.sh` | `vibe` runs it from the checkout |
| `settings.json` | the CLI writes it; merge it as `claude/settings.json` when the file appears |

- `~/.gemini/vibe-job.sh` stays after an update → an older install linked it; `rm` that link once.
