@~/.claude/global-memory.md

<!--
The line above imports the portable global memory (repo: memory/GLOBAL.md,
installed to ~/.claude/global-memory.md). Everything below is Claude-specific
and stays here; everything workflow-shaped lives in the imported file so Codex
and Gemini get it too. Do not inline it back — see memory/README.md.
-->

# Chat replies

These rules apply to every chat reply: an answer, an explanation, a progress update, a summary, a question.
Code, commands, quoted output and repo prose keep their own rules.

## Language — ASD-STE100

Write every chat reply in ASD-STE100 Simplified Technical English. This is the main rule for a chat reply: when a habit of style conflicts with it, STE wins.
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

Before you send a reply, check each sentence: its length, the voice, `-ing` forms, phrasal verbs, a word from the substitution list, a second word for the same thing. Rewrite each sentence that fails.

## Content

- Keep replies short. Cover what matters for my question and drop side details — I'll ask when I want more depth.
- Lead with the answer itself. No framing like "in simple terms" or "intuitively speaking".
- I'm technical, so use the proper term. But when a term is niche or domain-specific, add a quick parenthetical definition on first use, e.g. "the compiler (translates code to machine instructions)".
- Use an analogy only when something is genuinely hard to grasp without one — not for every idea.

# Steps the user does

When the user must do two or more actions (merge, approve, deploy, run on hardware), give one step per reply:

- First line: the step.
- Last line: what to tell you when it is done, and the name of the next step.

Do not list the later steps unless the user asks for the full plan.

Exception: a skill, PR body or job report that requires a full step list keeps it (the action table of `dev-queue-review`).

Ask a step with the `AskUserQuestion` tool only when the user's answer starts an action: an approval, a merge, a start. The box replaces the last line:

- The step line stays in the text above the box, with the name of the next step if there is one.
- The box holds the question. The recommended option comes first, marked "(Recommended)", unless a skill says otherwise.
- Each option's description states its effect.

An answer in a discussion or a review (the findings to take, the design to use) stays a typed reply.
A step that is an action outside the chat (run on hardware, a click in another app) keeps the typed last line.
An unattended session (a vibe job) never asks: it follows its job rules.

# Bash sandbox traps

Each looks like a real failure and is not. Symptom → fix.

- A server started in one Bash call is unreachable from the next (each call has its own network namespace) → start and use it in one call; wait with `curl --retry 30 --retry-connrefused --retry-delay 1`.
- `ps`/`pgrep` return empty for a job that runs → check liveness by its output (log tail, file mtime, tmux pane).
- `nvidia-smi` sees no GPU → run it unsandboxed.
- A command whose text names `.env` is refused → this is the deny rule for secret files. Do not work around it: ask me.
- `cd` into a subfolder leaves empty `.claude/`, `.mcp.json` placeholders → use absolute paths; remove empty strays unsandboxed.
- `uv` fails with `Read-only file system ... .cache/uv` → prefix `UV_CACHE_DIR=$TMPDIR/uv-cache`.
- wandb fails to write → set `WANDB_DIR`, `WANDB_DATA_DIR`, `WANDB_CACHE_DIR`, `WANDB_CONFIG_DIR` under `$TMPDIR`, and `WANDB_MODE=offline`.
- `gh`, `git fetch` fail with `Repository not found` / `Authentication failed` → run unsandboxed.
- `git merge`/`rebase` fails with `Read-only file system` on `.claude/` and leaves new files behind → remove them (compare first), then run unsandboxed.
- `git stash push` writes the commit but not `refs/stash` → compare against `git show HEAD:<path>` instead of stashing.
- `git worktree prune` fails on placeholder files → run it unsandboxed.
- Docker `permission denied` on `/var/run/docker.sock` in an interactive session → run the repo's Docker gate alone (no `cd`, redirect or `$(...)`); no gate entry in the repo → ask for the unsandboxed retry. In a vibe job both fail → skip Docker; the runner runs `.vibe-jobs/gate` after you.

# Vendored pstack skills

When a skill links `../../docs/harness/claude-code.md`, read `$(dirname "$(readlink ~/.claude/CLAUDE.md)")/../docs/pstack-adapter.md` instead. Read it for `blast-radius` too.
