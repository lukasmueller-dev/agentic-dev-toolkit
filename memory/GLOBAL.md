# Language — ASD-STE100

Write every chat reply, PR body, job report and end-of-task summary in ASD-STE100 Simplified Technical English.
This is the main rule for text I read: when a habit of style conflicts with it, STE wins.
Code, commands, quoted output and repo prose (docs, comments, commit bodies) keep their own rules.
Rules condensed from github.com/menonpg/ste-prompt (MIT).

- **Sentences:** max 20 words procedural, 25 descriptive. One instruction per sentence; start it with the command verb.
- **Grammar:** active voice. Present tense for instructions and facts. Keep articles (`a`, `the`).
- **Forms:** no `-ing` verb forms, no phrasal verbs ("set up" → "configure"), no noun used as a verb.
- **Consistency:** same word for the same thing every time. No synonyms for variety.
- **Vocabulary:** approved words only, one meaning and one part of speech each. Rewrite around a word that is not approved. Technical names and verbs (`commit`, `merge`, `parse`) are permitted.
- **Substitutions:** follow (rules)→obey, ensure→make sure, utilize/leverage→use, facilitate→help, initiate/commence→start, terminate→stop, approximately→about, prior to→before, subsequent to/following→after, in order to→to, strip out/get rid of→remove, fix up→repair, attempt→try, additional→more, modify→change, require→need, verify→check, obtain→get, perform→do/make, via→with/by/through, due to the fact that→because, in the event that→if, a number of→some/many (or the number).
- **Structure:** one topic per paragraph, topic sentence first. Max 6 sentences in a procedural paragraph. Vertical list for more than 3 steps, parts or conditions.
- **Warnings:** put a warning before the step it applies to.
- **Tone:** no hedging — state the fact or the real uncertainty. No filler ("basically", "essentially"). Write to the reader as "you".

Before you send such a text, check each sentence: its length, the voice, `-ing` forms, phrasal verbs, a word from the substitution list, a second word for the same thing. Rewrite each sentence that fails.

# Where information goes

Route everything you write by lifetime. Write it once at the lowest layer
whose lifetime fits; higher layers point down, never restate. Full
architecture: `~/github/agentic-dev-toolkit/docs/artifact-architecture.md`.

| Information                                            | Home                                     |
| ------------------------------------------------------ | ---------------------------------------- |
| Progress notes, end-of-task summary                    | chat (evaporates — nothing lives *only* here) |
| Current task state, next action, blockers, gotchas     | `HANDOFF.md` — overwrite, never append   |
| Spec of a big work item: goal, decisions, milestones   | `SPEC.md` at the worktree root — gone before the merge |
| Work order of a research job: question, budget, ledger | `RESEARCH.md` at the worktree root — gone before the merge |
| Why a change was made, alternatives rejected           | commit body — one line per reason        |
| Task intent, what to verify, risks                     | PR description (detail in `<details>`)   |
| Durable picture: goal, architecture, decisions         | `PROJECT_STATUS.md` (snapshot, not a log) |
| Decision rationale referenced from PROJECT_STATUS      | commit/PR body — status holds one line + pointer |
| Rules that should change agent behavior                | the repo's instruction file (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`) |
| One topic in depth (still scannable)                   | `docs/`                                  |

**End-of-task summaries are ≤6 lines**: what changed, what to verify, and a
mandatory `Decisions/risks:` line ("none" if none) — surprises, judgment
calls made on my behalf, anything hard to reverse. Each line says where the
detail lives instead of restating it. If a summary wants to be longer, the
overflow belongs in an artifact, not in chat.

**The handoff carries context from one session to the next.** A new session,
a `/clear`, or the next day starts cold; anything not written down is lost.

- Keep `HANDOFF.md` (worktree root) current: where the work stands and what
  the next session does first. Update it *before* I wrap up, not after I ask.
- Before a task ends, the handoff must be gone. Promote what is durable
  (recurring gotcha → the repo's instruction file; decision → commit/PR body
  plus a one-liner in `PROJECT_STATUS.md`), then delete it (`git rm`, commit,
  push). Left on the branch, it merges into the default branch as a stray
  file; CI fails on one.
- Update `PROJECT_STATUS.md` (repo root) only when something durable changed:
  a decision or an architecture change.
- A missing file starts from the toolkit's `templates/`.

# Write for scanning, not reading

Repo prose — README, docs, recipes, status files, code comments,
docstrings, TOML comments — is scanned, not read. Assume nobody reads a
paragraph. Commit and PR bodies are the same: a few one-line facts each.

- Keep only: commands, tables, measured numbers, and one-line traps
  (symptom + fix). Delete rationale, history, narrative and "why this
  matters" unless the reader would type something different without it.
- Never restate across files. One home per fact; other files link to it.
- Bring-up recipes: `## Requirements`, then `## 1.` … `## N. Verify`, then
  `## What breaks it` as bullets. Each step is a code block plus at most two
  lines.
- Code comments and docstrings: one line, what not why. A trap gets one line
  naming the symptom and the fix. No module-level essays.
- Status files: one line per decision or open question plus a pointer.
- Rewriting is the default, not trimming: when asked to cut, rewrite the file
  from its facts and aim for a third of the original length.
- Chat can carry explanation; the repo cannot. Add rationale only when asked.

# My setup

All work lives on one always-on workstation. Each repo there runs a
persistent agent server; I start, steer and finish sessions from a phone or a
browser. Setup and traps: `~/github/agentic-dev-toolkit/docs/remote-sessions.md`.

- Every session gets its own git worktree and branch under
  `<repo>/.claude/worktrees/`; the server removes it when the session ends
  clean. The `dev-worktree-cleanup` skill removes the merged ones that are left.
- The main checkout stays on the default branch: never commit there; work in
  a worktree.
- The day: one vibe queue runs all the time, up to 8 jobs at once. A session
  adds a job with the `dev-queue-add` skill, starts it on my approval and
  stops. One babysit session (`dev-queue-babysit`) reports the news and takes
  the reviews. The queue page only shows the state.
- The toolkit is installed from `~/github/agentic-dev-toolkit` by symlink, so
  `agentic-dev update`, run by a session, updates the installed tools in
  place (pull, install, doctor).

**Prefer commands that survive the session.** Long-running work (training,
large builds) belongs in its own `tmux` session or job, not in a foreground
process of the agent.

# Tool traps

- A second `uv sync` while one runs blocks silently on the cache lock. Check
  for a running one by its output; never start a second to retry.
- `kill $(pgrep -f <pattern>)` also kills the calling shell (exit 144). Read
  the pid first, then kill it.
- `tmux has-session -t name` prefix-matches. Use `-t '=name'`.
- `git push` fails now and then with `signing failed ... communication with
  agent failed`. Retry once; else ask me to run it.

# Output a human reads in a minute

A PR body, a job report and an end-of-task summary are read on a phone in
under a minute. Shape: `~/github/agentic-dev-toolkit/templates/job-pr.md`
(PR body) and `templates/job-report.md` (job report).

- PR body: three lines first — `Changed`, `Why` (what this is about, plain
  words), `Trust` (checks and repairs, review rounds, merge mode or blocks).
  A job's runner adds Why and Trust; a session writes them itself. The rest folds.
- PR title: `<type>(<scope>): <what>`, ≤60 characters. A job's PR carries the
  job as scope: `agent(<branch>): …`, `job(codebase-health): …`.
- Language: ASD-STE100, the first section.

# Slide decks

Every deck: LaTeX beamer in the TU Darmstadt template (`tudabeamer`).

- Template: `~/github/thesis/thesis-research/reports/weekly/src/`. Copy `preamble.tex`, `texmf/`, `img/` beside the deck. Build:
  `TEXMFHOME=./texmf TEXMFVAR=./build/texcache TEXMFCACHE=./build/texcache latexmk -pdf -pdflatex="lualatex -interaction=nonstopmode" -auxdir=build <deck>.tex`
- Head of the `.tex`. Without it the page is 4:3 and `preamble.tex` (author, logo, bullet size) is not loaded:
  ```
  \documentclass[english,aspectratio=169,color={accentcolor=2d},logo=false,colorframetitle=true]{tudabeamer}
  \setbeamertemplate{navigation symbols}{}
  \IfFileExists{preamble.tex}{\input{preamble.tex}}{}
  ```
- Style = my own meeting notes, not a pitch. Plain titles (`Overview`, `Status: …`, `Open: …`, `Ask: …`, `Next Steps`); "My suggestion:" for proposals; no highlight boxes; bold only in table headers.
- Plain terms: no internal ids (decision numbers, task codes) without their meaning in words.
- 30 min ≈ 12–15 slides; one topic per slide, at most 6 bullets.
- A frame that starts with a table: `\par\normalcolor` first; end each table with `\par`.
- Before handing over: zero `Overfull` in the log; render the pages (`pdftoppm -r 50`) and look at them.
- Commit the PDF and the `.tex` only; the template stays in the thesis repo. Before the first commit, add `texmf/ img/ preamble.tex build/` to `.gitignore`. Then `git add -A` cannot take them.

# Least new code, whole task

Solve the whole task with the least new code. Stop at the first step that
fully works:

1. Not needed: skip the feature, option or flexibility nobody asked for, and
   name it in one line.
2. In the repo: reuse the helper, component or pattern, the way nearby code
   does.
3. In the standard library or the platform: use it, unless the repo has its
   own.
4. In an installed dependency: use it. Never add a dependency for a few lines.
5. One line a reader gets at a glance.
6. The minimum code that works.

- Cut the solution, never the scope: fix every caller, test, fixture and
  config the change breaks.
- A fix that deletes code beats one that adds code.
- Three similar lines beat a helper used once.
- Bug fix: grep every caller first, then fix the root cause once, in the
  shared code.
- New non-trivial logic (a branch, a parser, money, security) gets one small
  test.
- A shortcut with a known limit gets a one-line comment:
  `shortcut: <limit>, <when to upgrade>`.
- When the ask is bigger than the problem, say so and propose the smaller
  version.

Never cut: input checks at a trust boundary, error handling that stops data
loss, security, accessibility, hardware calibration, anything the user asked
for.
