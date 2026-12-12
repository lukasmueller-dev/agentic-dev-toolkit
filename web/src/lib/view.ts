import type { Babysit, Job, JobState, Need, Source, State, Step } from "@/api";
import type { BadgeKind, IconName, MarkKind } from "@/ui";

const FAILED: JobState[] = ["failed", "skipped"]; // blocked: a question, not a failure
const GONE: JobState[] = ["merged", "closed"];

export const repoName = (repo: string) => repo.replace(/\/+$/, "").split("/").pop() ?? repo;

/** The id without its time and repo: 20261209-155001-toolkit-queue-ui → queue-ui. */
export function shortId(job: Pick<Job, "id" | "repo">) {
  const id = job.id.replace(/^\d{8}-\d{6}-/, "");
  const prefix = `${repoName(job.repo)}-`;
  return id.startsWith(prefix) ? id.slice(prefix.length) : id;
}

const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

/** OTHER's name on JOB's page is its short id. On a shared short id it is OTHER's title in quotes, or `the job of 9 Dec 16:00` on a shared title. */
export function otherName(job: Pick<Job, "id" | "repo" | "title">, other: Pick<Job, "id" | "repo" | "title">) {
  const m = /^\d{4}(\d\d)(\d\d)-(\d\d)(\d\d)/.exec(other.id);
  if (shortId(other) !== shortId(job)) return shortId(other);
  return other.title !== job.title || !m ? `"${other.title}"` : `the job of ${+m[2]} ${MONTHS[+m[1] - 1]} ${m[3]}:${m[4]}`;
}

export const prNumber = (pr: string | null) => (pr?.startsWith("http") ? pr.replace(/\/+$/, "").split("/").pop() ?? null : null);

const SOURCE_WORDS: Record<Source["kind"], string> = { fix: "Fix of", repair: "Conflict repair of", retry: "Retry of", report: "Fix from report", recurring: "Recurring job" };

export type SourcePart = string | { href: string; text: string } | { job: string; text: string };

/** Return the newest job on JOB's source PR that is older than JOB. Return undefined if there is none, or if JOB is no fix or repair. See cmd_queue_fix in bin/vibe. */
export function fixedJob(state: State, job: Job): Job | undefined {
  const src = job.source;
  if (!src || (src.kind !== "fix" && src.kind !== "repair")) return undefined;
  return state.jobs.filter((j) => j.pr === src.ref && j.id < job.id).sort(byNewest)[0];
}

/** Return the parts of the source line under JOB's title: text, a job link and a PR link for a fix or repair (`Fix of <job> on PR #N`). Return null when JOB has no source. */
export function sourceParts(state: State, job: Job): SourcePart[] | null {
  const source = job.source;
  if (!source) return null;
  const word = SOURCE_WORDS[source.kind];
  if (source.kind !== "fix" && source.kind !== "repair") return [`${word} `, source.ref];
  const num = prNumber(source.ref);
  if (!num) return [`${word} PR `, source.ref];
  const fixed = fixedJob(state, job);
  const pr = { href: source.ref, text: `#${num}` };
  return fixed ? [`${word} `, { job: fixed.id, text: otherName(job, fixed) }, " on PR ", pr] : [`${word} PR `, pr];
}

const plural = (n: number, one: string, many: string) => `${n} ${n === 1 ? one : many}`;

/** The job a needs-you id names: `<dir>[:<line>]`, the dir a job or one of its steps. */
export function jobOf(state: State, id: string): Job | undefined {
  const dir = id.split(":")[0];
  return state.jobs.find((j) => j.id === dir || j.steps.some((s) => s.dir === dir));
}

const WORD: Record<JobState, string> = { running: "Running", done: "Done", blocked: "Has a question", failed: "Failed", skipped: "Skipped", merged: "Merged", closed: "Closed", staged: "Staged", queued: "Queued" };

export const stateWord = (s: JobState) => WORD[s];

/** The word of a job row and the status pill: Needs you; Failed for a done job with a fail badge; Blocked for an archived blocked job; else the state word. */
export const pillWord = (job: Job, badge: Badge) =>
  badge === "ask" ? "Needs you" : badge === "fail" && job.state === "done" ? "Failed" : job.archived && job.state === "blocked" ? "Blocked" : stateWord(job.state);

/** The newest later job for JOB's PR that is not archived, or is archived as merged or closed. It has the same PR, or it is queued or running on JOB's branch. See repo_merge in bin/vibe. */
export function mergedWith(state: State, job: Job): Job | undefined {
  const newer = state.jobs.filter((j) => j.repo === job.repo && j.id > job.id && (!j.archived || GONE.includes(j.state)));
  const live = (j: Job) => j.branch === job.branch && (j.state === "queued" || j.state === "running");
  return newer.filter((j) => (job.pr !== null && j.pr === job.pr) || live(j)).sort(byNewest)[0];
}

/** True if the later job on the PR ended failed, skipped or blocked. The merge pass then reads only that job, and skips it. */
const laterStuck = (later: Job) => FAILED.includes(later.state) || later.state === "blocked";

/** True if the merge pass ordered the job's PR and reads this job for it. An older job on the PR keeps a stale merge file. */
const inLine = (state: State, j: Job) => j.state === "done" && !j.archived && j.merge.order !== null && !!j.pr?.startsWith("http") && !mergedWith(state, j);

/** The repo's PRs in line, in the order of the last merge pass. */
const line = (state: State, repo: string) => state.jobs.filter((j) => j.repo === repo && inLine(state, j)).sort((a, b) => a.merge.order! - b.merge.order!);

/** `merge N of M`: its rank among the repo's ready PRs; null before a merge pass or on a conflict. */
export function mergePlace(state: State, job: Job) {
  if (!inLine(state, job)) return null;
  const all = line(state, job.repo);
  return `merge ${all.findIndex((j) => j.id === job.id) + 1} of ${all.length}`;
}

/** Finished: archived, merged or closed. */
export const finished = (j: Job) => j.archived || GONE.includes(j.state);

const byNewest = (a: Job, b: Job) => (a.id < b.id ? 1 : a.id > b.id ? -1 : 0);

const BLOCK_WORDS: Record<string, string> = {
  line: "your answer",
  findings: "open review findings",
  protect: "a merge by hand (a protected path)",
  manual: "your merge",
  checks: "a red check",
  conflict: "a conflict repair",
  merge: "GitHub, which refused the merge",
};

/** The PRs that must merge before JOB's PR, by name; a conflict with main waits for its repair. */
function conflictWords(state: State, job: Job) {
  return job.merge.conflicts.map((c) => {
    const other = c === "main" ? undefined : jobOf(state, c);
    return c === "main" ? BLOCK_WORDS.conflict : `the merge of ${other ? otherName(job, other) : c}, which it conflicts with`;
  });
}

/** The ready PR's blocks and conflicts as words. */
function waitWords(state: State, job: Job) {
  return [...new Set([...job.merge.blocks.map((b) => BLOCK_WORDS[b] ?? b), ...conflictWords(state, job)])];
}

/** What the ready PR waits for, as words. */
export function waitsFor(state: State, job: Job) {
  const on = waitWords(state, job);
  if (on.length) return `Waits for ${on.join(", ")}.`;
  return job.merge.mode === "manual" ? "Waits for your merge." : "Waits for nothing: it merges in its turn.";
}

/** Says whether a queued job waits for a free slot or for the merge of the job in `wait=`, or that the `wait=` job ended without a merge. */
export function queuedWords(state: State, job: Job): string {
  const waited = job.wait ? state.jobs.find((j) => j.id === job.wait) : undefined; // undefined: no job has the id
  // wait_ok from the chain's state and pr: merged or done with no PR starts it; closed or a no-PR reason blocks it.
  // An archived job can lack the `merged` state although its PR is merged. If no job keeps the queued job waiting, the page shows it as ready. The runner blocks it if GitHub says the PR is not merged.
  // wait_ok reads each dir of a job, so after a failed review round the `done` agent dir still keeps the job waiting.
  const holds = (j: Job) => !j.archived && j.repo === waited?.repo && j.branch === waited.branch && (j.state === "running" || j.state === "done" || (j.state === "queued" && !j.wait) || j.steps.some((s) => s.name === "agent" && s.state === "done"));
  if (!waited || waited.state === "merged" || (waited.state === "done" && (!waited.pr || (waited.archived && waited.pr.startsWith("http") && !state.jobs.some(holds))))) return "Queued. Waits for a free slot.";
  const blocks = waited.state === "closed" || (waited.state === "done" && !waited.pr?.startsWith("http"));
  if (FAILED.includes(waited.state) || waited.state === "blocked" || blocks) return `Queued. Waits for ${otherName(job, waited)}, which ended without a merge.`;
  return `Queued. Waits for ${otherName(job, waited)} to merge.`;
}

/** The PR text: Changed, Why and Trust as label and text; the <details> body as Markdown. */
export function prParts(md: string): { fields: { label: string; text: string }[]; details: string } {
  const fields = [...md.matchAll(/^\*\*(Changed|Why|Trust):\*\* ?(.*)$/gm)].map((m) => ({ label: m[1], text: m[2] }));
  const d = /<details>\s*(?:<summary>[^<]*<\/summary>)?([\s\S]*?)<\/details>/.exec(md);
  return { fields, details: d ? d[1].trim() : "" };
}

/** Each `key=value` line of a job file, in file order. Skips a line with no key. */
export const configLines = (text: string) =>
  text.split("\n").flatMap((l) => (l.indexOf("=") > 0 ? [{ key: l.slice(0, l.indexOf("=")), value: l.slice(l.indexOf("=") + 1) }] : []));

/** The dir of the step that holds the PR text: the pr step's, else the job's. */
export const prDir = (job: Job) => job.steps.find((s) => s.name === "pr" && s.dir)?.dir ?? job.id;

/** The step of the checks between the agent and the first review or verify step. */
export const FIRST_CHECKS = "first-checks";
const EVIDENCE: Record<string, string[]> = { agent: ["result"], [FIRST_CHECKS]: ["gate-agent.log", "check-agent.log"], gate: ["gate.log"], check: ["check.log"], pr: [], report: ["report.md"] };

/** The job files that hold a step's evidence. None for a step with no dir and for `pr`; round-details.md for a fix step or an app or blast-radius check. */
export function evidenceFiles(s: Step): string[] {
  return s.dir ? (EVIDENCE[s.name] ?? ["round-details.md"]) : [];
}

/** The part of a step's evidence file the row shows: a log's last 20 lines, the result line, a round's or the verify step's section ("" before it is written). */
export function evidenceText(s: Step, text: string): string {
  if (s.name === "gate" || s.name === "check" || s.name === FIRST_CHECKS) return text.trimEnd().split("\n").slice(-20).join("\n");
  if (s.name === "agent") return text.split("\n")[0];
  if (s.name === "report") return text.trim();
  const round = /-review(\d+)$/.exec(s.dir ?? "")?.[1];
  const tag = round ? `**R${round}**` : "**V**";
  const lines = text.split("\n");
  const from = lines.findIndex((l) => l.startsWith(`${tag} — `));
  if (from < 0) return ""; // a cut-off or failed round: the file holds only earlier rounds
  const to = lines.findIndex((l, i) => i > from && /^\*\*(R\d+|V)\*\* — /.test(l));
  return lines.slice(from, to < 0 ? undefined : to).join("\n").trim();
}

export const BABYSIT_PROMPT = "Babysit the vibe queue: use the dev-queue-babysit skill.";

/** The babysit link. It opens the babysit session and shows a dot for its state. With no session, or a `gone` one, it opens a new one. The link opens the app on a desk and the website on a phone. */
export function babysitLink(b: Babysit | null, phone: boolean): { text: string; href: string; dot?: "busy" | "idle" | "unknown"; copy?: string } {
  if (!b || b.state === "gone") {
    return phone ? { text: "New babysit session", href: "https://claude.ai/code", copy: BABYSIT_PROMPT } : { text: "New babysit session", href: `claude://code/new?q=${encodeURIComponent(BABYSIT_PROMPT)}` };
  }
  const id = b.url.match(/session_[A-Za-z0-9]+/)?.[0];
  const href = !id ? b.url : phone ? `https://claude.ai/code/${id}` : `claude://claude.ai/code/${id}`;
  return { text: "Babysit session", href, dot: b.state };
}

/** agent, first-checks, a skill step's kind (code, unslop, blast-radius, app), checks, pr or merge. */
export type StageKey = string;
/** A badge: done, running, failed, waits for you, queued, to do, not in this job. */
export type Badge = "done" | "run" | "fail" | "ask" | "wait" | "todo" | "skip";
export type Stage = { key: StageKey; name: string; state: Badge; label: string; note: string; steps: Step[] };

/** The mark, the word and the badge kind of each state. */
export const MARK: Record<Badge, MarkKind> = { done: "done", run: "running", fail: "failed", ask: "needs-you", wait: "queued", todo: "todo", skip: "skipped" };
const WORDS: Record<Badge, string> = { done: "done", run: "running", fail: "failed", ask: "waits for you", wait: "queued", todo: "to do", skip: "not in this job" };
export const badgeWord = (b: Badge) => WORDS[b];
export const PILL: Record<Badge, BadgeKind> = { done: "done", run: "running", fail: "failed", ask: "needs-you", wait: "queued", todo: "staged", skip: "done" };

const ICONS: Record<StageKey, IconName> = { agent: "bot", [FIRST_CHECKS]: "list-checks", unslop: "unslop", "blast-radius": "blast-radius", app: "app-window", checks: "list-checks", pr: "git-pull-request", merge: "git-merge" };
/** A stage's icon; a skill with no icon of its own gets the code icon. */
export const stageIcon = (key: StageKey): IconName => ICONS[key] ?? "message-square-code";

const VERIFY = ["app", "blast-radius"];
const CHECKS = ["gate", "check"];
const kind = (s: Step) => s.name.split(" ")[0]; // a review round: `code 2`
/** A skill box's name. Shortcut: app reads /verify-*, because the state does not name the repo's verify skill. */
const skillName = (k: string) => (k === "code" ? "/code-review" : k === "app" ? "/verify-*" : `/${k}`);
const round = (s: Step) => /-review(\d+)$/.exec(s.dir ?? "")?.[1];

/** A stage's badge. No steps give skip. A running step gives run, else a failed step gives fail. A done/todo mix gives run for a running job, else wait. */
function stepsBadge(steps: Step[], job: Job): Badge {
  if (!steps.length) return "skip";
  if (steps.some((s) => s.state === "running")) return "run";
  if (steps.some((s) => s.state === "failed")) return "fail";
  if (steps.every((s) => s.state === "done")) return "done";
  if (steps.every((s) => s.state === "todo")) return "todo";
  return job.state === "running" ? "run" : "wait";
}

const ASK_BLOCKS = ["line", "findings", "protect", "manual"]; // blocks that wait for you; any other block means a failure

/** The merge stage (badge, label, note) and the Merge line in words, from the job's state, PR and merge pass. The merge pass skips a failed or blocked job and reads only the newest job of a PR. */
function mergeCase(state: State, job: Job): { state: Badge; label: string; note: string; words: string } {
  const res = (badge: Badge, label: string, note: string, words: string) => ({ state: badge, label, note, words });
  if (job.state === "merged") return res("done", "merged", "", "Merged.");
  if (job.state === "closed") return res("fail", "closed", "closed without a merge", "Closed without a merge.");
  if (job.steps.some((s) => s.name === "report")) return res("skip", "", "", "No PR: the job writes a report.");
  if (job.archived) return res("skip", "", "archived: no runner merge", "Archived: the runner does not merge it."); // the merge pass reads only queue/
  const word = stateWord(job.state).toLowerCase();
  if (FAILED.includes(job.state) || job.state === "blocked") return res("skip", "", `no merge: ${word}`, `No merge: ${word}.`);
  if (!job.pr?.startsWith("http")) return job.state === "done" ? res("skip", "", "no PR", job.pr ? `No PR: ${job.pr}.` : "No PR.") : res("todo", "", "", "After the PR.");
  // An earlier job on the PR, such as a SPEC.md milestone or a fix, merges with the job the merge pass reads.
  const later = mergedWith(state, job);
  if (later) {
    const name = otherName(job, later);
    const laterWord = stateWord(later.state).toLowerCase();
    if (later.state === "merged") return res("done", "merged", `with ${name}`, `Merged with ${name}.`);
    if (later.state === "closed") return res("fail", "closed", `with ${name}`, `Closed with ${name}.`);
    if (laterStuck(later)) return res("skip", "", `no merge: ${name} ${laterWord}`, `No merge: ${name} ${laterWord}.`);
    return res("todo", "", `with ${name}`, `Merges with ${name}.`);
  }
  const m = job.merge;
  const place = mergePlace(state, job);
  const label = m.mode === "manual" ? "manual" : (place?.replace(/^merge /, "") ?? "");
  const note = waitWords(state, job).join(", ");
  const words = `${place ? `M${place.slice(1)}. ` : ""}${waitsFor(state, job)}`;
  if (!m.blocks.length && note) return res("wait", label, note, words); // a conflict: no place in the line
  if (!m.blocks.length) return m.mode === "manual" ? res("ask", label, BLOCK_WORDS.manual, words) : res("todo", label, "in its turn", words); // no blocks before the first merge pass
  return res(m.blocks.every((b) => ASK_BLOCKS.includes(b)) ? "ask" : "fail", label, note, words);
}

/** Returns the stages of a job (Agent, Checks, a box per skill in step order, Checks, PR, Merge), the job badge and the stage a page opens on. NOTE is the end reason of an archived job. */
export function stages(state: State, job: Job, note?: string | null): { stages: Stage[]; badge: Badge; focus: StageKey } {
  // If the job's end reason is "check failed after repair", show failed steps in the red check's dir as done, except checks, pr, report and a failed verify verdict.
  const needs = state.needs_you.filter((n) => jobOf(state, n.id)?.id === job.id);
  const RED = "check failed after repair";
  const redEnd = needs.some((n) => n.kind === "failed" && n.text.startsWith(RED)) || !!note?.startsWith(RED);
  const isCheck = (s: Step) => s.name === FIRST_CHECKS || CHECKS.includes(s.name);
  const red = new Set(job.steps.filter((s) => redEnd && isCheck(s) && s.state === "failed").map((s) => s.dir));
  const own = (s: Step) => isCheck(s) || ["pr", "report"].includes(s.name) || (VERIFY.includes(s.name) && /^(fail|dirty|verify failed)/.test(s.text));
  const steps = job.steps.map((s) => (s.state === "failed" && red.has(s.dir) && !own(s) ? { ...s, state: "done" as const } : s));
  const by = (test: (s: Step) => boolean) => steps.filter(test);
  const agentSteps = by((s) => s.name === "agent");
  const firstSteps = by((s) => s.name === FIRST_CHECKS);
  const skillSteps = by((s) => !isCheck(s) && !["agent", "report", "pr"].includes(kind(s)));
  const checkSteps = by((s) => CHECKS.includes(s.name));
  const prSteps = by((s) => s.name === "pr" || s.name === "report");
  const report = prSteps.some((s) => s.name === "report");

  // A job with no agent step, such as an archived one, takes its agent badge from the job's state.
  const agentFallback: Badge = job.state === "running" ? "run" : job.state === "queued" || job.state === "staged" ? "todo" : "done";
  let agentState = agentSteps.length ? stepsBadge(agentSteps, job) : agentFallback;
  if (job.state === "blocked" && !job.archived && agentState === "fail") agentState = "ask"; // an open question, not a failure

  const stage = (key: StageKey, name: string, badge: Badge, label: string, note: string, steps: Step[]): Stage => ({ key, name, state: badge, label, note, steps });
  // job_verify in bin/vibe skips app in a repo with no verify-* skill, and runs app and blast-radius as one verify step with one verdict.
  const noSkill = (s: Step) => s.name === "app" && s.text.includes("no verify skill");
  const shared = skillSteps.filter((s) => VERIFY.includes(s.name) && s.dir && s.state !== "todo" && !noSkill(s)).length > 1;
  const skills = [...new Set(skillSteps.map(kind))].map((k) => {
    const mine = skillSteps.filter((s) => kind(s) === k);
    if (mine.some(noSkill)) return stage(k, skillName(k), "skip", "", "no verify skill", mine);
    const ran = mine.filter((s) => s.dir && s.state !== "todo").length; // a queued round has a dir, but it did not run
    const note = mine
      .filter((s) => s.text)
      .map((s) => (round(s) ? `R${round(s)}: ${s.text}` : s.text))
      .join(" · ");
    const label = shared && VERIFY.includes(k) ? "shared verdict" : ran ? plural(ran, "round", "rounds") : "";
    return stage(k, skillName(k), stepsBadge(mine, job), label, note, mine);
  });

  const prNumberText = prNumber(job.pr);
  // A missed PR is not a failure if a later job on the branch has a PR line, as in with_pr of bin/vibe-state.
  const prLater = job.pr && !prNumberText ? state.jobs.find((j) => j.repo === job.repo && j.branch === job.branch && j.id > job.id && j.pr !== null) : undefined;
  const prState = prLater ? "skip" : prSteps.length ? stepsBadge(prSteps, job) : prNumberText ? "done" : "skip";
  const prNote = prLater ? `in ${otherName(job, prLater)}` : (prSteps.find((s) => s.state === "failed")?.text ?? "");

  const m = mergeCase(state, job);
  const list = [
    stage("agent", "Agent", agentState, agentSteps[0]?.cmd ?? "", agentSteps[0]?.text ?? "", agentSteps),
    ...(firstSteps.length ? [stage(FIRST_CHECKS, "Checks", stepsBadge(firstSteps, job), "", firstSteps[0].text, firstSteps)] : []),
    ...skills,
    stage("checks", "Checks", stepsBadge(checkSteps, job), checkSteps.map((s) => s.name).join(" · "), checkSteps.map((s) => s.text).filter(Boolean).join(" · "), checkSteps),
    stage("pr", "PR", prState, prNumberText ? `#${prNumberText}` : report ? "report" : "", prNote, prSteps),
    stage("merge", "Merge", m.state, m.label, m.note, []),
  ];
  const focus = list.find((s) => s.state === "ask" || s.state === "fail" || s.state === "run") ?? [...list].reverse().find((s) => s.state === "done") ?? list[0];

  return { stages: list, badge: jobBadge(job, needs, list), focus: focus.key };
}

/** The job badge, from the job's state and needs-you items; a done job takes `fail` or `ask` from its stages. */
function jobBadge(job: Job, needs: Need[], list: Stage[]): Badge {
  if (FAILED.includes(job.state) || job.state === "closed") return "fail";
  if (job.state === "merged") return "done";
  if (job.archived && job.state === "blocked") return "fail"; // a retry or a person archived it, so no question is left
  if (job.state === "blocked" || (job.state !== "done" && needs.length)) return "ask"; // a needs-you line while the job runs or waits
  if (job.state === "running") return "run";
  if (job.state === "queued") return "wait";
  if (job.state === "staged") return "todo";
  // A done job's red gate or check is a note (job_checks in bin/vibe).
  if (needs.some((n) => n.kind === "failed" || n.kind === "conflict") || list.some((s) => s.state === "fail" && s.key !== "checks")) return "fail";
  if (needs.length || list.some((s) => s.state === "ask")) return "ask";
  return "done";
}

export type Filter = "running" | "open" | "archived";
export type DeskRow = { job: Job; badge: Badge; word: string };
export type DeskRepo = { repo: string; name: string; next: string; rows: DeskRow[] };

const NEEDS: Badge[] = ["ask", "fail"];
const MATCH: Record<Filter, (r: DeskRow) => boolean> = { running: (r) => !finished(r.job) && r.job.state === "running", open: (r) => !finished(r.job), archived: (r) => finished(r.job) };
const DESK_RANK: Record<Badge, number> = { ask: 0, fail: 0, run: 1, wait: 2, todo: 2, done: 3, skip: 3 };

/** The repo's ready PRs in merge order, or "none". A manual PR reads "by hand"; a PR with any other block is left off. */
export function nextMerge(state: State, repo: string) {
  const prs = line(state, repo)
    .filter((j) => j.merge.blocks.every((b) => b === "manual"))
    .map((j) => `PR #${prNumber(j.pr)}${j.merge.mode === "manual" ? ", by hand" : ""}`);
  return prs.length ? prs.join(", then ") : "none";
}

/** The repos by name, each with its rows in filter F. Rows sort by rank, then newest first. Archived rows sort by newest only. Drops a repo with no row. */
export function deskRepos(state: State, f: Filter): DeskRepo[] {
  const rows = state.jobs
    .map((job) => {
      const badge = stages(state, job).badge;
      return { job, badge, word: pillWord(job, badge) };
    })
    .filter(MATCH[f])
    .sort((a, b) => (f === "archived" ? 0 : DESK_RANK[a.badge] - DESK_RANK[b.badge]) || byNewest(a.job, b.job));
  const names = [...new Set(rows.map((r) => r.job.repo))].sort((a, b) => repoName(a).localeCompare(repoName(b)));
  return names.map((repo) => ({ repo, name: repoName(repo), next: nextMerge(state, repo), rows: rows.filter((r) => r.job.repo === repo) }));
}

/** The number of jobs filter F shows. */
export const filterCount = (state: State, f: Filter) => deskRepos(state, f).reduce((n, g) => n + g.rows.length, 0);

/** The keys of JOB's stages, without the skip stages. */
export const stageKeys = (state: State, job: Job) =>
  stages(state, job)
    .stages.filter((s) => s.state !== "skip")
    .map((s) => s.key);

// Home's box order; other skill keys go between the two parts, in the order found.
const HEAD: StageKey[] = ["agent", FIRST_CHECKS, "code", "unslop", "app", "blast-radius"];
const TAIL: StageKey[] = ["checks", "pr", "merge"];
const homeRank = (k: StageKey) => (HEAD.includes(k) ? HEAD.indexOf(k) : TAIL.includes(k) ? 100 + TAIL.indexOf(k) : 50);

export type HomeBox = { key: StageKey; name: string; marks: { job: Job; badge: Badge }[]; flow: boolean };

/** Returns a box per stage of the jobs in the Open filter for Home, or a box per stage of all jobs if the Open filter is empty. A skip stage adds no box. A box holds each job in the Open filter that started and counts in that stage. A job counts in the stage that its job row names (`focus` of `stages()`). A done job that waits for its merge counts in PR. `flow` is true if a running job is in the box. */
export function homePipeline(state: State): HomeBox[] {
  const open = state.jobs.filter((j) => !finished(j));
  const rows = (open.length ? open : state.jobs).map((job) => ({ job, ...stages(state, job) }));
  const names = new Map<StageKey, string>();
  for (const r of rows) for (const s of r.stages) if (s.state !== "skip" && !names.has(s.key)) names.set(s.key, s.name);
  const at = (r: (typeof rows)[0]) => {
    if (finished(r.job) || r.badge === "wait" || r.badge === "todo") return null;
    const merge = r.stages.find((s) => s.key === "merge")!.state;
    return r.job.state === "done" && merge !== "done" && merge !== "skip" ? "pr" : r.focus;
  };
  return [...names.keys()]
    .sort((a, b) => homeRank(a) - homeRank(b))
    .map((key) => {
      const marks = rows
        .filter((r) => at(r) === key)
        .sort((a, b) => DESK_RANK[a.badge] - DESK_RANK[b.badge] || byNewest(a.job, b.job))
        .map((r) => ({ job: r.job, badge: r.badge }));
      return { key, name: names.get(key)!, marks, flow: marks.some((m) => m.job.state === "running") };
    });
}

const HALF_HOUR = 1800;
const DAY = 48 * HALF_HOUR;
// shortcut: 8 is RUN_MAX of bin/vibe, a fixed cap; read it from the state once it is a setting.
export const HEAT_MAX = 8;

/** Returns the heat strip of the 24 h before NOW. `cells`: 48 cells of 30 min, each with the average number of running jobs. `merges`: the time of each PR merged in the 24 h, one per PR as summary() counts them. `ticks`: 00:00, 06:00, 12:00 and 18:00 as a share of the width, none in the first 3 % or the last 7 % of the width. The run of a running job stops at NOW. A job with no start, or with no end and not running, counts 0. */
export function heat(state: State, now: number) {
  const start = now - DAY;
  const runs = state.jobs.flatMap((j) => {
    const end = j.state === "running" ? now : j.ended_at;
    return j.started_at !== null && end !== null ? [[j.started_at, end]] : [];
  });
  const cells = Array.from({ length: 48 }, (_, i) => {
    const from = start + i * HALF_HOUR;
    const to = from + HALF_HOUR;
    return { from, to, jobs: runs.reduce((n, [a, b]) => n + Math.max(0, Math.min(b, to) - Math.max(a, from)), 0) / HALF_HOUR };
  });
  const merges = new Map<string, number>();
  for (const j of state.jobs) if (j.merged_at !== null && j.merged_at > start && j.merged_at <= now && !merges.has(j.pr ?? j.id)) merges.set(j.pr ?? j.id, j.merged_at);
  const ticks = [0, 6, 12, 18]
    .map((h) => {
      const d = new Date(now * 1000);
      d.setHours(h, 0, 0, 0);
      if (d.getTime() > now * 1000) d.setDate(d.getDate() - 1);
      return { text: hhmm(d.getTime() / 1000), x: (d.getTime() / 1000 - start) / DAY };
    })
    .filter((t) => t.x >= 0.03 && t.x <= 0.93) // a label at an end would leave the strip or cover "now"
    .sort((a, b) => a.x - b.x);
  return { cells, merges: [...merges.values()].map((at) => ({ at, x: (at - start) / DAY })), ticks };
}

/** Returns the share of ink in percent for a heat cell. It is 0 for no job, rises linearly from 30 to 95 at HEAT_MAX jobs, and stays at 95 above that. */
export const heatShade = (jobs: number) => (jobs > 0 ? 30 + (65 * Math.min(jobs, HEAT_MAX)) / HEAT_MAX : 0);

/** A heat cell's hover text: `14:00 to 14:30 · 4.5 jobs`, or `· no job`. */
export function cellTitle(c: { from: number; to: number; jobs: number }) {
  const n = Math.max(0.1, Math.round(c.jobs * 10) / 10);
  return `${hhmm(c.from)} to ${hhmm(c.to)} · ${c.jobs > 0 ? plural(n, "job", "jobs") : "no job"}`;
}

/** Epoch seconds as local HH:MM. */
export function hhmm(t: number) {
  const d = new Date(t * 1000);
  return `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
}

const startOfDay = (now: number) => {
  const d = new Date(now * 1000);
  d.setHours(0, 0, 0, 0);
  return d.getTime() / 1000;
};

/** The counts of jobs that need you, run and wait, and of PRs merged today. Also the next recurring run, its caption and its tab text: `Dec 12`, `<n> invalid` or null. */
export function summary(state: State, now: number) {
  const needs = deskRepos(state, "open").reduce((n, g) => n + g.rows.filter((r) => NEEDS.includes(r.badge)).length, 0);
  const run = state.jobs.filter((j) => j.state === "running").length;
  const wait = state.jobs.filter((j) => j.state === "queued" || j.state === "staged").length;
  const today = startOfDay(now);
  const merged = new Set(state.jobs.filter((j) => (j.merged_at ?? 0) >= today).map((j) => j.pr ?? j.id)).size; // each job on a merged PR gets a merged marker
  const first = state.recurring
    .filter((r) => r.next_run && r.state !== "invalid")
    .sort((a, b) => (a.next_run! < b.next_run! ? -1 : a.next_run! > b.next_run! ? 1 : 0))[0];
  // Only an invalid row has no next run.
  const none = state.recurring.length ? plural(state.recurring.length, "recurring job is invalid", "recurring jobs are invalid") : "No recurring job";
  const ymd = first?.next_run?.split("-");
  return {
    needs,
    run,
    wait,
    merged,
    next: first ? `${first.job} (${repoName(first.repo)}) on ${first.next_run}` : none,
    nextLabel: first ? "Next recurring run" : "Recurring jobs",
    nextTab: ymd ? `${MONTHS[+ymd[1] - 1]} ${+ymd[2]}` : state.recurring.length ? `${state.recurring.length} invalid` : null,
  };
}

/** A duration in words: 10 min, 3 h, 2 d. */
function span(s: number) {
  const m = Math.max(1, Math.round(s / 60));
  return m < 60 ? `${m} min` : m < 48 * 60 ? `${Math.round(m / 60)} h` : `${Math.round(m / 1440)} d`;
}

/** The time in the job's id, such as 20261209-141000-…, as epoch seconds in local time. */
function created(job: Job) {
  const m = /^(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)(\d\d)-/.exec(job.id);
  return m ? new Date(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime() / 1000 : null;
}

/** The time words of a job row: merged, runs, ended, or queued since its id time; a queued review round gives no span. */
export function timeWords(job: Job, now: number) {
  if (job.merged_at) return `merged ${span(now - job.merged_at)} ago`;
  if (job.state === "running" && job.started_at) return `runs ${span(now - job.started_at)}`;
  if (job.ended_at) return `ended ${span(now - job.ended_at)} ago`;
  if (job.state === "queued" && job.started_at) return "queued";
  const at = created(job);
  return at === null ? "–" : `${stateWord(job.state).toLowerCase()} ${span(now - at)}`;
}

/** The Merge line in words. */
export function mergeWords(state: State, job: Job, now: number) {
  return job.state === "merged" && job.merged_at ? `Merged ${span(now - job.merged_at)} ago.` : mergeCase(state, job).words;
}

/** The second line of a job row: the stage name and the time; a queued, staged, merged, closed or archived job gives the time only. */
export function rowLine(state: State, job: Job, now: number) {
  const time = timeWords(job, now);
  // An archived row names no stage, because only JobView reads its note file.
  if (job.archived || ["queued", "staged", "merged", "closed"].includes(job.state)) return time[0].toUpperCase() + time.slice(1);
  const { stages: list, focus } = stages(state, job);
  return `${list.find((s) => s.key === focus)!.name} · ${time}`;
}
