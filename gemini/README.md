# gemini/

One job adapter, [`vibe-job.sh`](vibe-job.sh): a headless session of the Antigravity CLI (`agy`).
The Gemini CLI takes no plan login. It is the twin of [`claude/vibe-job.sh`](../claude/vibe-job.sh).
Tool-agnostic files stay at the top level ([layout](../CLAUDE.md#layout-contract)).

## Requirements

- `agy` on the `PATH`, logged in.
- `jq`.
- An AppArmor profile that lets `agy` make user namespaces.
- For the W&B tools, add a `WANDB_API_KEY=` line to `~/.config/vibe/secrets.env`, then run `./install.sh gemini`. One key serves all repos.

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
- `./install.sh gemini` warns `no WANDB_API_KEY= line` or `secrets.env is missing or not readable` and writes no `wandb` entry → fix `secrets.env`, run it again. An old entry stays as it is.
- `./install.sh gemini` warns `has a blank, a quote, a backslash or a #` → only `KEY=value` and `KEY="value"` work; remove the comment or the escape.
- The W&B server gets the text `${WANDB_API_KEY}` as the key → `agy` does not expand variables in an MCP header; `./install.sh gemini` writes the key itself.
- `--settings` fails with `unknown setting "mcpServers"` → it refuses `mcpServers`; the server is in `~/.gemini/config/mcp_config.json`.
- Headless mode refuses a W&B tool call → no allow rule matches; `mcp(wandb)` does not match. `vibe-job.sh` lists each read tool as `mcp(wandb/<tool>)`; add the tool there.
- A job writes to W&B, for example a report → the `--settings` value of `agy` holds `mcp(wandb/*)`; a tool call leaves the sandbox, so allow read tools by name only.
- A command of the job prints the real W&B key → `agy` started with it in its environment, and a sandboxed command sees that; keep `env -u WANDB_API_KEY` in the call.
- A job cannot read `~/.gemini/config/mcp_config.json` → expected; the file holds the key, and `vibe-job.sh` denies `read_file` of it and of its physical path (a symlink target, a symlinked `$HOME`).
- `./install.sh gemini` warns `outside ~/.gemini` → `mcp_config.json` links to a file outside `~/.gemini` (a dotfiles repo); add the entry by hand, or make the file a regular one.
- Every W&B tool call is refused, though the tool is listed → `agy` may not match `mcp(wandb/<tool>)` by name, or the name is wrong; check it against `runtime-contract.json`. Never allow `mcp(wandb/*)`. It allows every write tool.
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
- Checked with `agy` 1.5.29 on 2026-12-12, with a dummy key and a local MCP server:
  - `agy mcp add` writes `{"mcpServers": {"<name>": {"disabled": false, "headers": {"Authorization": "Bearer …"}, "serverUrl": "…"}}}`.
  - Under `--sandbox`, `agy` connects to the server and the tool call returns its result.
  - `agy` writes a tool cache at `~/.gemini/antigravity-cli/mcp/<server>/<tool>.json`.
  - `agy` does not expand `${WANDB_API_KEY}` in an MCP header.
  - `--settings` refuses `mcpServers`.
  - Headless mode refuses a tool call with no allow rule. `mcp(<server>)` does not match; `mcp(<server>/*)` does.
  - A sandboxed command does not see `mcp_config.json` (`No such file or directory`).
  - Headless mode refuses a `read_file` of `mcp_config.json`.
  - A sandboxed command sees `WANDB_API_KEY` of the `agy` environment.
- Not checked: the `read_file` deny of the physical path on `agy`, and a sandboxed command that reads the target of a symlinked `mcp_config.json`.
- Not checked: `agy` 1.5.30. The facts above are from 1.5.29.
- Not checked: the exact-name rule `mcp(wandb/<tool>)` on `agy`. Only `mcp(<server>/*)` was tried. A wrong name blocks that read and allows no write.
- Not checked: the real W&B server through `agy`. After this PR merges, let a Gemini member of a research session call `query_wandb_tool`.
- The 16 tool names match `runtime-contract.json` in `wandb/wandb-mcp-server` (`main`), checked on 2026-12-12. Each tool has the value `read` in its `access` field.
- Not checked: the tool names on the live server. It may run another version.
- Not closed: `vibe-job.sh` does not allow `search_wandb_docs_tool`, because `search_wandb_docs_tool` sends the query text to a docs server. The Claude baseline still allows all W&B tools.
- Not closed: one key for all repos, because `mcp_config.json` is global. Claude takes a key per repo (`secrets/<repo>.env`).

## Install

`./install.sh gemini` links the shared global memory to `~/.gemini/GEMINI.md`.
It mirrors each skill of `skills/` and `vendor/skills/` as a real directory of symlinks in `~/.gemini/config/skills/<name>/`.
It never reads or writes `~/.gemini/config/skills.json`.
It merges a `wandb` entry into `~/.gemini/config/mcp_config.json`.
The entry has the URL `https://mcp.withwandb.com/mcp` and the key of `secrets.env`.
The file gets mode 600. The other servers stay. An empty file counts as `{}`.
A symlinked file stays a link. Its target gets the entry. A target outside `~/.gemini` gets no key and no entry. In that case `./install.sh gemini` warns. You add the entry by hand.
It sets only `headers` and `serverUrl` of an existing entry, so `disabled` and other fields stay.
With no key it warns and writes nothing. `--uninstall` leaves the entry and says so, if there is one.
It links each other file here to `~/.gemini/<name>`, except these:

| Skipped | Why |
| --- | --- |
| `README.md` | documents the folder |
| `vibe-job.sh` | `vibe` runs it from the checkout |
| `settings.json` | the CLI writes it; merge it as `claude/settings.json` when the file appears |
