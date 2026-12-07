# gemini/

One job adapter, [`vibe-job.sh`](vibe-job.sh): a headless session of the Antigravity CLI (`agy`).
The Gemini CLI takes no plan login. It is the twin of [`claude/vibe-job.sh`](../claude/vibe-job.sh).
Tool-agnostic files stay at the top level ([layout](../CLAUDE.md#layout-contract)).

## Requirements

- `agy`, logged in, on the `PATH` or at `~/.local/bin/agy`.
- `jq`.
- An AppArmor profile that lets `agy` make user namespaces.

## Call

```bash
VIBE_JOB_DIR=<job dir> gemini/vibe-job.sh WORKTREE NAME MODEL PROMPT [EFFORT] [SESSION] [MAX_TURNS]
```

| Argument | Is |
| --- | --- |
| `WORKTREE` | the folder the session starts in |
| `NAME`, `MAX_TURNS` | unused: `agy` takes no session name and no turn cap |
| `MODEL` | empty, `sonnet` or `opus` (a queue's names): `gemini-4-neon-high`, with `EFFORT` `gemini-4-neon` |
| `PROMPT` | the prompt file |
| `EFFORT` | `--effort` |
| `SESSION` | `--conversation`: resumes that conversation |

| Variable | Holds |
| --- | --- |
| `VIBE_JOB_DIR` | the job dir; required |
| `VIBE_STEER` | a FIFO; each NUL-ended text in it is one more user message |
| `VIBE_JOB_READ` | colon-separated folders the sandbox shows read-only (a tool on the `PATH`) |

The sandbox writes only in `WORKTREE`, its git dir and `$VIBE_JOB_DIR`. A command has no network.
The call denies writes to the git `config`, `hooks`, `commondir` and the `WORKTREE/.git` file.

## Traps

- A command leaves the sandbox → the call holds `--dangerously-skip-permissions`; never add it.
- `agy` takes the next word as its prompt → the call holds `--print`; leave it out.
- The agent's shell starts outside `WORKTREE` → the call holds `--add-dir`; use a `write_file(<dir>)` rule.
- `agy` stops at start → `MODEL` has an effort suffix and `EFFORT` differs; pass the base name.

## What `vibe queue run --gemini` lacks

| Missing | Because |
| --- | --- |
| review and verify steps | no `vibe-review.sh`, no `vibe-verify.sh` here |
| session resume, `HANDOFF.md` after a timeout | `bin/vibe` reads Claude events only; `agy` events differ |
| retry after a usage limit: the job fails, the next jobs hit the same limit | the same |
| cost line | the same |

- A good job's PR says `review failed` or `verify failed` → set `after=` (empty) in `queue.conf` before a `--gemini` run.
- That line also stops the review of Claude jobs. A job file's own `after=` wins over it.

## Open

A job that follows injected text can run code as you, through git. Close both before you run untrusted work:

- The allow rule opens the whole git common dir: no deny rule covers other worktrees, `modules/` or `config.worktree`.
  Try live: allow only `objects`, `refs`, `logs` and this worktree's git dir.
- No live check shows that `agy` stops a shell command that writes a denied path.

Also not checked with the real `agy`:

- a job still commits with the deny rules;
- `agy` takes `gemini-4-neon` with `--effort`.

## Install

`./install.sh gemini` links the shared global memory to `~/.gemini/GEMINI.md`.
It links each other file here to `~/.gemini/<name>`, except these:

| Skipped | Why |
| --- | --- |
| `README.md` | documents the folder |
| `vibe-job.sh` | `vibe` runs it from the checkout |
| `settings.json` | the CLI writes it; merge it as `claude/settings.json` when the file appears |
