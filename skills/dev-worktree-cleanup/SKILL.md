---
name: dev-worktree-cleanup
description: "Finds and removes the git worktrees and local branches of a repo whose work has already landed — branch merged into the default branch, or its upstream deleted after a merged PR. A worktree is removed with its local branch; a local branch without a worktree is deleted alone. Use when the user says 'clean up worktrees', 'remove merged worktrees', 'prune old worktrees', or 'git worktree list' shows leftovers from finished sessions. Scans first, shows every worktree and branch with its state, and removes only the merged ones the user approves; dirty, unpushed, in-use and git-ignored-file worktrees are reported and left alone."
disable-model-invocation: true
argument-hint: "[<repo path>...]"
---

# Worktree cleanup

Remove finished worktrees and local branches, and only finished ones. The
bundled `cleanup.sh` decides what is finished; this skill shows its verdict
and asks first. The queue runner calls the same `cleanup.sh remove` for the
worktree of each job it archives as merged, without a question.

## Hard boundaries — never do these

- **Never remove a worktree the scan does not rate `merged` or `prunable`.**
  `cleanup.sh remove` refuses the other states; do not work around it with
  `git worktree remove`, `--force` or `rm -rf`.
- **Never unlock a `locked` worktree.** A running session holds it.
- **Never delete a remote branch.** Only a local branch is deleted: the branch of a
  removed worktree, or a `branch:<name>` the scan rates `merged`.
- **Never delete the default branch or a checked-out branch.** The scan
  lists neither, and `remove` refuses both.
- **Never remove anything before the user approves the list.**

## Phase 1 — Scan

Run the bundled script (resolve the path from this skill's directory) outside
the sandbox, once per repo — the current repo, or each path passed as `$ARGUMENTS`:

```
bash cleanup.sh scan [<repo>]
```

In the sandbox the fetch and `gh` fail, and a merged worktree shows as `unpushed`.

It fetches with `--prune` and prints three header lines (`FETCH=`, `REPO=`,
`DEFAULT=`), then one tab-separated line per linked worktree:
`state  path  branch  reason`. Then it prints one line per local branch
without a worktree, with `branch:<name>` in the path column. The default branch and
each checked-out branch get no line. `FETCH=failed` means the states use the last
fetched refs — say so.

A branch whose upstream is deleted is `merged` only when `gh` finds a merged
PR that holds its tip. Without `gh` or a login it is `unpushed`.

| State | Meaning | Action |
| --- | --- | --- |
| `merged` | All commits on the default branch, or upstream deleted after a merged PR | removable |
| `prunable` | Directory gone, only git's record left | removable |
| `dirty` | Uncommitted or untracked changes | keep |
| `ignored` | Git-ignored files (checkpoints, data) that removal would delete; virtualenvs, caches, build output, editor and OS files do not count | keep |
| `unpushed` | Commits not on the default branch | keep |
| `locked` | Held by a running session | keep |
| `current` | This session runs in it | keep |

A `branch:<name>` line is `merged` or `unpushed` only.

Build output that counts as regenerable: `target/`, `dist/`, `build/`,
`web/dist/`, `web/test-results/` and `web/e2e/shots/`, only at those paths
from the worktree root. A nested `dist/` can hold weights, so it keeps the worktree `ignored`.
`*.tsbuildinfo` and `.hypothesis/` count at any depth.

## Phase 2 — Confirm

Per repo, show:

- the removable worktrees (`merged`, `prunable`): path, branch, reason;
- the removable `branch:<name>` lines: branch, reason;
- the `dirty`, `unpushed` and `ignored` ones, which stay: path, branch, reason;
- `locked` and `current`: one count.

**Wait for explicit approval** of the removable set; the user may narrow it.

## Phase 3 — Remove

Outside the sandbox: in it, git cannot write the repo's `.git/worktrees` and
a removal stops halfway.

```
bash cleanup.sh remove <path|branch:NAME>...
```

Pass only the approved paths and `branch:<name>` values. The script does not
fetch. It re-checks each state, removes the worktree and deletes its local
branch, or deletes the branch alone. It skips (non-zero exit) anything that
changed in between — report those, do not retry them.
A git error: report it. Never fall back to deleting directories by hand.

**Done means:** every approved worktree and branch is removed or reported as
skipped, and a final `git worktree list` per repo is shown. Stop there — do not touch
the kept worktrees.
