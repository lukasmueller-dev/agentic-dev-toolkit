---
schedule: weekly
day: sat
output: report
model: sonnet
---

The vendored skills of a repo with `plugins.lock`.

- `PLUG_REPO_ROOT=$PWD PLUG_CACHE_DIR="$TMPDIR/plug" plug verify`.
- For each `source` pin in `plugins.lock`: the commits on the upstream default branch newer than the pin (`git ls-remote`, a shallow fetch into `$TMPDIR`). Count only the commits that touch a vendored skill's path.

Findings: a red `plug verify` with its last line; a vendored skill with newer upstream commits (count + first subject).

May become a commit: nothing. This job is report-only.
