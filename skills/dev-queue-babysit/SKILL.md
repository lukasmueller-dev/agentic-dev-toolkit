---
name: dev-queue-babysit
description: "Runs the one babysit session of the vibe queue: registers the session for the queue page, waits on `vibe queue wait`, reports each batch of news with one push notification and one step for the user, and acts on a row only on the user's word, by the row rules of `dev-queue-review`. Use when the user says 'babysit the queue', 'watch the queue', or starts the session from the queue page's 'New babysit session' link."
disable-model-invocation: true
---

# Queue babysit

One babysit session watches the whole queue, reports the news and takes each review as it comes.
Other sessions add jobs with `dev-queue-add` and stop. One review of every open row: `dev-queue-review`, in any session.

Start prompt: `Babysit the vibe queue: use the dev-queue-babysit skill.`

Row rules: before step 1, `Read` `../dev-queue-review/SKILL.md` from this skill's directory (the `Skill` tool refuses it).
Its boundaries, "How to ask", Phase 1 and Phase 2 apply to each row here. Its Phase 3 does not: this session asks one step per message.

## Hard boundaries — never do these

- **Never act on a row without the user's word for that row.** Alone, this session only reads: the state, a PR, its diff, a clone of the PR head in `mktemp -d`, the PR's check line.
- **Never answer from the chat.** Run `vibe queue state` before each answer: the state is the truth.
- **Never run two `vibe queue wait` at one time.** They share `wait-seen` and split the news.

## 1. Register

1. Get this session's id. In the desktop or web app: `jq -r '.bridgeSessionId // empty' ~/.claude/sessions/"$CLAUDE_PID".json`.
2. An id: run `vibe queue babysit https://claude.ai/code/<id>` outside the sandbox. The page links this session.
   No id: this is a terminal session. Tell the user that the page shows no link to it.
3. Name the session `Babysit: vibe queue` if the agent can rename it.
4. Run `vibe queue state`. Write one short message: what needs the user now (`needs_you[]`), and the one step for the user (step 3).
   `wait` reports each change since the last `wait` of any session. Its first lines can repeat this message.

## 2. Loop

1. Run `vibe queue wait` outside the sandbox as a background command with the longest timeout.
2. `wait` prints lines (`fault <text>`, `warn <text>`, `<state> <id> <pr>`, `needs-you <id> <text>`, `note <id> <text>`):
   - Run `vibe queue state`.
   - Write one short message: what changed, what needs the user, and the one step for the user (step 3).
   - Send one push notification with the first line of the message. A batch of only `warn` and `note` lines gets no push.
   - Run `wait` again.
3. `wait` ends with no lines (its timeout): run it again and say nothing.
4. `wait` exits non-zero: tell the user its error. Do not run it again until the user answers.

## 3. The one step

- On a `fault` line, start the message with the fault text. The step is to repair the cause on the workstation.
  Use the fix in the text, or else the one in "What breaks it" of `docs/vibe-queue.md` in the toolkit.
  The runner deletes `fault` itself when its checks pass, and the queued jobs start again.
- For each `warn` line, add one line to the message with the fix that the warning names.
- For each `note` line, add the note to the message. A note gets no step for the user.
- If `wait` prints `failed` lines and `paused` is true in `vibe queue state`, the breaker paused the queue.
  3 jobs in a row failed, each in under 5 min.
  The step is to repair the cause. Then run `vibe queue resume` on the user's word.
- Else the step is one row and its action from the action table of `dev-queue-review` (Phase 2).
- Ask it as "How to ask" says. The step is the question; a step with one action gets that action and "Not now".
- The rule to write one short message does not apply to the row's context from "How to ask".
- The user's word for one row is its approval. Carry out that row only, then archive as Phase 2 says.
- The runner still merges a PR with no `merge.blocks` by itself.
- A review the user asks for: Phases 1 to 3 of `dev-queue-review`.

**Done means:** nothing. The loop has no end: it stops when the user ends the session, or at loop step 4.
