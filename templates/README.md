# templates/

Canonical document templates. **Single source of truth** — every tool that
emits one of these files renders it from here rather than embedding its own
copy.

| File                 | Lives at        | Lifespan                        |
| -------------------- | --------------- | ------------------------------- |
| `HANDOFF.md`         | worktree root   | Short — one per worktree/branch, cleared when the task ends |
| `SPEC.md`            | worktree root   | Short — one per big work item; its last milestone deletes or rewrites it |
| `PROJECT_STATUS.md`  | repo root       | Long  — one per repo            |
| `job-pr.md`          | a job's `pr.md` (PR title + body) | Short — one per unattended job run |
| `job-report.md`      | a job's `report.md` | Short — one per recurring job run with `output=report` |
| `job-fix.md`         | a report job's `fix-draft.md` | Short — the draft of one fix job; `vibe queue choose … fix` queues it |

How the documents divide information between them — and why the handoff must
end a task empty — is `docs/artifact-architecture.md`. The templates encode
that contract structurally: `HANDOFF.md` keeps every placeholder on a single
`_italic_` line so tooling can tell scaffolding from content by filtering
lines.

## Placeholder contract

Templates are plain Markdown containing angle-bracket tokens. A renderer
substitutes every occurrence; unknown tokens are left alone so a partial
render still produces a readable file.

| Token         | Substituted with                                    |
| ------------- | --------------------------------------------------- |
| `<repo>`      | Repository name                                      |
| `<branch>`    | Current branch                                       |
| `<worktree>`  | Absolute path to the worktree root                   |
| `<date>`      | Render date — `YYYY-MM-DD` |
| `<machine>`   | Hostname of the machine that rendered it |
| `<commit>`    | The revision the document describes, short SHA, suffixed `-dirty` when the tree had uncommitted changes (the research repo's seed scripts) |
| `<job>`       | Recurring job name (`job-report.md`) |
| `<title>`, `<changed>`, `<more>` | PR title; the Changed line (the runner adds Why and Trust under it); the folded detail (`job-pr.md`; `<changed>` is also the Done line of `job-report.md`; filled by the job itself) |
| `<findings>`, `<not-done>` | One line per finding; what the job left undone (`job-report.md` only, filled by the job itself) |
| `<done-when>`, `<task>` | The fix job's done-when; its task, one plain code fix per line, worst first (`job-fix.md`; `<title>` is the fix job's title; filled by the report job) |

An unrendered template is itself valid, readable Markdown. That is deliberate:
an agent with no access to the scripts can copy one by hand and fill the
tokens in.

## Rules

- **Stay tool-neutral.** No template may name a specific CLI, machine,
  hostname, or agent. `HANDOFF.md` is written for "the next session", not for a
  particular tool — anything else re-couples the document to one workflow and
  starts the drift over.
- **Add a token, document it here.** The table above is the contract that
  `skills/_lib/lib.sh` implements.
- **Consumers never overwrite.** Every renderer below skips a file that
  already exists; updating is an edit, not a regeneration.
- `HANDOFF.md` and `PROJECT_STATUS.md` are rules in
  `memory/GLOBAL.md`: an agent copies the template by hand.

## Consumers

- `skills/dev-queue-add/SKILL.md` — writes `SPEC.md` and `HANDOFF.md` for a big item
- `skills/dev-queue-add/SKILL.md` — also appends `job-pr.md` to every job
  prompt; the job fills it in its job dir
- `bin/vibe job` — appends `job-pr.md` and `job-report.md` to every recurring
  job's prompt (`due`, `run`)

Each resolves this directory from its own location on disk, following
symlinks, so the templates are found whether the script is run from the repo
or through its installed symlink.
