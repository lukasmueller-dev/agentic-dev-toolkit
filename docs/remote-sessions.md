# Remote sessions

One Claude Code Remote Control server per repo, on the always-on machine, in
worktree mode. Sessions start, run and end from the Claude app or
claude.ai/code. Unit: [`claude/systemd/claude-rc@.service`](../claude/systemd/claude-rc@.service).

## Requirements

- `claude auth login` with a claude.ai subscription — API keys and
  `setup-token` tokens cannot start Remote Control.
- `tmux` and a systemd user session.
- `./install.sh claude` has run, so `~/.claude/systemd/` exists.

## 1. Trust the repo once

```bash
cd ~/github/<repo> && claude    # accept the trust prompt, then /exit
```

## 2. Install the unit

Server machine only — on every other machine the unit skips itself.

```bash
mkdir -p ~/.config/vibe && echo server > ~/.config/vibe/role
systemctl --user link ~/.claude/systemd/claude-rc@.service
loginctl enable-linger "$USER"    # servers keep running with nobody logged in
```

## 3. Start a server per repo

```bash
systemctl --user enable --now claude-rc@<repo>
```

Repo outside `~/github`: `systemctl --user edit claude-rc@<repo>` and set
`[Service]` `WorkingDirectory=/path/to/repo`.

## 4. Verify

```bash
tmux -L claude-rc-<repo> attach    # the server's screen; detach: Ctrl-b d
```

The app's new-session picker offers the repo on this machine.

## Task flow

| Step | How |
| --- | --- |
| Start | New session in the app → own worktree `<repo>/.claude/worktrees/<name>`, branch `worktree-<name>` |
| Hand to an agent | `/dev-queue-add` adds a job and starts it on approval; `/dev-queue-review` starts a held one (`vibe queue start <id>`) |
| Finish | commit, push, open a PR, merge; a clean worktree is removed when its session ends |
| Leftovers | The queue removes the worktree and branch of a merged job. `/dev-worktree-cleanup` removes the other merged worktrees and local branches after you approve |
| Update the toolkit | a session runs `agentic-dev update`: pull (ff-only, clean `main` only), `install.sh`, `doctor`; reloads systemd if a unit in `claude/systemd/` changed; on a server restarts `vibe-queue.service` if `bin/vibe` or `skills/_lib/lib.sh` changed (running jobs keep going), and `vibe-web.service` if `bin/vibe-web` changed |

Settings → Toolkit shows the installed commit and whether the checkout is behind `origin/main`, off `main`, or dirty (fetch at most every 5 min). Fix: a session runs `agentic-dev update`.

## Remove a server

```bash
vibe server-remove <repo>
```

Runs `systemctl --user disable --now claude-rc@<repo>`, then deletes the unit file when it is a symlink.
A `claude-rc@<repo>.service.d/` drop-in dir stays: a re-add keeps its settings.

## What breaks it

- `agentic-dev: install.sh failed` after `the queue page build failed` or `npm not found` → repair the cause and run `agentic-dev update` again. The failed run already did the reload and the restarts.
- `vibe: install.sh failed` on the update that first installs `agentic-dev` → repair the cause, run `agentic-dev update`, then `systemctl --user daemon-reload && systemctl --user try-restart vibe-queue.service vibe-web.service`.
- `git-lfs: push by hand` from the runner → hooks are off, so the LFS upload hook does not run. Push that branch yourself.
- `systemctl --user status claude-rc@<repo>` says `condition failed` → no
  `server` in `~/.config/vibe/role`; step 2.
- `Workspace not trusted` on the server screen → step 1, then
  `systemctl --user restart claude-rc@<repo>`.
- Sessions gone after `systemctl --user stop` or `restart` → the server
  archives them (`--no-create-session-in-dir`); finish them first.
- Every session of a repo stopped → the server stopped; the unit restarts it
  after 10 s. The old sessions may not come back (not tried).
- Servers stop at logout → `loginctl enable-linger "$USER"`.
- No network for about 10 min → the server exits; the unit restarts it. The old
  sessions may not come back (not tried).
- Machine reboot → expect the old sessions not to come back (not tried).
- `systemctl --user` cannot find `claude` → it is not under `~/.local/bin`;
  set `Environment=PATH=…` in `systemctl --user edit claude-rc@<repo>`.
- `git switch`, `git worktree add` or `git push` refused in a session → the
  sandbox; approve the unsandboxed retry in the app.

## Docker gate in sessions

An interactive session (app or VS Code) runs a repo's Docker test gate
(example: humanoid_bridge `tools/test.sh --docker`) without approval. Only the
gate command leaves the sandbox; the rootful daemon stays. Vibe jobs: last
bullet of "What breaks it".

### Requirements

- `docker` on `PATH`, and your user in the `docker` group.
- The gate passes on the host.

### 1. Commit the repo setting

The sandbox denies agent writes to `<repo>/.claude/settings.json`, so you write
it. Swap in the repo's gate command.

```json
{"permissions": {"allow": ["Bash(tools/test.sh --docker)", "Bash(tools/test.sh --docker --rebuild)"]},
 "sandbox": {"excludedCommands": ["tools/test.sh --docker", "tools/test.sh --docker --rebuild"]}}
```

### 2. Verify

In a new session, the agent runs `tools/test.sh --docker` with no prompt; it
exits 0.

### What breaks it

- `cd`, a redirect, `$(...)` or a `./` prefix changes the call text → the call
  stays sandboxed → `permission denied` on `/var/run/docker.sock`.
- `sandbox.network.allowUnixSockets` is macOS-only; Linux ignores it (the
  seccomp filter blocks `socket(AF_UNIX)`). `allowAllUnixSockets` opens D-Bus
  (`systemd-run --user` → unsandboxed command). Use neither.
- Accepted risk: an agent can edit the excluded script or the Dockerfile;
  Docker then runs that code outside the sandbox with root-equivalent access
  to the host (`docker` group).
- A vibe job ignores this setting (`--settings` with `allowUnsandboxedCommands`
  false makes the sandbox admin-required) and has no unsandboxed retry → commit
  `.vibe-jobs/gate`; the runner runs it unsandboxed after the agent
  ([`docs/vibe-queue.md`](vibe-queue.md)).
