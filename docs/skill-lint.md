# skill-lint

`bin/skill-lint` is the mechanical half of the skill quality bar: every rule it
enforces is checkable by regex or length, with no reader's judgment. The
judgment half — does a description say *what and when*, does a body open with
its boundaries — is the [judgment checklist](#judgment-checklist) at the end
of this file.

It lives in `bin/` (not `claude/`) because `SKILL.md` is an open standard. The
installer symlinks it into `~/bin`, so it runs in every repo, against any
repo's local skills.

## Usage

```
skill-lint [--strict] <skills-dir>...
```

- A `<skills-dir>` is the *parent* of skill directories — each holds a
  `SKILL.md` at `<skills-dir>/<name>/SKILL.md`.
- The directory is required; there is no default.
- Directories whose name starts with `_` are skipped, matching the installer.
- `--strict` promotes warnings to errors.

Output is one finding per line, `<path>: error|warn: <message>`, then a summary.
Exit status is 1 if any error was found, 0 otherwise.

## What it checks

The rules are the **lint**-tagged rows of [`skill-quality.md`](skill-quality.md),
which is their single home — this doc does not restate them. Every finding cites
that row's ID (e.g. `[SQ4] name '…' must be lowercase…`), so a message points
straight back to the rationale.

In short: the frontmatter rows (SQ1–SQ6) are hard errors; the two description
heuristics (SQ7 short, SQ8 first-person) are warnings that `--strict` promotes.

The `description:` value is read from its single line; a YAML block scalar is
measured only by its first line, which is enough for the length heuristics.

## Where it runs

- **CI on this repo** runs `./bin/skill-lint skills/ --strict` in the `validate`
  job — the single source of truth for the mechanical rules, so CI duplicates
  nothing.
- **Any other repo** can run `skill-lint` directly once the toolkit is
  installed, against its own `.claude/skills`.

## Judgment checklist

The **judgment** rows of [`skill-quality.md`](skill-quality.md), as questions
to ask of each `SKILL.md`. Run `skill-lint` first; grade only what it cannot.
Skip skill directories that are symlinks out of the repo (installed skills).
One finding per line: `<skill>/SKILL.md — [SQxx] <problem + fix in a clause>`.

| ID | Ask |
| -- | --- |
| SQ8 | Third-person catalog entry, beyond the `I `/`You `/`We ` openings lint catches? |
| SQ9 | Says *what* and *when*, strongest trigger first? |
| SQ10–SQ12 | Opens with boundaries, numbers its phases, bolds approval gates, defines "done"? |
| SQ13 | Side effects → `disable-model-invocation: true`, or a recorded exception? |
| SQ15 | Bundled scripts resolve their own path, never trust `$PWD`? |
| SQ16 | Emitted documents rendered from `templates/`? |
| SQ17 | Shared workflow in `SKILL.md`, ecosystem parts in `references/`, siblings at parity? |
| SQ18 | No machine, hostname or personal workflow named? |
| SQ19 | Repo prose it writes follows "Write for scanning" in `memory/GLOBAL.md`? |
