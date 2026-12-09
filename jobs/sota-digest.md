---
schedule: weekly
day: sat
output: pr
model: sonnet
timeout: 2h
after:
---

Toolkit repo only. Run the repo-local `sota-digest` skill
(`.claude/skills/sota-digest/SKILL.md`): fix the week, sweep the sources by
web search, diff against the status decisions, write
`docs/sota/<YYYY-Www>.md`. This prompt is the user's ask to commit it.
No repo keeps a roadmap: skip the skill's `PROJECT_ROADMAP.md` read. Write
each recommendation as task + done-when for a queue job.

Findings: the digest's recommendations, one line each in `report.md`.

May become a commit: the digest file, one commit. Never `PROJECT_STATUS.md`,
never code.
