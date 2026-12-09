# Project Roadmap — agentic-dev-toolkit

> Long-lived, one per repo. Planned work only: one item per task, each
> designed well enough that a session can pick it up cold, without the
> discussion that produced it. A snapshot, not a log — finished items are
> removed; their trail lives in git history and merged PRs.

_Last updated: 2026-12-07 · engine-two-clients_

## Items

One item per PR — sized so `queue-stage` can stage one job straight from it. Order matters within a track; tracks are independent.

### Vibe queue follow-ups (design: PR for `job-review`)

- [ ] **Opt every roadmap repo into `roadmap-cleanup`** — the catalogue job
      exists, but only this repo opts in, and it has never run. In each repo
      with a `PROJECT_ROADMAP.md`: `vibe job add <repo> roadmap-cleanup`, commit.
      Done when
      `for r in ~/github/*/PROJECT_ROADMAP.md; do [ -f "${r%/*}/.vibe-jobs/roadmap-cleanup.md" ] || echo "$r"; done`
      prints nothing, and `gh pr diff <n> --name-only` on the first
      `jobs/roadmap-cleanup` PR prints only `PROJECT_ROADMAP.md`.
- [ ] **Archive a GPU run outside a job** — a run submitted with
      `gpu-queue` directly shows in the page's Done section as one of the
      last 3 finished runs (`gpu_outside`, `bin/vibe`) and has no archive
      action.
      Done when the page and the CLI can archive such a run, and the run
      leaves Done at once.

### After the engine split (decisions: PR for `engine-two-clients`)

- [ ] **Drop the terminal output the research suites pin** — once research no
      longer reads it: the text of `vibe queue status` and `vibe queue report`,
      and the client role (`client <host>` over ssh).
      Done when the research repo's suites pass without them and `bats tests/` passes here.

- [ ] **Remove the human-only vibe commands** — the user never runs `vibe` by
      hand: `vibe start`, `vibe sync`, `vibe status --<agent>`, `vibe --help`,
      their hooks `claude/vibe-start.sh`, `claude/vibe-status.sh` and `toolkit_check`.
      Done when
      `grep -rnE 'vibe (start|sync|status)\b|vibe --help|vibe help|vibe-(start|status)\.sh|toolkit_check' bin/ claude/ docs/ memory/ skills/ tests/ README.md`
      prints nothing and `bats tests/vibe.bats tests/vibe-ext.bats tests/install.bats` passes.

### Health items (repo review of 2026-11-03)

- [ ] **[health] Prove the job write fence** — `blockWritesOutsideWorkingDirectories`
      is in `claude/vibe-job-settings.json`, but the settings reference did not
      list it (`docs/sota/2026-W44.md`) and no test shows a refused write.
      Done when a smoke job's Write outside its worktree and job dir is
      refused, and its `result` and `report.md` still land.

- [ ] **[health] Hook for the program-flag spellings a deny glob misses** — the
      deny rules in `claude/settings.json` match a flag as a word, so
      `git clone -qvu <cmd>`, `rsync -ave <cmd>`, `scp -rS <cmd>`, `git grep -nO<cmd>`,
      `ssh -vF <cfg>`, `ssh -o proxycommand=<cmd>` and a quoted flag still run a
      program outside the sandbox. Add a `PreToolUse` hook beside
      `claude/hooks/deny-push-force-cluster.sh`, wired in `claude/settings.json`
      and `.claude-plugin/hooks.json` (PR of `job-exec-guards`).
      Done when a `tests/hooks.bats` case denies each spelling, `tests/plugin.bats`
      passes, and the `CLAUDE.md` line "No hook covers these yet" is deleted.
