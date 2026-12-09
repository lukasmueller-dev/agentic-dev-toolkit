import type { Job, JobState, Need, NeedKind, State } from "@/api";

export const NEED_LABEL: Record<NeedKind, string> = { line: "Question", failed: "Failed", merge: "Waits for a merge", conflict: "Conflict" };

const FAILED: JobState[] = ["failed", "skipped"]; // blocked: a question, counted under new questions
const GONE: JobState[] = ["merged", "closed"];

export const repoName = (repo: string) => repo.replace(/\/+$/, "").split("/").pop() ?? repo;

/** The id without its time and repo: 20261209-155001-toolkit-queue-ui → queue-ui. */
export function shortId(job: Pick<Job, "id" | "repo">) {
  const id = job.id.replace(/^\d{8}-\d{6}-/, "");
  const prefix = `${repoName(job.repo)}-`;
  return id.startsWith(prefix) ? id.slice(prefix.length) : id;
}

export const prNumber = (pr: string | null) => (pr?.startsWith("http") ? pr.replace(/\/+$/, "").split("/").pop() ?? null : null);

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The job a needs-you id names: `<dir>[:<line>]`, the dir a job or one of its steps. */
export function jobOf(state: State, id: string): Job | undefined {
  const dir = id.split(":")[0];
  return state.jobs.find((j) => j.id === dir || j.steps.some((s) => s.dir === dir));
}

export type NeedRow = { need: Need; label: string; job: Job | undefined; where: string; line: string | null };

export function needRows(state: State): NeedRow[] {
  return state.needs_you.map((need) => {
    const job = jobOf(state, need.id);
    return {
      need,
      label: NEED_LABEL[need.kind],
      job,
      where: job ? `${repoName(job.repo)} / ${job.branch}` : need.id,
      line: need.kind === "line" ? (need.id.split(":")[1] ?? null) : null,
    };
  });
}

export function needsHeading(n: number) {
  if (n === 0) return "Nothing needs you";
  return n === 1 ? "1 thing needs you" : `${n} things need you`;
}

const startOfDay = (now: number) => {
  const d = new Date(now * 1000);
  d.setHours(0, 0, 0, 0);
  return d.getTime() / 1000;
};

/** The 3 summary lines: jobs that run and wait; PRs merged and jobs failed today; the next recurring run. */
export function summary(state: State, now: number): string[] {
  const run = state.jobs.filter((j) => j.state === "running" || j.state === "gpu").length;
  const wait = state.jobs.filter((j) => j.state === "queued" || j.state === "staged").length;
  const today = startOfDay(now);
  const merged = state.jobs.filter((j) => (j.merged_at ?? 0) >= today).length;
  const failed = state.jobs.filter((j) => FAILED.includes(j.state) && (j.ended_at ?? 0) >= today).length;
  const next = state.recurring
    .filter((r) => r.next_run && r.state !== "invalid")
    .sort((a, b) => (a.next_run! < b.next_run! ? -1 : a.next_run! > b.next_run! ? 1 : 0))[0];
  return [
    `${plural(run, "job runs", "jobs run")} · ${wait} ${wait === 1 ? "waits" : "wait"}`,
    `${plural(merged, "PR", "PRs")} merged today · ${plural(failed, "job", "jobs")} failed today`,
    next ? `Next recurring run: ${next.job} (${repoName(next.repo)}) on ${next.next_run}` : "No recurring job",
  ];
}

export type Since = { merged: Job[]; failed: Job[]; newLines: number };

/** What changed after LAST (epoch s; null: no visit before, so all of the state counts). */
export function since(state: State, last: number | null): Since {
  const after = (t: number | null) => t !== null && t > (last ?? 0);
  return {
    merged: state.jobs.filter((j) => after(j.merged_at)),
    failed: state.jobs.filter((j) => FAILED.includes(j.state) && after(j.ended_at)),
    newLines: state.needs_you.filter((n) => {
      const j = n.kind === "line" ? jobOf(state, n.id) : undefined;
      return j !== undefined && after(j.ended_at ?? j.started_at);
    }).length,
  };
}

export type Tone = "fail" | "run" | "pass" | "muted";

export function stateWord(s: JobState): { word: string; tone: Tone } {
  switch (s) {
    case "running":
      return { word: "Running", tone: "run" };
    case "gpu":
      return { word: "On the GPU", tone: "run" };
    case "done":
      return { word: "Done", tone: "pass" };
    case "blocked":
      return { word: "Has a question", tone: "fail" };
    case "failed":
      return { word: "Failed", tone: "fail" };
    case "skipped":
      return { word: "Skipped", tone: "fail" };
    case "merged":
      return { word: "Merged", tone: "pass" };
    case "closed":
      return { word: "Closed", tone: "muted" };
    case "staged":
      return { word: "Staged", tone: "muted" };
    default:
      return { word: "Queued", tone: "muted" };
  }
}

/** `merge N of M`: its place among the repo's ready PRs; null before a merge pass or on a conflict. */
export function mergePlace(state: State, job: Job) {
  if (job.merge.order === null) return null;
  const all = state.jobs.filter((j) => j.repo === job.repo && j.merge.order !== null && !GONE.includes(j.state)).length;
  return `merge ${job.merge.order} of ${all}`;
}

export type RepoRow = { job: Job; meta: string; word: string; tone: Tone };

/** One group per repo, its jobs in state order; merged and closed jobs show only under Since. */
export function repos(state: State): { repo: string; name: string; rows: RepoRow[] }[] {
  const out = new Map<string, RepoRow[]>();
  for (const job of state.jobs) {
    if (GONE.includes(job.state)) continue;
    const pr = prNumber(job.pr);
    const meta = [shortId(job), pr && `PR #${pr}`, mergePlace(state, job)].filter(Boolean).join(" · ");
    out.set(job.repo, [...(out.get(job.repo) ?? []), { job, meta, ...stateWord(job.state) }]);
  }
  return [...out].map(([repo, rows]) => ({ repo, name: repoName(repo), rows }));
}

const BLOCK_WORDS: Record<string, string> = {
  line: "your answer",
  findings: "open review findings",
  protect: "a merge by hand (a protected path)",
  manual: "your merge",
  checks: "a red check",
  conflict: "a conflict repair",
  merge: "GitHub, which refused the merge",
};

/** What the ready PR waits for, as words. */
export function waitsFor(job: Job) {
  if (job.merge.blocks.length) return `Waits for ${job.merge.blocks.map((b) => BLOCK_WORDS[b] ?? b).join(", ")}.`;
  return job.merge.mode === "manual" ? "Waits for your merge." : "Waits for nothing: it merges in its turn.";
}

/** The panel's one status sentence; fail: it shows red. */
export function statusSentence(job: Job, needs: Need[]): { text: string; fail: boolean } {
  const need = needs.find((n) => n.kind === "failed")?.text;
  const checks = job.steps.filter((s) => s.name === "gate" || s.name === "check");
  const checksFailed = checks.some((s) => s.state === "failed");
  const verifyFailed = job.steps.some((s) => s.state === "failed" && s.name !== "gate" && s.name !== "check" && s.name !== "pr");
  switch (job.state) {
    case "running": {
      const step = job.steps.find((s) => s.state === "running");
      return { text: `Running${step ? `: ${step.name}` : ""}.`, fail: false };
    }
    case "gpu":
      return { text: "Waits for its GPU run.", fail: false };
    case "queued":
      return { text: "Queued. Waits for a free slot.", fail: false };
    case "staged":
      return { text: "Staged. Start queues it.", fail: false };
    case "blocked":
      return { text: `Has a question${need ? `: ${need}` : "."}`, fail: true };
    case "failed":
    case "skipped":
      return { text: `${stateWord(job.state).word}${need ? `: ${need}` : "."}`, fail: true };
    case "merged":
      return { text: "Merged.", fail: false };
    case "closed":
      return { text: "Closed without a merge.", fail: false };
  }
  const parts = ["Done."];
  if (checksFailed) parts.push("Checks failed.");
  else if (checks.length) parts.push("Checks passed.");
  if (verifyFailed) parts.push(need ? `${need}.` : "A step failed.");
  if (job.pr && !job.pr.startsWith("http")) parts.push(`No PR: ${job.pr}.`);
  else if (job.pr) {
    const b = job.merge.blocks;
    if (b.includes("line")) parts.push("Merges after your answer.");
    else if (b.length || job.merge.mode === "manual") parts.push(waitsFor(job));
    else parts.push("Merges in its turn.");
  }
  return { text: parts.join(" "), fail: checksFailed || verifyFailed || (job.pr !== null && !job.pr.startsWith("http")) };
}

/** The 2 merge lines: mode · order · conflicts; what it waits for. Null without a PR. */
export function mergeLines(job: Job): [string, string] | null {
  if (!job.pr?.startsWith("http") || GONE.includes(job.state)) return null;
  const m = job.merge;
  return [
    [m.mode, m.order === null ? "no order" : `order ${m.order}`, m.conflicts.length ? `conflicts ${m.conflicts.join(", ")}` : "no conflict"].join(" · "),
    waitsFor(job),
  ];
}

/** The PR text: Changed, Why and Trust as label and text; the <details> body as Markdown. */
export function prParts(md: string): { fields: { label: string; text: string }[]; details: string } {
  const fields = [...md.matchAll(/^\*\*(Changed|Why|Trust):\*\* ?(.*)$/gm)].map((m) => ({ label: m[1], text: m[2] }));
  const d = /<details>\s*(?:<summary>[^<]*<\/summary>)?([\s\S]*?)<\/details>/.exec(md);
  return { fields, details: d ? d[1].trim() : "" };
}

/** The route Drop runs by state; null: no Drop. */
export function dropVerb(s: JobState): "cancel" | "stop" | "archive" | null {
  if (s === "queued" || s === "staged") return "cancel";
  if (s === "running") return "stop";
  if (s === "done" || s === "blocked" || FAILED.includes(s)) return "archive";
  return null;
}

/** The dir of the step that holds the PR text: the pr step's, else the job's. */
export const prDir = (job: Job) => job.steps.find((s) => s.name === "pr" && s.dir)?.dir ?? job.id;
