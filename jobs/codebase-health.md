---
schedule: weekly
day: sat
output: pr
model: sonnet
timeout: 2h
---

Run the `dev-codebase-health` skill (`skills/dev-codebase-health/SKILL.md` in the
toolkit, installed as a user skill): follow its section "Unattended: as a
recurring job". Scope: the whole repo.

Findings: documentation that disagrees with the code (docstrings, usage
text, README, instruction file, status files, config comments).

May become a commit: a doc fix that makes the doc match the code, never the
code.
