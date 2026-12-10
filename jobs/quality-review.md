---
schedule: weekly
day: sat
output: report
model: opus
---

A structure review of last week's merges.

- `Read` `~/.claude/skills/thermo-nuclear-code-quality-review/SKILL.md` and apply it. Its names map by the toolkit's `docs/pstack-adapter.md` (`$(dirname "$(readlink ~/.claude/CLAUDE.md)")/../docs/pstack-adapter.md`).
- Scope: the commits merged to the default branch in the last 7 days (`git log --first-parent --since='7 days ago' origin/<default>`), and the whole files they touch.
- No commit in the range: no finding.

Findings: worst first, one line each: `file:line`, the problem, the cut. Few, each with high conviction. A correctness bug is out of scope.

May become a commit: nothing. This job is report-only; the plain code fixes go to `fix-draft.md`.
