# Project Roadmap — agentic-dev-toolkit

> Long-lived, one per repo. Planned work only: one item per task, each
> designed well enough that a session can pick it up cold, without the
> discussion that produced it. A snapshot, not a log — finished items are
> removed; their trail lives in git history and merged PRs.

_Last updated: 2026-11-20 · extension-seam_

## Items

One item per PR — sized so a `HANDOFF.md` (the `handoff-brief` skill) can be
staged straight from it. Order matters within a track; tracks are independent.

- [ ] **Repair the 3 red checks of the 2026-11-28 toolkit-check report** —
      `eventually rendered` in `tests/vibe-web.bats` (lines 746, 750, 911);
      zero-padded PID in the `bin/gpu-queue` job id; `shellcheck disable=SC2016`
      at `tests/install.bats:14`.
      Done when `bats tests/` has 0 failures and `shfmt -f . | xargs shellcheck` exits 0.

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

### Workspace first runs (recipes: `docs/workspaces/<tool>.md`)

- [ ] **HypothesisLoop start serves its UI** — `vibe ws start hypothesisloop`
      brings up only the API (8081). The UI on 3000, which the page's
      "Open UI ↗" link names, starts only by hand (recipe step 4,
      `docs/workspaces/hypothesisloop.md`).
      Done when the card's link opens the UI after `vibe ws start
      hypothesisloop`, with no step by hand.

- [ ] **First AutoResearchClaw run** — at the first real use, queue recipe
      step 3 on turing (`tool=autoresearchclaw`, `hours=4`). The image and
      `autoresearchclaw.env` exist; step 2 passed on 2026-11-16. Revoke the
      token after the run.
      Done when `out/result` starts with `done:` and the recipe holds what
      the run proved wrong.
- [ ] **First AutoResearch run** — at the first real use, queue recipe
      step 5 on turing (`tool=autoresearch`). The image and `autoresearch.env`
      (OpenRouter route) exist; `ar-preflight-mcp.sh` passed on 2026-11-16.
      Done when `out/result` starts with `done:`, `out/files` holds the six
      paths, and the recipe holds what the run proved wrong.
