---
name: dev-worktree-cleanup
description: "Finds and removes the git worktrees of a repo whose work has already landed — branch merged into the default branch, or its upstream deleted after a merged PR — together with their local branches. Use when the user says 'clean up worktrees', 'remove merged worktrees', 'prune old worktrees', or 'git worktree list' shows leftovers from finished sessions. Scans first, shows every worktree with its state, and removes only the merged ones the user approves; dirty, unpushed, in-use and git-ignored-file worktrees are reported and left alone."
disable-model-invocation: true
argument-hint: "[<repo path>...]"
---

# Worktree cleanup

Remove finished worktrees, and only finished ones. The bundled `cleanup.sh`
decides what is finished; this skill shows its verdict and asks first.

## Hard boundaries — never do these

- **Never remove a worktree the scan does not rate `merged` or `prunable`.**
  `cleanup.sh remove` refuses the other states; do not work around it with
  `git worktree remove`, `--force` or `rm -rf`.
- **Never unlock a `locked` worktree.** A running session holds it.
- **Never delete a remote branch.** Only the local branch of a removed
  worktree goes.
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
`state  path  branch  reason`. `FETCH=failed` means the states use the last
fetched refs — say so.

A branch whose upstream is deleted is `merged` only when `gh` finds a merged
PR that holds the local HEAD. Without `gh` or a login it is `unpushed`.

| State | Meaning | Action |
| --- | --- | --- |
| `merged` | All commits on the default branch, or upstream deleted after a merged PR | removable |
| `prunable` | Directory gone, only git's record left | removable |
| `dirty` | Uncommitted or untracked changes | keep |
| `ignored` | Git-ignored files (checkpoints, data) that removal would delete; virtualenvs, caches, build output, editor and OS files do not count | keep |
| `unpushed` | Commits not on the default branch | keep |
| `locked` | Held by a running session | keep |
| `current` | This session runs in it | keep |

## Phase 2 — Confirm

Per repo, show:

- the removable worktrees (`merged`, `prunable`): path, branch, reason;
- the `dirty`, `unpushed` and `ignored` ones, which stay: path, branch, reason;
- `locked` and `current`: one count.

**Wait for explicit approval** of the removable set; the user may narrow it.

## Phase 3 — Remove

Outside the sandbox: in it, git cannot write the repo's `.git/worktrees` and
a removal stops halfway.

```
bash cleanup.sh remove <path>...
```

Pass only the approved paths. The script re-checks each state, removes the
worktree, deletes its local branch, and skips (non-zero exit) anything that
changed in between — report those, do not retry them.
A git error: report it. Never fall back to deleting directories by hand.

**Done means:** every approved worktree is removed or reported as skipped,
and a final `git worktree list` per repo is shown. Stop there — do not touch
the kept worktrees.
