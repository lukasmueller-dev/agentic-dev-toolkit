import type { Job, State } from "@/api";

// A queue state for the tests: times around NOW (2026-12-09 15:00 local).
export const NOW = new Date(2026, 11, 9, 15, 0, 0).getTime() / 1000;

const CMD: Record<string, string> = { agent: "opus · high", code: "/code-review high (sonnet)", gate: "bats tests/ && shfmt -d -i 2 -ci . && cd web && npm ci && npm test && npm run build", pr: "gh pr create --draft" };
const step = (name: string, state: Job["steps"][0]["state"], dir: string | null, text = "") => ({ name, state, text, dir, cmd: CMD[name] ?? "", role: name === "code" ? ("fix" as const) : null });
const job = (j: Partial<Job> & Pick<Job, "id" | "state" | "title">): Job => ({
  repo: "/home/me/github/toolkit",
  branch: j.id.replace(/^\d{8}-\d{6}-toolkit-/, ""),
  context: "",
  source: null,
  pr: null,
  steps: [],
  group: null,
  kind: null,
  started_at: null,
  ended_at: null,
  merged_at: null,
  archived: false,
  merge: { mode: "auto", blocks: [], order: null, conflicts: [] },
  wait: null,
  waits_for: null,
  ...j,
});

export const STATE: State = {
  paused: false,
  limit: null,
  machines: [{ name: "desk", busy: 1 }],
  needs_you: [
    { kind: "line", id: "20261209-100000-toolkit-queue-ui:2", text: "Keep the old page one more week?", options: ["yes", "no"] },
    { kind: "failed", id: "20261209-110000-toolkit-lint", text: "Checks failed (exit 1)", options: [] },
    { kind: "merge", id: "20261208-090000-thesis-intro", text: "PR #31 waits: manual", options: [] },
  ],
  notes: [{ id: "20261209-100000-toolkit-queue-ui:1", text: "The old page stays at /old." }],
  groups: [],
  jobs: [
    job({
      id: "20261209-100000-toolkit-queue-ui",
      state: "done",
      title: "agent(queue-ui): React queue page",
      pr: "https://github.com/me/toolkit/pull/250",
      started_at: NOW - 4 * 3600,
      ended_at: NOW - 3600,
      steps: [step("agent", "done", "20261209-100000-toolkit-queue-ui"), step("code", "done", "20261209-100000-toolkit-queue-ui-review1", "2 findings → 2 fixed"), step("gate", "done", "20261209-100000-toolkit-queue-ui-review1"), step("pr", "done", "20261209-100000-toolkit-queue-ui-review1", "https://github.com/me/toolkit/pull/250")],
      merge: { mode: "auto", blocks: ["line"], order: 1, conflicts: [] },
    }),
    job({
      id: "20261209-110000-toolkit-lint",
      state: "done",
      title: "fix(lint): shellcheck the hooks",
      pr: "https://github.com/me/toolkit/pull/251",
      started_at: NOW - 2 * 3600,
      ended_at: NOW - 1800,
      steps: [step("agent", "done", "20261209-110000-toolkit-lint"), step("gate", "failed", "20261209-110000-toolkit-lint", "exit 1"), step("pr", "done", "20261209-110000-toolkit-lint")],
      merge: { mode: "auto", blocks: ["checks"], order: 2, conflicts: [] },
    }),
    job({ id: "20261209-140000-toolkit-docs", state: "running", title: "docs: trim the README", started_at: NOW - 600, steps: [step("agent", "running", "20261209-140000-toolkit-docs"), step("gate", "todo", null), step("pr", "todo", null)] }),
    job({ id: "20261209-141000-toolkit-hooks", state: "queued", title: "hooks: one more guard", waits_for: "slot" }),
    job({ id: "20261209-142000-toolkit-ideas", state: "staged", title: "staged: ideas pass" }),
    job({
      id: "20261209-080000-toolkit-old",
      state: "merged",
      title: "feat(vibe): state JSON",
      pr: "https://github.com/me/toolkit/pull/249",
      ended_at: NOW - 6 * 3600,
      merged_at: NOW - 2 * 3600,
    }),
    job({
      id: "20261208-090000-thesis-intro",
      repo: "/home/me/github/thesis",
      branch: "intro",
      state: "done",
      title: "Rewrite the intro",
      pr: "https://github.com/me/thesis/pull/31",
      ended_at: NOW - 26 * 3600,
      merge: { mode: "manual", blocks: ["manual"], order: 1, conflicts: [] },
    }),
    job({
      id: "20261209-120000-lab-sweep",
      repo: "/home/me/github/lab",
      branch: "sweep",
      state: "failed",
      title: "Sweep the learning rate",
      ended_at: NOW - 1200,
    }),
    job({ id: "20261209-130000-lab-train", repo: "/home/me/github/lab", branch: "train", state: "running", title: "Train the small model", started_at: NOW - 900 }),
    job({ id: "20261201-090000-toolkit-stale", state: "done", title: "chore: archived by hand", ended_at: NOW - 5 * 86400, archived: true }),
  ],
  recurring: [
    { repo: "/home/me/github/toolkit", job: "codebase-health", schedule: "weekly", day: "sat", output: "pr", last_run: "2026-12-05", next_run: "2026-12-12", state: "not due" },
    { repo: "/home/me/github/thesis", job: "proofread", schedule: "daily", day: null, output: "report", last_run: null, next_run: "2026-12-10", state: "due" },
  ],
  babysit: { url: "https://claude.ai/code/session_01abc", state: "idle" },
};

export const PR_BODY = `**Changed:** The queue page is a React page.
**Why:** A calm page shows only decisions.
**Trust:** gate passed · 1 review round · merges after your answer

<details>
<summary>Details</summary>

- \`web/\` builds into the page folder.

</details>
`;

// The Config and prompt window's three files.
export const JOB_FILE = `repo=/home/me/github/toolkit
branch=docs-trim-readme
model=opus
effort=high
after=code unslop
check=test "$(wc -l <README.md)" -lt 120
`;

export const SPEC_MD = `# Spec — toolkit / docs-trim-readme

## Milestones

- [x] 1. Cut the history
- [ ] 2. Cut the rationale
`;

export const PROMPT_MD = `# Agent job: docs: trim the README

You run unattended. Nobody reads a question until a human reviews the result.

## Task

Rewrite the README from its facts.
`;
