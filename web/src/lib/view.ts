import type { Babysit, Job, JobState, Need, State, Step } from "@/api";

const FAILED: JobState[] = ["failed", "skipped"]; // blocked: a question, not a failure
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

const startOfDay = (now: number) => {
  const d = new Date(now * 1000);
  d.setHours(0, 0, 0, 0);
  return d.getTime() / 1000;
};

/** The 3 summary lines: jobs that run and wait; PRs merged and jobs failed today; the next recurring run. */
export function summary(state: State, now: number): string[] {
  const run = state.jobs.filter((j) => j.state === "running").length;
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

export type Tone = "fail" | "run" | "pass" | "muted";

export function stateWord(s: JobState): { word: string; tone: Tone } {
  switch (s) {
    case "running":
      return { word: "Running", tone: "run" };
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

export type Filter = "running" | "open" | "finished";

/** Finished: archived, merged or closed. */
export const finished = (j: Job) => j.archived || GONE.includes(j.state);

const MATCH: Record<Filter, (j: Job) => boolean> = {
  running: (j) => j.state === "running" && !finished(j),
  open: (j) => !finished(j),
  finished,
};

export const filterCount = (state: State, f: Filter) => state.jobs.filter(MATCH[f]).length;

// Open rows: what failed or asks first, then what runs, then what waits, then done; newest id first within a rank.
const RANK: Partial<Record<JobState, number>> = { failed: 0, skipped: 0, blocked: 0, running: 1, queued: 2, staged: 2, done: 3 };
const rank = (j: Job, f: Filter) => (f === "finished" ? 0 : (RANK[j.state] ?? 3));

/** One group per repo with a row of the filter F, its rows by rank. */
export function repos(state: State, f: Filter): { repo: string; name: string; rows: RepoRow[] }[] {
  const jobs = state.jobs.filter(MATCH[f]).sort((a, b) => rank(a, f) - rank(b, f) || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0));
  const out = new Map<string, RepoRow[]>();
  for (const job of jobs) {
    const pr = prNumber(job.pr);
    const meta = [shortId(job), pr && `PR #${pr}`, mergePlace(state, job)].filter(Boolean).join(" · ");
    out.set(job.repo, [...(out.get(job.repo) ?? []), { job, meta, ...stateWord(job.state) }]);
  }
  return [...out].map(([repo, rows]) => ({ repo, name: repoName(repo), rows }));
}

/** The phone's summary line: what runs and waits, what merged today. */
export function summaryLine(state: State, now: number) {
  const [runs, today] = summary(state, now);
  return `${runs} · ${today.split(" · ")[0]}`;
}

export type Mark = "help" | "x" | "spin" | "clock" | "dashed" | "check";
export type PhoneRow = { job: Job; meta: string; mark: Mark; tone: Tone };
export type StateGroup = { name: "Needs you" | "Running" | "Waits" | "Done"; rows: PhoneRow[] };

const MARK: Record<JobState, Mark> = { running: "spin", queued: "clock", staged: "dashed", done: "check", merged: "check", blocked: "help", failed: "x", skipped: "x", closed: "x" };
const byNewest = (a: Job, b: Job) => (a.id < b.id ? 1 : a.id > b.id ? -1 : 0);

/** A phone row: its mark, and `repo · PR #n · what it is`; a question or a failure is red. */
function phoneRow(state: State, job: Job): PhoneRow {
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const own = stateWord(job.state);
  const question = job.state === "blocked" || needs.some((n) => n.kind === "line");
  const bad = needs.find((n) => n.kind === "failed" || n.kind === "conflict"); // a conflict line: its repair failed
  const red = needs.length > 0 && job.merge.blocks.some((b) => b === "checks" || b === "merge"); // a red check, or GitHub refused the merge
  const failed = FAILED.includes(job.state) || bad !== undefined || red;
  const merge = needs.length && job.pr?.startsWith("http") ? waitsFor(job).slice(0, -1) : undefined; // a merge line
  const need = FAILED.includes(job.state) ? undefined : (bad?.text.replace(/^PR #\d+: /, "") ?? merge); // the meta names the PR
  const word = question ? "Has a question" : (need ?? own.word);
  const pr = prNumber(job.pr);
  return {
    job,
    meta: [repoName(job.repo), pr && `PR #${pr}`, word].filter(Boolean).join(" · "),
    mark: question ? "help" : failed ? "x" : MARK[job.state],
    tone: question || failed ? "fail" : own.tone,
  };
}

/** The phone's groups of open jobs, empty ones left out: Needs you (failed, skipped, blocked, a needs-you line), Running, Waits, Done; then the finished jobs. */
export function stateGroups(state: State): { groups: StateGroup[]; finished: PhoneRow[] } {
  const needs = new Set(state.needs_you.map((n) => jobOf(state, n.id)?.id));
  const groups: StateGroup[] = [
    { name: "Needs you", rows: [] },
    { name: "Running", rows: [] },
    { name: "Waits", rows: [] },
    { name: "Done", rows: [] },
  ];
  for (const job of state.jobs.filter((j) => !finished(j)).sort(byNewest)) {
    const at = FAILED.includes(job.state) || job.state === "blocked" || needs.has(job.id) ? 0 : job.state === "running" ? 1 : job.state === "queued" || job.state === "staged" ? 2 : 3;
    groups[at].rows.push(phoneRow(state, job));
  }
  return { groups: groups.filter((g) => g.rows.length), finished: state.jobs.filter(finished).sort(byNewest).map((j) => phoneRow(state, j)) };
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
export function statusSentence(job: Job, needs: Need[], state: State): { text: string; fail: boolean } {
  const need = needs.find((n) => n.kind === "failed")?.text;
  const checks = job.steps.filter((s) => s.name === "gate" || s.name === "check");
  const checksFailed = checks.some((s) => s.state === "failed");
  const verifyFailed = job.steps.some((s) => s.state === "failed" && s.name !== "gate" && s.name !== "check" && s.name !== "pr");
  switch (job.state) {
    case "running": {
      const step = job.steps.find((s) => s.state === "running");
      return { text: `Running${step ? `: ${step.name}` : ""}.`, fail: false };
    }
    case "queued": {
      const waited = job.wait ? state.jobs.find((j) => j.id === job.wait) : undefined; // gone from state: archived over 7 days ago
      // wait_ok from the chain's state and pr: merged or done with no PR starts it; closed or a no-PR reason blocks it.
      // An archived PR can be merged with no `merged` state (`vibe queue archive`): not red; the runner asks GitHub and blocks an unmerged one.
      if (!waited || waited.state === "merged" || (waited.state === "done" && (!waited.pr || (waited.archived && waited.pr.startsWith("http")))))
        return { text: "Queued. Waits for a free slot.", fail: false };
      const blocks = waited.state === "closed" || (waited.state === "done" && !waited.pr?.startsWith("http"));
      if (FAILED.includes(waited.state) || waited.state === "blocked" || blocks)
        return { text: `Queued. Waits for ${shortId(waited)}, which ended without a merge.`, fail: true };
      return { text: `Queued. Waits for ${shortId(waited)} to merge.`, fail: false };
    }
    case "staged":
      return { text: "Staged. A session starts it.", fail: false };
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

/** The dir of the step that holds the PR text: the pr step's, else the job's. */
export const prDir = (job: Job) => job.steps.find((s) => s.name === "pr" && s.dir)?.dir ?? job.id;

const EVIDENCE: Record<string, string | null> = { agent: "result", gate: "gate.log", check: "check.log", pr: null, report: null };

/** The job file a step row opens with; null: no dir or no evidence (pr, report). A fix step (code, a skill) or an app or blast-radius check: round-details.md. */
export function evidenceFile(s: Step): string | null {
  return s.dir ? (s.name in EVIDENCE ? EVIDENCE[s.name] : "round-details.md") : null;
}

/** The part of evidenceFile(s) the row shows: a log's last 20 lines, the result line, a round's or the verify step's section ("" before it is written). */
export function evidenceText(s: Step, text: string): string {
  if (s.name === "gate" || s.name === "check") return text.trimEnd().split("\n").slice(-20).join("\n");
  if (s.name === "agent") return text.split("\n")[0];
  const round = /-review(\d+)$/.exec(s.dir ?? "")?.[1];
  const tag = round ? `**R${round}**` : "**V**";
  const lines = text.split("\n");
  const from = lines.findIndex((l) => l.startsWith(`${tag} — `));
  if (from < 0) return ""; // a cut-off or failed round: the file holds only earlier rounds
  const to = lines.findIndex((l, i) => i > from && /^\*\*(R\d+|V)\*\* — /.test(l));
  return lines.slice(from, to < 0 ? undefined : to).join("\n").trim();
}

export const BABYSIT_PROMPT = "Babysit the vibe queue: use the dev-queue-review skill.";

/** The header link: the babysit session (live: a green dot), else a new one; a desk opens the app, a phone the web. */
export function babysitLink(b: Babysit | null, phone: boolean): { text: string; href: string; live?: boolean; copy?: string } {
  if (!b || b.state === "gone") {
    return phone ? { text: "New babysit session", href: "https://claude.ai/code", copy: BABYSIT_PROMPT } : { text: "New babysit session", href: `claude://code/new?q=${encodeURIComponent(BABYSIT_PROMPT)}` };
  }
  const id = b.url.match(/session_[A-Za-z0-9]+/)?.[0];
  const href = !id ? b.url : phone ? `https://claude.ai/code/${id}` : `claude://claude.ai/code/${id}`;
  return { text: "Babysit session", href, live: b.state === "busy" || b.state === "idle" };
}

export type StageKey = "agent" | "review" | "verify" | "checks" | "pr" | "merge";
/** A badge: done, running, failed, waits for you, queued, to do, not in this job. */
export type Badge = "done" | "run" | "fail" | "ask" | "wait" | "todo" | "skip";
export type Stage = { key: StageKey; name: string; state: Badge; label: string; note: string; steps: Step[] };

const STAGE_NAME: Record<StageKey, string> = { agent: "Agent", review: "Review", verify: "Verify", checks: "Checks", pr: "PR", merge: "Merge" };
const VERIFY = ["app", "blast-radius"];
const CHECKS = ["gate", "check"];
const kind = (s: Step) => s.name.split(" ")[0]; // a review round: `code 2`
const round = (s: Step) => /-review(\d+)$/.exec(s.dir ?? "")?.[1];

/** The badge of a stage from its steps: none, skip; a running or failed step wins; done and to do mixed: it runs, or waits for a slot. */
function stepsBadge(steps: Step[], job: Job): Badge {
  if (!steps.length) return "skip";
  if (steps.some((s) => s.state === "running")) return "run";
  if (steps.some((s) => s.state === "failed")) return "fail";
  if (steps.every((s) => s.state === "done")) return "done";
  if (steps.every((s) => s.state === "todo")) return "todo";
  return job.state === "running" ? "run" : "wait";
}

const ASK_BLOCKS = ["line", "findings", "protect", "manual"]; // checks, conflict, merge: something failed

/** The merge stage from the job's state, PR and merge pass. */
function mergeStage(state: State, job: Job, report: boolean): { state: Badge; label: string; note: string } {
  if (job.state === "merged") return { state: "done", label: "merged", note: "" };
  if (job.state === "closed") return { state: "fail", label: "closed", note: "closed without a merge" };
  if (report) return { state: "skip", label: "", note: "" };
  if (FAILED.includes(job.state) || job.state === "blocked") return { state: "skip", label: "", note: `no merge: ${stateWord(job.state).word.toLowerCase()}` }; // the merge pass skips it
  if (!job.pr?.startsWith("http")) return job.state === "done" ? { state: "skip", label: "", note: "no PR" } : { state: "todo", label: "", note: "" };
  // The merge pass reads only a PR's newest job: an earlier job on the branch (a SPEC.md milestone) merges with it.
  const later = state.jobs.filter((j) => j.repo === job.repo && j.branch === job.branch && j.id > job.id).sort(byNewest)[0];
  if (later) return { state: "todo", label: "", note: `with ${shortId(later)}` };
  const m = job.merge;
  const label = m.mode === "manual" ? "manual" : (mergePlace(state, job)?.replace(/^merge /, "") ?? "");
  if (!m.blocks.length) return m.mode === "manual" ? { state: "ask", label, note: BLOCK_WORDS.manual } : { state: "todo", label, note: "in its turn" }; // before a merge pass: no blocks yet
  const note = m.blocks.map((b) => BLOCK_WORDS[b] ?? b).join(", ");
  return { state: m.blocks.every((b) => ASK_BLOCKS.includes(b)) ? "ask" : "fail", label, note };
}

/** The six stages of a job (Agent, Review, Verify, Checks, PR, Merge) from steps[], pr and merge; the job badge; the stage a page opens on. */
export function stages(state: State, job: Job): { stages: Stage[]; badge: Badge; focus: StageKey } {
  // A job that ended `check failed after repair` fails the dir that ran the check: the agent, a review round or the
  // verify step there passed, unless the verify verdict failed. Any other end (a question, exit 1, SIGKILL) is the step's own.
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const redEnd = needs.some((n) => n.kind === "failed" && n.text.startsWith("check failed after repair"));
  const red = new Set(job.steps.filter((s) => redEnd && CHECKS.includes(s.name) && s.state === "failed").map((s) => s.dir));
  const own = (s: Step) => [...CHECKS, "pr", "report"].includes(s.name) || (VERIFY.includes(s.name) && /^(fail|dirty|verify failed)/.test(s.text));
  const steps = job.steps.map((s) => (s.state === "failed" && red.has(s.dir) && !own(s) ? { ...s, state: "done" as const } : s));
  const by = (test: (s: Step) => boolean) => steps.filter(test);
  const agentSteps = by((s) => s.name === "agent");
  const reviewSteps = by((s) => ![...VERIFY, ...CHECKS, "agent", "report", "pr"].includes(kind(s)));
  const verifySteps = by((s) => VERIFY.includes(s.name));
  const checkSteps = by((s) => CHECKS.includes(s.name));
  const prSteps = by((s) => s.name === "pr" || s.name === "report");
  const report = prSteps.some((s) => s.name === "report");

  // No agent step (an archived job): the job's state says how it went.
  const agentFallback: Badge = job.state === "running" ? "run" : job.state === "queued" || job.state === "staged" ? "todo" : "done";
  let agentState = agentSteps.length ? stepsBadge(agentSteps, job) : agentFallback;
  if (job.state === "blocked" && agentState === "fail") agentState = "ask"; // a question, not a failure

  const kinds = [...new Set(reviewSteps.map(kind))];
  const reviewLabel = kinds
    .map((k) => {
      const ran = reviewSteps.filter((s) => kind(s) === k && s.dir).length;
      return ran ? `${k} ×${ran}` : k;
    })
    .join(" · ");
  const reviewNote = reviewSteps
    .filter((s) => s.text)
    .map((s) => (round(s) ? `R${round(s)}: ${s.text}` : s.text))
    .join(" · ");

  const prNumberText = prNumber(job.pr);
  const prState = prSteps.length ? stepsBadge(prSteps, job) : prNumberText ? "done" : "skip";
  const prNote = prSteps.find((s) => s.state === "failed")?.text ?? "";

  const stage = (key: StageKey, badge: Badge, label: string, note: string, steps: Step[]): Stage => ({ key, name: STAGE_NAME[key], state: badge, label, note, steps });
  const m = mergeStage(state, job, report);
  const list = [
    stage("agent", agentState, agentSteps[0]?.cmd ?? "", agentSteps[0]?.text ?? "", agentSteps),
    stage("review", stepsBadge(reviewSteps, job), reviewLabel, reviewNote, reviewSteps),
    stage("verify", stepsBadge(verifySteps, job), verifySteps.map((s) => s.name).join(" · "), verifySteps[0]?.text ?? "", verifySteps),
    stage("checks", stepsBadge(checkSteps, job), checkSteps.map((s) => s.name).join(" · "), checkSteps.map((s) => s.text).filter(Boolean).join(" · "), checkSteps),
    stage("pr", prState, prNumberText ? `#${prNumberText}` : report ? "report" : "", prNote, prSteps),
    stage("merge", m.state, m.label, m.note, []),
  ];
  const focus = list.find((s) => s.state === "ask" || s.state === "fail" || s.state === "run") ?? [...list].reverse().find((s) => s.state === "done") ?? list[0];

  return { stages: list, badge: jobBadge(job, needs, list), focus: focus.key };
}

/** The job badge: its state; a needs-you item asks; a done job with a failed or asking stage failed or waits for you. */
function jobBadge(job: Job, needs: Need[], list: Stage[]): Badge {
  if (FAILED.includes(job.state) || job.state === "closed") return "fail";
  if (job.state === "merged") return "done";
  if (job.state === "blocked" || (job.state !== "done" && needs.length)) return "ask"; // a needs-you line while the job runs or waits
  if (job.state === "running") return "run";
  if (job.state === "queued") return "wait";
  if (job.state === "staged") return "todo";
  if (needs.some((n) => n.kind === "failed" || n.kind === "conflict") || list.some((s) => s.state === "fail")) return "fail";
  if (needs.length || list.some((s) => s.state === "ask")) return "ask";
  return "done";
}
