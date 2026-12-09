# templates/

Canonical document templates. **Single source of truth** — every tool that
emits one of these files renders it from here rather than embedding its own
copy.

| File                 | Lives at        | Lifespan                        |
| -------------------- | --------------- | ------------------------------- |
| `HANDOFF.md`         | worktree root   | Short — one per worktree/branch, cleared when the task ends |
| `SPEC.md`            | worktree root   | Short — one per big work item; its last milestone deletes or rewrites it |
| `FEATURE.md`         | the queue's `features/<feature>.md` | Short — one per feature across repos; archived once its PRs merge |
| `PROJECT_STATUS.md`  | repo root       | Long  — one per repo            |
| `PROJECT_ROADMAP.md` | repo root       | Long  — one per repo; finished items removed, not archived |
| `skill-lint.conf.example` | `<repo>/.skill-lint.conf` | Config, not a document; copied per repo |
| `job-pr.md`          | a job's `pr.md` (PR title + body) | Short — one per unattended job run |
| `job-report.md`      | a job's `report.md` | Short — one per unattended job run; the morning report reads it |
| `VIBE_JOB.md`       | `<repo>/.vibe-jobs/<job>.md` | Long — one per repo × recurring job; opts the repo in |
| `queue-page.html`   | `~/.local/state/vibe/web/index.html` | Short — rewritten each queue runner pass |
| `queue-page.js`     | `~/.local/state/vibe/web/page.js` | Short — copied each queue runner pass; the page's only script (CSP) |
| `fonts/`           | `~/.local/state/vibe/web/fonts/` | Geist and Geist Mono (OFL, `fonts/LICENSE.txt`); copied when newer; the CSP blocks Google Fonts |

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
| `<job>`       | Recurring job name (`VIBE_JOB.md`, `job-report.md`) |
| `<feature>`   | Feature slug (`FEATURE.md` only) |
| `<context>` | What the work is about in plain words — the problem, the idea — before any detail (`job-pr.md`, `job-report.md`, `FEATURE.md`; the report's Context column) |
| `<title>`, `<changed>`, `<verify>`, `<risks>`, `<more>` | PR title; the three TL;DR lines under Context; the folded detail (`job-pr.md` only, filled by the job itself) |
| `<needs-you>`, `<findings>`, `<not-done>` | What needs a human; one line per finding; what the job left undone (`job-report.md` only, filled by the job itself) |
| `<tab>`, `<you>`, `<ext-link>`, `<help>`, `<status>`, `<actions>`, `<ext-style>`, `<jobs>`, `<recurring>`, `<ext-id>`, `<ext-tab>`, `<settings>`, `<blocks>` | Tab title; the Needs-you count; the extension tab's link (its card `title` line, a lamp with its `dot` line; empty with none); the Help ↗ link; the status line; Pause or Resume; the extension CSS (its card `style` lines); the Jobs sections; the Recurring tables; the extension tab's anchor id; the extension tab (its card `tab` lines); the Settings sections; a panel block per row (`queue-page.html` only) |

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
- `HANDOFF.md`, `PROJECT_STATUS.md` and `PROJECT_ROADMAP.md` are rules in
  `memory/GLOBAL.md`: an agent copies the template by hand.

## Consumers

- `skills/dev-add-roadmap-item` — renders `PROJECT_ROADMAP.md` when the repo lacks one, before adding an item to it
- `skills/dev-queue-stage/SKILL.md` — writes `SPEC.md` and `HANDOFF.md` for a big item
- `skills/dev-queue-stage/SKILL.md` — also appends `job-pr.md` and `job-report.md`
  to every job prompt; the job fills them in its job dir
- `bin/vibe job` — renders `VIBE_JOB.md` into a repo (`add`), and appends
  `job-pr.md` and `job-report.md` to every recurring job's prompt (`due`, `run`)

Each resolves this directory from its own location on disk, following
symlinks, so the templates are found whether the script is run from the repo
or through its installed symlink.
