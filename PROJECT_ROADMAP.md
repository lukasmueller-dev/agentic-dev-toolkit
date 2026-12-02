# Project Roadmap — agentic-dev-toolkit

> Long-lived, one per repo. Planned work only: one item per task, each
> designed well enough that a session can pick it up cold, without the
> discussion that produced it. A snapshot, not a log — finished items are
> removed; their trail lives in git history and merged PRs.

_Last updated: 2026-11-20 · extension-seam_

## Items

One item per PR — sized so a `HANDOFF.md` (the `handoff-brief` skill) can be
staged straight from it. Order matters within a track; tracks are independent.

- [ ] **Run `research-experiment-setup` on NCBF** — after the author reviews
      `references/cards.md` and both research `SKILL.md` files; card table
      first, on the author's branch off `pncbf-v2` (NCBF facts: PR #87 body);
      apply the retro to `references/cards.md` as one commit.
      Done when NCBF's `PROJECT_STATUS.md` has the kit start date and the sim
      end-state date, and the cards carry the retro commit.

- [ ] **Move the `research` extension to `agentic-research-toolkit`** —
      `extensions/research/`, its suites (`research-*.bats`, `vibe-ws.bats`,
      `ws-*.bats`, `research.bash`) and the toolkit files it reads from its
      `../..` ([list](docs/vibe-extensions.md#calls)); the server finds it by
      one `~/.config/vibe/extensions` line. Merge only when no research run is live.
      Done when `test ! -e extensions/research` here, `vibe ext list` on the
      server prints `research` with a path in that repo, and its suites pass there.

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
