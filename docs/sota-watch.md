# SOTA digest

On demand, this repo surveys the state of the art in agentic development and
writes `docs/sota/<YYYY-Www>.md`: what moved, plus zero to three
recommendations, each a task + done-when. Repo-local: the skill lives in
`.claude/skills/sota-digest/`, so `install.sh` never installs it elsewhere.

## Run it

```text
/sota-digest          # in a session at this repo's root
```

- Writes only the digest file; never edits the status.
- The weekly `sota-digest` job (`docs/vibe-jobs.md`) commits it on
  `jobs/sota-digest` for a draft PR.
- An existing digest for the week is resumed, not overwritten.
- On demand: review the file, then commit it.

## Accept or reject a recommendation

- Accept: stage it as a queue job (`dev-queue-stage`).
- Reject: record why in the commit or PR; the next run reads recent digests and
  `PROJECT_STATUS.md` decisions, so a recorded rejection stays rejected.

## Tune it

| Change | File |
| --- | --- |
| Sources and search angles | `.claude/skills/sota-digest/references/sources.md` |
| Recommendation bar, digest structure | `.claude/skills/sota-digest/SKILL.md` |

## What breaks it

- The skill still reads `PROJECT_ROADMAP.md` and names `dev-add-roadmap-item` → edit `.claude/skills/sota-digest/SKILL.md` in a session; the job sandbox denies that path. The weekly job's prompt overrides both.
