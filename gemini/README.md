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
| `MODEL` | empty: `gemini-4-neon-high` |
| `PROMPT` | the prompt file |
| `EFFORT` | `--effort` |
| `SESSION` | `--conversation`: resumes that conversation |

| Variable | Holds |
| --- | --- |
| `VIBE_JOB_DIR` | the job dir; required |
| `VIBE_STEER` | a FIFO; each NUL-ended text in it is one more user message |
| `VIBE_JOB_READ` | colon-separated folders the sandbox shows read-only (a tool on the `PATH`) |

The sandbox writes only in `WORKTREE`, its git dir and `$VIBE_JOB_DIR`. A command has no network.

## Traps

- A command leaves the sandbox → the call holds `--dangerously-skip-permissions`; never add it.
- `agy` takes the next word as its prompt → the call holds `--print`; leave it out.
- The agent's shell starts outside `WORKTREE` → the call holds `--add-dir`; use a `write_file(<dir>)` rule.
- A `vibe queue` review or verify step fails → this folder has no `vibe-review.sh` and no `vibe-verify.sh`.

## Install

`./install.sh gemini` links the shared global memory to `~/.gemini/GEMINI.md`.
It links each other file here to `~/.gemini/<name>`, except these:

| Skipped | Why |
| --- | --- |
| `README.md` | documents the folder |
| `vibe-job.sh` | `vibe` runs it from the checkout |
| `settings.json` | the CLI writes it; merge it as `claude/settings.json` when the file appears |
