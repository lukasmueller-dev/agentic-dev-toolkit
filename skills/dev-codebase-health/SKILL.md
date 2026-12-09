---
name: dev-codebase-health
description: Finds documentation that has drifted out of sync with the code (docstrings, usage text, README, CLAUDE.md, status files, config comments), reports it grouped by file, then fixes the docs to match the code after the user approves, as one PR. Use when the user asks for a health check, a docs check, whether the README, docs or comments are still accurate, or for stale docs. For duplication, complexity and structure, the user runs `thermo-nuclear-code-quality-review` and names the whole repo as its scope.
---

# Codebase health: docs drift

- Never change code. A doc fix makes the doc match the code, never the reverse.
- Never fix before the user approves (unattended: the job prompt is the approval).
- One PR per run; one commit per fix.
- Duplication, complexity and structure are out of scope. Point the user to `thermo-nuclear-code-quality-review` with the whole repo as its scope: it reviews only the branch's changes by default.

## 1. Resolve scope

- Scope: the path the user gives; default the whole repo.
- State file: `${XDG_STATE_HOME:-~/.local/state}/codebase-health/<repo name>/state.json`, holds `{"last_scanned_commit": "<sha>", "last_run": "<ISO date>"}`.
- State file present: the targets are the files changed since that SHA (`git diff --name-only <sha>..HEAD`). Check every doc surface in a target (docstrings, comments, usage text) and every doc that names a target or its flags, keys or commands. Absent: full scan.

## 2. Scan

Check every doc surface against the code it describes. Run a documented command only if it is read-only (`--help`, `--dry-run`, a listing); else read the code. A command that writes, installs or drives hardware is never run before step 4.

| Doc surface | Check against |
| --- | --- |
| Docstrings, doc comments | signature, parameter names, return type, raised errors, exit codes |
| `usage()` / `--help` / argparse text | the flags the parser really accepts |
| README, setup and usage docs | manifest (`pyproject.toml`, `package.json`), real scripts, paths, requirements |
| Instruction file (`CLAUDE.md`, `AGENTS.md`), `docs/` | repo layout, commands, and whether a "planned" or "to do" item is already built |
| Status and roadmap files | the code: a fact (rate, name, branch) that no longer holds |
| Config comments, example configs, `.env.example` | the keys and paths the code reads |
| Code comments | what the code below them does now |

Shell scripts often have no extension: list them with `shfmt -f <scope>`.

## 3. Report

Chat, grouped by file, no ranking:

```
## path/to/file.py
- [docs] docstring of train() says it returns dict; it returns TrainResult. Fix: update the docstring. Risk: none.
```

Each line: location, problem, one-line fix, risk. A doc that seems to state the *intended* behavior is a possible bug: mark it report-only.

## 4. Approve

**Stop here. Wait for the user's go-ahead before step 5.** Keep the findings the user declines; step 7 lists them.

## 5. Fix

- Branch `health/<YYYY-MM-DD>` from HEAD; one commit per fix.
- Edit doc text only. A wrong value in a config file is report-only, even next to its comment.
- Text the program prints (`usage()`, a `__doc__` used as help, error text) is output: a test or caller may match it.

## 6. Verify

A fix that touched printed text: run the repo's test command (from its instruction file, Makefile or CI config) before and after. A new failure: `git revert` that commit and mark the finding "attempted, failed verification".

## 7. Deliver

Push the branch and open one PR. The body follows the toolkit's `templates/job-pr.md`. Inside `<details>`: the fixed findings in the step 3 format, reverted attempts, and "Known, not addressed" (declined and report-only findings).

## 8. Update state

Write the scanned SHA to the state file of step 1 after the PR is open (unattended: after the commits). A crashed run leaves the old SHA, so the next run scans again.

## Unattended: as a recurring job

The job prompt (`dev-recurring-jobs` catalogue entry `codebase-health`) is the approval. Run steps 1, 2, 3, 5, 6 and 8; skip 4 and 7.

- Step 3: the report goes to the job dir's `report.md` (template in the prompt), one line per finding, at most 25 lines.
- Step 5: commit on the job's branch, not a `health/` branch.
- Output `report` in the prompt: no commits.
- Done when `result`, `report.md` and (after a commit) `pr.md` are in the job dir. The runner pushes and opens or updates the one PR.
