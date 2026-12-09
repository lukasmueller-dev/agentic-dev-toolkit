# agentic-dev-toolkit

Personal tooling for agentic development on one always-on workstation, driven
from the Claude app through one Remote Control server per repo
([docs](docs/remote-sessions.md)). Installed by symlink; Settings → Update
toolkit in the queue page (`vibe update-toolkit`) updates it in place.
Inspired by [this video](https://www.youtube.com/watch?v=trg1FRbpnys).

```bash
git clone <this-repo-url> ~/github/agentic-dev-toolkit
cd ~/github/agentic-dev-toolkit && ./install.sh
./install.sh doctor
```

## What's in it

| Component | What it is |
| --- | --- |
| [`bin/vibe`](bin/vibe) | One worktree per task in VS Code; `sync` carries it between machines; `queue` runs unattended agent jobs; `job` queues recurring ones; extensions add commands. [Docs](docs/remote-sessions.md), [queue](docs/vibe-queue.md), [jobs](docs/vibe-jobs.md), [extensions](docs/vibe-extensions.md) |
| [`bin/gpu-queue`](bin/gpu-queue) | One GPU job at a time across all repos; the vibe queue queues its runs here. [Docs](docs/vibe-queue.md) |
| [`bin/plug`](bin/plug) | Vendors external skills into `vendor/skills/`, pinned in `plugins.lock`. [Docs](docs/vendoring-external-skills.md) |
| [`bin/skill-lint`](bin/skill-lint) | Lints `SKILL.md` files. [Docs](docs/skill-lint.md) |
| [`skills/`](skills/) | Agent Skills (open `SKILL.md` format, not agent-specific) |
| [`templates/`](templates/) | The documents the tools emit — one copy each |
| [`memory/GLOBAL.md`](memory/GLOBAL.md) | Global memory for every agent: where information goes, handoff discipline. [README](memory/README.md) |
| [`claude/`](claude/) | Claude Code config: settings baseline (merged, not symlinked), `CLAUDE.md`, hooks, the Remote Control server unit |
| [`.claude-plugin/`](.claude-plugin/) | The same skills and hooks as a Claude Code plugin, for sessions with no `$HOME`. [Docs](docs/plugin.md) |

### Skills

| Skill | Does |
| --- | --- |
| [`dev-queue-stage`](skills/dev-queue-stage/) | Stages the work just discussed on the vibe queue: one item, a lane or a feature; you start it |
| [`dev-queue-review`](skills/dev-queue-review/) | Reviews the queue from `vibe queue state`: start, ready, answer, retry, fix, hold, drop, archive; you merge |
| [`dev-recurring-jobs`](skills/dev-recurring-jobs/) | Lists, installs and checks the jobs the 01:00 timer adds to the vibe queue |
| [`dev-codebase-health`](skills/dev-codebase-health/) | Finds drifted docs, then fixes only what you approve; weekly as a recurring job |
| [`dev-add-roadmap-item`](skills/dev-add-roadmap-item/) | Turns a discussed idea into one roadmap item: task + done-when |
| [`dev-worktree-cleanup`](skills/dev-worktree-cleanup/) | Removes worktrees (and their branches) whose work has landed, after you approve the list |

Vendored skills: [`plugins.conf`](plugins.conf). New skill: copy
[`skills/_template/`](skills/_template/SKILL.md).

## Installing

```bash
./install.sh                 # everything
./install.sh --dry           # show what would happen
./install.sh bin skills      # targets: all bin skills claude codex gemini
./install.sh doctor          # verify, report drift
./install.sh --uninstall     # remove only the symlinks this repo owns
claude --plugin-dir ~/github/agentic-dev-toolkit   # no $HOME: load as a plugin
```

- Never deletes a real file: it moves to `~/.agentic-dev-toolkit-backups/<timestamp>/`.
- Prunes its own dangling symlinks (a renamed skill) on every run.
- Merges `claude/settings.json` with `jq`; your `model`, `effortLevel` and
  permission rules stay. Entries on its `CLAUDE_SETTINGS_RETIRED` list are deleted.

After installing:

```bash
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc   # ~/.bashrc under bash
```

Then start a server per repo: [docs/remote-sessions.md](docs/remote-sessions.md).

## Docs

- [remote sessions](docs/remote-sessions.md) · [artifact architecture](docs/artifact-architecture.md)
  · [skill quality](docs/skill-quality.md) · [skill-lint](docs/skill-lint.md)
- [vendoring](docs/vendoring-external-skills.md)
  · [plugin](docs/plugin.md) · [SOTA digest](docs/sota-watch.md)
  · [vibe queue](docs/vibe-queue.md)
  · [recurring jobs](docs/vibe-jobs.md) · [vibe extensions](docs/vibe-extensions.md) · [pstack adapter](docs/pstack-adapter.md)
- [CLAUDE.md](CLAUDE.md) — conventions for agents working *on* this repo

## Requirements

- Hard: `git`, `bash` (3.2+, BSD or GNU userland).
- `jq` for the settings merge and hooks; `tmux` and systemd for the
  Remote Control servers; `gh` (optional) for PRs.
- Sandboxed Bash on Linux: `bubblewrap` and `socat`; without them commands run
  unsandboxed under the normal permission rules.

## License

[MIT](LICENSE)
