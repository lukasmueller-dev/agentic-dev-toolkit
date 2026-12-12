---
name: dev-codebase-health
description: Finds documentation that has drifted out of sync with the code (docstrings, usage text, README, CLAUDE.md, status files, config comments), fixes the doc text to match the code as one PR, and asks only about a finding that a doc edit cannot settle. Use when the user asks for a health check, a docs check, whether the README, docs or comments are still accurate, or for stale docs. For duplication, complexity and structure, the user runs `thermo-nuclear-code-quality-review` and names the whole repo as its scope.
disable-model-invocation: true
argument-hint: "[<path>]"
---

# Codebase health: docs drift

The start of the skill is the approval for every `fix` finding. The skill asks only about the `ask` findings.

## Hard boundaries — never do these

- **Never change code or a config value.** A doc fix makes the doc match the code, never the reverse.
- **Never fix an `ask` finding (step 2) before the user answers it.**
- **Never run a command to check a doc unless it is read-only** (`--help`, `--dry-run`, a listing). Else read the code.

Duplication, complexity and structure are out of scope. Point the user to `thermo-nuclear-code-quality-review` with the whole repo as its scope: it reviews only the branch's changes by default.

## 1. Resolve scope

- Scope: the path in `$ARGUMENTS`; default the whole repo.
- Targets, user run: every file in scope.
- Targets, unattended run: the files in scope changed in the last 7 days (`git log --since='7 days ago' --name-only --pretty=format: -- <scope>`; skip deleted files).
- Check every doc surface in a target (docstrings, comments, usage text) and every doc that names a target or its flags, keys or commands.

## 2. Scan

Check every doc surface against the code it describes.

| Doc surface | Check against |
| --- | --- |
| Docstrings, doc comments | signature, parameter names, return type, raised errors, exit codes |
| `usage()` / `--help` / argparse text | the flags the parser really accepts |
| README, setup and usage docs | manifest (`pyproject.toml`, `package.json`), real scripts, paths, requirements |
| Instruction file (`CLAUDE.md`, `AGENTS.md`), `docs/` | repo layout, commands, and whether a "planned" or "to do" item is already built |
| Status files | the code: a fact (rate, name, branch) that no longer holds |
| Config comments, example configs, `.env.example` | the keys and paths the code reads |
| Code comments | what the code below them does now |

Shell scripts often have no extension: list them with `shfmt -f <scope>`.

Sort each finding:

- `fix`: the doc is wrong and the code is right.
- `ask`: the doc seems to state the *intended* behavior (a possible code bug), or a config file holds a wrong value.

## 3. Fix

- No `fix` finding: no branch and no PR. Go to step 5.
- Branch `health/<YYYY-MM-DD>` from HEAD; one commit per `fix` finding.
- Text the program prints (`usage()`, a `__doc__` used as help, error text) is output: a test or caller may match it.

## 4. Verify

A fix that touched printed text: run the repo's test command (from its instruction file, Makefile or CI config) before and after. A new failure: `git revert` that commit; the finding becomes `ask`.

## 5. Deliver

Push the branch and open one PR. The body follows the toolkit's `templates/job-pr.md`. Inside `<details>`, the finding list: grouped by file, one line per finding.

```
## path/to/file.py
- fixed: docstring of train() says it returns dict; it returns TrainResult.
- ask: README says --resume starts a new run; the code continues the last one.
```

Chat: the PR link, then each `ask` finding as one question: location, what the doc says, what the code does.

- The answer "the doc is wrong": fix it as one more commit on the PR.
- A code bug stays with the user. Change no code.

**Done means:** the PR is open (or there is no `fix` finding) and each `ask` finding is asked. Stop there.

## Unattended: as a recurring job

The job prompt (catalogue entry `jobs/codebase-health.md`) starts the skill. Run steps 1 to 4; skip step 5.
The prompt's rules win over this skill. Its "Before you exit" list names the files to write.

- Step 3: commit on the job's branch, not a `health/` branch.
- `pr.md`: the finding list of step 5 inside `<details>`.
- Each `ask` finding: one `needs-you` line. A possible code bug ends with the one option `[fix doc]`. A config value gets the one option `[skip]` (`choose` only records it for a report job), so it still needs the user.
