import { describe, expect, it } from "vitest";
import type { Job, State } from "@/api";
import { JOB_FILE, NOW, PR_BODY, STATE } from "@/lib/fixture";
import { BABYSIT_PROMPT, babysitLink, cellTitle, configLines, deskRepos, evidenceFiles, evidenceText, filterCount, finished, heat, heatShade, homePipeline, mergeWords, nextMerge, prParts, rowLine, queuedWords, sourceParts, stageKeys, stages, summary, timeWords } from "@/lib/view";

const job = (id: string) => STATE.jobs.find((j) => j.id.endsWith(id))!;

describe("finished", () => {
  it("call a job finished when archived, merged or closed", () => {
    expect(STATE.jobs.filter(finished).map((j) => j.state)).toEqual(["merged", "done"]);
    expect(finished({ ...job("docs"), state: "closed" } as Job)).toBe(true);
    expect(finished({ ...job("docs"), archived: true })).toBe(true);
  });

});

describe("source", () => {
  const PR = "https://github.com/me/toolkit/pull/62";
  const PR250 = "https://github.com/me/toolkit/pull/250"; // the PR of queue-ui
  const withSource = (source: Job["source"], id?: string): Job => ({ ...job("hooks"), ...(id ? { id } : {}), source });
  const parts = (source: Job["source"], id?: string) => sourceParts(STATE, withSource(source, id));

  it("a fix and a conflict repair name the job they are for first, then the PR, and its number links to it", () => {
    expect(parts({ kind: "fix", ref: PR250 })).toEqual(["Fix of ", { job: job("queue-ui").id, text: "queue-ui" }, " on PR ", { href: PR250, text: "#250" }]);
    expect(parts({ kind: "repair", ref: PR250 })).toEqual(["Conflict repair of ", { job: job("queue-ui").id, text: "queue-ui" }, " on PR ", { href: PR250, text: "#250" }]);
  });

  it("a fix of a PR that no job in the state has names only the PR", () => {
    expect(parts({ kind: "fix", ref: PR })).toEqual(["Fix of PR ", { href: PR, text: "#62" }]);
    expect(parts({ kind: "repair", ref: PR })).toEqual(["Conflict repair of PR ", { href: PR, text: "#62" }]);
  });

  it("the newest older job on the PR is the fixed job", () => {
    const other = { ...job("queue-ui"), id: "20261209-120000-toolkit-queue-ui-2" };
    const state = { ...STATE, jobs: [...STATE.jobs, other] };
    expect(sourceParts(state, withSource({ kind: "fix", ref: PR250 }))?.[1]).toEqual({ job: other.id, text: "queue-ui-2" });
  });

  it("a job later than the fix is not its source", () => {
    const later = { ...job("queue-ui"), id: "20261209-150000-toolkit-queue-ui-3" };
    const state = { ...STATE, jobs: [...STATE.jobs, later] };
    expect(sourceParts(state, withSource({ kind: "fix", ref: PR250 }))?.[1]).toEqual({ job: job("queue-ui").id, text: "queue-ui" });
    expect(sourceParts(state, withSource({ kind: "fix", ref: PR250 }, "20261209-090000-toolkit-hooks"))).toEqual(["Fix of PR ", { href: PR250, text: "#250" }]);
  });

  it("a retry, a report fix and a recurring job name their ref as plain text, with no link", () => {
    const id = "20261209-100000-toolkit-queue-ui";
    expect(parts({ kind: "retry", ref: id })).toEqual([`Retry of `, id]);
    expect(parts({ kind: "report", ref: id })).toEqual([`Fix from report `, id]);
    expect(parts({ kind: "recurring", ref: "quality-review" })).toEqual(["Recurring job ", "quality-review"]);
  });

  it("a fix whose ref is no PR URL shows the ref as text; no source: no line", () => {
    expect(parts({ kind: "fix", ref: "push failed" })).toEqual(["Fix of PR ", "push failed"]);
    expect(parts(null)).toBeNull();
    expect(STATE.jobs.every((j) => j.source === null)).toBe(true);
  });
});

describe("the desk", () => {
  const names = (g: ReturnType<typeof deskRepos>[0]["rows"]) => g.map((r) => r.job.id.replace(/^\d{8}-\d{6}-/, ""));

  it("says what needs you, runs and waits, what merged today, and the next recurring run with its tab text", () => {
    expect(summary(STATE, NOW)).toEqual({ needs: 4, run: 2, wait: 2, merged: 1, next: "proofread (thesis) on 2026-12-10", nextLabel: "Next recurring run", nextTab: "Dec 10" });
    const fix = { ...job("old"), id: "20261209-090000-toolkit-old-fix" }; // a second job on PR #249 still counts as one PR
    expect(summary({ ...STATE, jobs: [...STATE.jobs, fix] }, NOW)).toMatchObject({ merged: 1 });
    expect(summary({ ...STATE, jobs: [], recurring: [] }, NOW)).toEqual({ needs: 0, run: 0, wait: 0, merged: 0, next: "No recurring job", nextLabel: "Recurring jobs", nextTab: null });
    const bad = { ...STATE.recurring[0], next_run: null, state: "invalid" as const };
    expect(summary({ ...STATE, recurring: [bad] }, NOW)).toMatchObject({ next: "1 recurring job is invalid", nextTab: "1 invalid" });
    expect(summary({ ...STATE, recurring: [bad, bad] }, NOW)).toMatchObject({ next: "2 recurring jobs are invalid", nextLabel: "Recurring jobs" });
    expect(summary({ ...STATE, recurring: [{ ...STATE.recurring[0], next_run: "2027-01-05" }] }, NOW).nextTab).toBe("Jan 5");
  });

  it("groups open jobs by repo name; rows by rank, newest first, with the pill word; merge order per repo", () => {
    const g = deskRepos(STATE, "open");
    expect(g.map((r) => [r.name, r.next])).toEqual([
      ["lab", "none"],
      ["thesis", "PR #31, by hand"],
      ["toolkit", "none"], // #250 waits for an answer, #251 for a red check
    ]);
    expect(names(g[2].rows)).toEqual(["toolkit-lint", "toolkit-queue-ui", "toolkit-docs", "toolkit-ideas", "toolkit-hooks"]);
    expect(g[2].rows.map((r) => r.badge)).toEqual(["fail", "ask", "run", "todo", "wait"]);
    expect(g[2].rows.map((r) => r.word)).toEqual(["Failed", "Needs you", "Running", "Staged", "Queued"]);
  });

  it("filters Running, Open and Archived; Archived is archived, merged or closed, newest first; a repo with none is left out", () => {
    expect(deskRepos(STATE, "running").map((g) => [g.name, names(g.rows)])).toEqual([
      ["lab", ["lab-train"]],
      ["toolkit", ["toolkit-docs"]],
    ]);
    expect((["running", "open", "archived"] as const).map((f) => filterCount(STATE, f))).toEqual([2, 8, 2]);
    const closed = { ...job("lint"), id: "20261130-090000-toolkit-closed", state: "closed" as const };
    const g = deskRepos({ ...STATE, jobs: [...STATE.jobs, closed] }, "archived");
    expect(g.map((r) => [r.name, names(r.rows)])).toEqual([["toolkit", ["toolkit-old", "toolkit-stale", "toolkit-closed"]]]); // newest first, not failed first
    expect(g[0].rows.map((r) => r.word)).toEqual(["Merged", "Done", "Closed"]);
    const retried = { ...job("lint"), id: "20261130-100000-toolkit-retried", state: "blocked" as const, archived: true }; // vibe queue retry archives it
    expect(deskRepos({ ...STATE, jobs: [...STATE.jobs, retried] }, "archived")[0].rows.find((r) => r.job === retried)).toMatchObject({ badge: "fail", word: "Blocked" });
  });

  const step = (name: string, state: Job["steps"][0]["state"], dir: string | null) => ({ name, state, text: "", dir, cmd: "" });
  const boxes = (s: State) => homePipeline(s).map((b) => [b.name, b.marks.map((m) => m.job.id.replace(/^\d{8}-\d{6}-/, ""))]);

  it("Home's pipeline: the union of the open jobs' stages in a fixed order; a job without a skill adds no skill box; skill keys keep the order found", () => {
    expect(homePipeline(STATE).map((b) => b.key)).toEqual(["agent", "code", "checks", "pr", "merge"]);
    const sweep = job("sweep"); // failed, no step: only Agent
    expect(stageKeys(STATE, sweep)).toEqual(["agent"]);
    expect(homePipeline({ ...STATE, jobs: [sweep] }).map((b) => b.key)).toEqual(["agent"]);
    const skills = (id: string, kinds: string[]) => ({ ...job("docs"), id, steps: [step("agent", "running", id), ...kinds.map((k) => step(k, "todo", null)), step("gate", "todo", null), step("pr", "todo", null)] });
    const two = [skills("20261209-140000-toolkit-a", ["zeta", "code", "alpha"]), skills("20261209-140100-toolkit-b", ["alpha", "unslop", "zeta"])];
    expect(homePipeline({ ...STATE, jobs: two }).map((b) => b.key)).toEqual(["agent", "code", "unslop", "zeta", "alpha", "checks", "pr", "merge"]);
    const done = STATE.jobs.filter(finished); // With no open job, the pipeline holds the union over all jobs and every box count is 0
    expect(homePipeline({ ...STATE, jobs: done }).map((b) => [b.key, b.marks.length])).toEqual([["agent", 0], ["pr", 0], ["merge", 0]]);
    expect(homePipeline({ ...STATE, jobs: [] })).toEqual([]);
  });

  it("Home's counts: a started job in its focus stage, a done job that waits for its merge in PR, a queued or staged job in no box; a running job makes the box flow", () => {
    expect(boxes(STATE)).toEqual([
      ["Agent", ["lab-sweep", "toolkit-docs", "lab-train"]],
      ["/code-review", []],
      ["Checks", []],
      ["PR", ["toolkit-lint", "toolkit-queue-ui", "thesis-intro"]], // A done job that waits for its merge counts in PR, not in Merge or Checks
      ["Merge", []],
    ]);
    expect(homePipeline(STATE).flatMap((b) => b.marks.map((m) => m.job.id))).not.toContain(job("hooks").id);
    expect(homePipeline(STATE).map((b) => b.flow)).toEqual([true, false, false, false, false]);
    const checking = { ...job("docs"), steps: [step("agent", "done", job("docs").id), step("gate", "running", job("docs").id), step("pr", "todo", null)] };
    const pipe = homePipeline({ ...STATE, jobs: STATE.jobs.map((j) => (j.id === checking.id ? checking : j)) });
    expect(pipe.find((b) => b.key === "checks")).toMatchObject({ flow: true, marks: [{ job: checking, badge: "run" }] });
  });

  it("Home's heat strip: the average running jobs per 30 min cell; the run of a running job stops now; one merge mark per PR; the ticks", () => {
    const h = heat(STATE, NOW);
    expect(h.cells).toHaveLength(48);
    expect(h.cells[47]).toMatchObject({ from: NOW - 1800, to: NOW });
    const half = (j: Partial<Job>) => heat({ ...STATE, jobs: [{ ...job("lint"), ...j }] }, NOW).cells.map((c) => c.jobs);
    // a job from 13:15 to 13:45 runs half of each of two cells
    expect(half({ started_at: NOW - 6300, ended_at: NOW - 4500 }).slice(43, 47)).toEqual([0, 0.5, 0.5, 0]);
    // the run of a running job stops now; a job with no end and not running counts 0
    expect(half({ state: "running", started_at: NOW - 900, ended_at: NOW - 5000 }).slice(46)).toEqual([0, 0.5]);
    expect(half({ state: "failed", started_at: NOW - 900, ended_at: null }).every((n) => n === 0)).toBe(true);
    expect(h.cells.slice(44).map((c) => c.jobs)).toEqual([2, 2, 1, (600 + 900) / 1800]); // Queue-ui and lint run in cells 44 and 45, lint runs in cell 46, and docs and lab-train run in cell 47
    expect(cellTitle(h.cells[44])).toBe("13:00 to 13:30 · 2 jobs");
    expect(cellTitle(h.cells[47])).toBe("14:30 to 15:00 · 0.8 jobs");
    expect(cellTitle(h.cells[0])).toBe("15:00 to 15:30 · no job");
    expect([0, 0.01, 4, 8, 12].map(heatShade)).toEqual([0, 30.08125, 62.5, 95, 95]);
    // two jobs on one merged PR give one mark; a merge before the window gives none
    const fix = { ...job("old"), id: "20261209-090000-toolkit-old-fix" };
    const early = { ...job("old"), id: "20261207-090000-toolkit-early", pr: "https://github.com/me/toolkit/pull/9", merged_at: NOW - 2 * 86400 };
    expect(heat({ ...STATE, jobs: [...STATE.jobs, fix, early] }, NOW).merges).toEqual([{ at: NOW - 7200, x: 22 / 24 }]);
    expect(h.ticks).toEqual([
      { text: "18:00", x: 3 / 24 },
      { text: "00:00", x: 9 / 24 },
      { text: "06:00", x: 15 / 24 },
      { text: "12:00", x: 21 / 24 },
    ]);
    expect(heat(STATE, NOW - 9000).ticks.map((t) => t.text)).toEqual(["18:00", "00:00", "06:00"]); // at 12:30, 12:00 is too near "now"
  });

  it("says the time and the merge in words", () => {
    expect(["queue-ui", "docs", "hooks", "ideas", "old", "intro"].map((id) => timeWords(job(id), NOW))).toEqual(["ended 1 h ago", "runs 10 min", "queued 50 min", "staged 40 min", "merged 2 h ago", "ended 26 h ago"]);
    expect(timeWords({ ...job("hooks"), started_at: NOW - 5 * 3600 }, NOW)).toBe("queued"); // a review round waits for a slot, so it shows no queue time
    expect(["queue-ui", "lint", "intro", "docs", "sweep", "old"].map((id) => mergeWords(STATE, job(id), NOW))).toEqual([
      "Merge 1 of 2. Waits for your answer.",
      "Merge 2 of 2. Waits for a red check.",
      "Merge 1 of 1. Waits for your merge.",
      "After the PR.",
      "No merge: failed.",
      "Merged 2 h ago.",
    ]);
  });
});

describe("the merge pass reads the newest job of a PR", () => {
  const ui = job("queue-ui");
  const follow = (patch: Partial<Job>): State => ({ ...STATE, jobs: [...STATE.jobs, { ...ui, id: "20261209-160000-toolkit-queue-ui-fix", ...patch }] });

  it("a failed job with a PR does not merge, though its merge file has no block", () => {
    const red = { ...ui, state: "failed" as const, merge: { mode: "auto" as const, blocks: [], order: null, conflicts: [] } };
    expect(mergeWords(STATE, red, NOW)).toBe("No merge: failed.");
    expect(stages(STATE, red).stages.find((s) => s.key === "merge")).toMatchObject({ state: "skip", note: "no merge: failed" });
  });

  it("a follow-up done on the same PR: the PR is once in the merge line, the older job merges with it", () => {
    const s = follow({ merge: { mode: "auto", blocks: [], order: 1, conflicts: [] } });
    expect(nextMerge(s, ui.repo)).toBe("PR #250");
    expect(mergeWords(s, ui, NOW)).toBe("Merges with queue-ui-fix.");
    expect(stages(s, ui).stages.find((s) => s.key === "merge")).toMatchObject({ state: "todo", note: "with queue-ui-fix" });
    expect(mergeWords(s, job("lint"), NOW)).toBe("Merge 2 of 2. Waits for a red check.");
  });

  it("a staged or failed follow-up with no PR: the merge pass still reads the older job", () => {
    const intro = job("intro");
    for (const state of ["staged", "failed"] as const) {
      const s = { ...STATE, jobs: [...STATE.jobs, { ...intro, id: "20261209-160000-thesis-intro-fix", state, pr: null }] };
      expect(stages(s, intro)).toMatchObject({ badge: "ask", focus: "merge" });
      expect(stages(s, intro).stages.find((s) => s.key === "merge")).toMatchObject({ state: "ask", note: "your merge" });
    }
  });

  it("a failed follow-up: the pass skips the PR; an archived one left the queue, so the pass reads the older job", () => {
    const intro = job("intro");
    const fix = { ...intro, id: "20261209-160000-thesis-intro-fix", merge: { mode: "manual" as const, blocks: [], order: null, conflicts: [] } };
    const failed = { ...STATE, jobs: [...STATE.jobs, { ...fix, state: "failed" as const }] };
    expect(stages(failed, intro).stages.find((s) => s.key === "merge")).toMatchObject({ state: "skip", note: "no merge: intro-fix failed" });
    expect(nextMerge(failed, intro.repo)).toBe("none");
    const archived = { ...STATE, jobs: [...STATE.jobs, { ...fix, state: "done" as const, archived: true }] };
    expect(stages(archived, intro).stages.find((s) => s.key === "merge")).toMatchObject({ state: "ask", note: "your merge" });
    expect(nextMerge(archived, intro.repo)).toBe("PR #31, by hand");
  });

  it("an archived job with an open PR: the runner does not merge it", () => {
    const old = { ...job("intro"), archived: true };
    const calm = { ...STATE, needs_you: [] }; // the needs-you list holds only jobs in the queue
    expect(stages(calm, old)).toMatchObject({ badge: "done" });
    expect(stages(STATE, old).stages.find((s) => s.key === "merge")).toMatchObject({ state: "skip", note: "archived: no runner merge" });
    expect(mergeWords(STATE, old, NOW)).toBe("Archived: the runner does not merge it.");
  });

  it("a running follow-up on the branch: the older job merges with it", () => {
    const s = follow({ state: "running", pr: null, merge: { mode: "auto", blocks: [], order: null, conflicts: [] } });
    expect(stages(s, ui).stages.find((s) => s.key === "merge")).toMatchObject({ state: "todo", note: "with queue-ui-fix" });
    expect(nextMerge(s, ui.repo)).toBe("none");
    expect(mergeWords(s, job("lint"), NOW)).toBe("Merge 1 of 1. Waits for a red check."); // its rank, not the stale order 2
  });

  it("a merged follow-up on the same PR, archived: the older job is out of the line, its PR merged", () => {
    const s = follow({ state: "merged", archived: true, merge: { mode: "auto", blocks: [], order: null, conflicts: [] } });
    const solo = { ...s, jobs: s.jobs.filter((j) => j !== job("lint")) };
    expect(nextMerge(solo, ui.repo)).toBe("none");
    expect(mergeWords(solo, ui, NOW)).toBe("Merged with queue-ui-fix.");
    expect(stages({ ...solo, needs_you: [] }, ui)).toMatchObject({ badge: "done" });
    expect(stages(solo, ui).stages.find((s) => s.key === "merge")).toMatchObject({ state: "done", label: "merged", note: "with queue-ui-fix" });
  });

  it("a PR that conflicts with an earlier PR waits for its merge; a conflict with main waits for a repair", () => {
    const b = { ...job("queue-ui"), merge: { mode: "auto" as const, blocks: [], order: null, conflicts: [job("lint").id + "-review1"] } };
    const s = { ...STATE, jobs: STATE.jobs.map((j) => (j.id === b.id ? b : j)), needs_you: [] };
    const lint = { ...job("lint"), steps: [...job("lint").steps, { name: "code 1", state: "done" as const, text: "", dir: job("lint").id + "-review1", cmd: "" }] };
    const s2 = { ...s, jobs: s.jobs.map((j) => (j.id === lint.id ? lint : j)) };
    expect(mergeWords(s2, b, NOW)).toBe("Waits for the merge of lint, which it conflicts with.");
    expect(stages(s2, b).stages.find((s) => s.key === "merge")).toMatchObject({ state: "wait", label: "", note: "the merge of lint, which it conflicts with" });
    const m = { ...b, merge: { ...b.merge, conflicts: ["main"] } };
    expect(mergeWords(s2, m, NOW)).toBe("Waits for a conflict repair.");
  });

  it("names as next merge only a PR with no block but manual: the merge pass skips a blocked PR", () => {
    const s = {
      ...STATE,
      jobs: STATE.jobs.map((j) => (j === ui ? { ...j, merge: { ...j.merge, blocks: [], order: 2 } } : j === job("lint") ? { ...j, merge: { ...j.merge, order: 1 } } : j)),
    };
    expect(nextMerge(s, ui.repo)).toBe("PR #250");
  });

  it("a missed PR is no failure once a later job on the branch has a PR line", () => {
    const a = { ...ui, id: "20261209-090000-toolkit-queue-ui", pr: "push failed", steps: [ui.steps[0], { ...ui.steps[3], state: "failed" as const, text: "push failed" }] };
    const alone = { ...STATE, needs_you: [], jobs: [...STATE.jobs.filter((j) => j !== ui), a] };
    expect(stages(alone, a)).toMatchObject({ badge: "fail" });
    const later = { ...alone, jobs: [...alone.jobs, ui] };
    expect(stages(later, a)).toMatchObject({ badge: "done" });
    expect(stages(later, a).stages.find((s) => s.key === "pr")).toMatchObject({ state: "skip", note: "in the job of 9 Dec 10:00" }); // the jobs share a branch and a short id, so the time names the other job
  });
});

describe("the job rows", () => {
  it("gives a row's second line: the stage name and the time, or the time only for a queued, staged, merged or closed job", () => {
    expect(rowLine(STATE, job("lint"), NOW)).toBe("Checks · ended 30 min ago");
    expect(rowLine(STATE, job("docs"), NOW)).toBe("Agent · runs 10 min");
    expect(rowLine(STATE, job("hooks"), NOW)).toBe("Queued 50 min");
    expect(rowLine(STATE, job("old"), NOW)).toBe("Merged 2 h ago");
    const red = { ...job("lint"), state: "failed" as const, archived: true }; // its note, not a needs-you item, holds the red check
    expect(rowLine({ ...STATE, needs_you: [] }, red, NOW)).toBe("Ended 30 min ago");
  });
});

describe("the panel", () => {
  it("says what a queued job waits for: a free slot, a job's merge, or a job that ended without a merge", () => {
    const waits = (wait: string | null, waited?: Job["state"], pr: string | null = null, archived = false) => {
      const queued = { ...job("hooks"), wait };
      const jobs = waited ? STATE.jobs.map((j) => (j.id === wait ? { ...j, state: waited, pr, archived } : j)) : STATE.jobs;
      return queuedWords({ ...STATE, jobs }, queued);
    };
    const docs = job("docs").id;
    const ended = "Queued. Waits for docs, which ended without a merge.";
    expect(waits(null)).toBe("Queued. Waits for a free slot.");
    expect(waits(docs)).toBe("Queued. Waits for docs to merge.");
    expect(waits(docs, "done", "https://github.com/me/toolkit/pull/1")).toBe("Queued. Waits for docs to merge.");
    expect(waits(docs, "done")).toBe("Queued. Waits for a free slot.");
    expect(waits(docs, "done", "https://github.com/me/toolkit/pull/1", true)).toBe("Queued. Waits for a free slot."); // merged by hand, then archived
    const old = { ...job("docs"), state: "done" as const, pr: "https://github.com/me/toolkit/pull/1", archived: true };
    const fixed = (state: Job["state"], agent: "todo" | "done" | "failed", wait: string | null = null) => {
      const fix = { ...job("docs"), id: "20261209-235959-toolkit-docs", state, wait, steps: [{ ...job("docs").steps[0], state: agent }] };
      return queuedWords({ ...STATE, jobs: [old, fix] }, { ...job("hooks"), wait: docs });
    };
    expect(fixed("queued", "todo")).toBe("Queued. Waits for docs to merge."); // archived, but a fix job keeps it waiting
    expect(fixed("failed", "done")).toBe("Queued. Waits for docs to merge."); // its review round failed
    expect(fixed("failed", "failed")).toBe("Queued. Waits for a free slot.");
    expect(fixed("queued", "todo", job("hooks").id)).toBe("Queued. Waits for a free slot."); // it waits too, so it does not count
    expect(waits(docs, "done", "push failed")).toBe(ended);
    expect(waits(docs, "done", "push failed", true)).toBe(ended);
    for (const s of ["failed", "skipped", "blocked", "closed"] as const) expect(waits(docs, s)).toBe(ended);
    expect(waits(docs, "merged")).toBe("Queued. Waits for a free slot.");
    expect(waits("20261101-000000-toolkit-archived")).toBe("Queued. Waits for a free slot.");
  });

  it("splits the PR text into Changed, Why, Trust and the details", () => {
    const p = prParts(PR_BODY);
    expect(p.fields.map((f) => f.label)).toEqual(["Changed", "Why", "Trust"]);
    expect(p.details).toBe("- `web/` builds into the page folder.");
  });

  it("opens a step row with its evidence: result line, log tail, its round's or the verify section", () => {
    const [agent, code, gate, pr] = job("queue-ui").steps;
    expect([agent, code, gate, pr, job("docs").steps[1]].map(evidenceFiles)).toEqual([["result"], ["round-details.md"], ["gate.log"], [], []]);
    expect(evidenceFiles({ ...agent, name: "first-checks" })).toEqual(["gate-agent.log", "check-agent.log"]);
    expect(evidenceText(agent, "done: the page\nmore")).toBe("done: the page");
    const log = ["$ make", ...Array.from({ length: 25 }, (_, i) => `line ${i + 1}`)].join("\n") + "\n";
    expect(evidenceText(gate, log).split("\n")).toEqual(Array.from({ length: 20 }, (_, i) => `line ${i + 6}`));
    const details = "**R1** — 2 findings → 2 fixed\n\na.ts:3 bug → fixed\n\n**R2** — 0 findings\n\n**V** — pass\n\n    $ npm test\n";
    expect(evidenceText(code, details)).toBe("**R1** — 2 findings → 2 fixed\n\na.ts:3 bug → fixed");
    expect(evidenceText({ ...code, name: "app", dir: "x-verify" }, details)).toBe("**V** — pass\n\n    $ npm test");
    expect(evidenceText({ ...code, dir: "x-review3" }, details)).toBe(""); // R3 cut off: R1's findings are not its evidence
    const report = { ...agent, name: "report" };
    expect(evidenceFiles(report)).toEqual(["report.md"]);
    expect(evidenceText(report, "# Report\n\n- a finding\n")).toBe("# Report\n\n- a finding");
  });
});

describe("stages", () => {
  const of = (id: string, patch: Partial<Job> = {}) => stages(STATE, { ...job(id), ...patch });
  const at = (id: string, key: string, patch: Partial<Job> = {}) => of(id, patch).stages.find((s) => s.key === key)!;
  const step = (name: string, state: Job["steps"][0]["state"], dir: string | null, text = "") => ({ name, state, text, dir, cmd: "" });

  it("gives Agent, a box per skill in step order, Checks, PR and Merge", () => {
    expect(of("queue-ui").stages.map((s) => s.name)).toEqual(["Agent", "/code-review", "Checks", "PR", "Merge"]);
    const all = [step("agent", "done", "x"), step("code 1", "done", "x-review1"), step("unslop", "done", "x-review1"), step("blast-radius", "done", "x-verify"), step("app", "done", "x-verify")];
    expect(of("queue-ui", { steps: all }).stages.map((s) => [s.key, s.name])).toEqual([
      ["agent", "Agent"],
      ["code", "/code-review"],
      ["unslop", "/unslop"],
      ["blast-radius", "/blast-radius"],
      ["app", "/verify-*"],
      ["checks", "Checks"],
      ["pr", "PR"],
      ["merge", "Merge"],
    ]);
    expect(of("sweep").stages.map((s) => s.key)).toEqual(["agent", "checks", "pr", "merge"]); // a skill the job lacks gets no box
  });

  it("done: the step passed; a merged job", () => {
    expect(at("queue-ui", "agent")).toMatchObject({ state: "done", label: "opus · high" });
    expect(at("queue-ui", "pr")).toMatchObject({ state: "done", label: "#250" });
    expect(of("old")).toMatchObject({ badge: "done", focus: "merge" });
    expect(at("old", "merge")).toMatchObject({ state: "done", label: "merged" });
  });

  it("run: the job runs; it opens on the running stage", () => {
    expect(of("docs")).toMatchObject({ badge: "run", focus: "agent" });
    expect(at("docs", "agent").state).toBe("run");
  });

  it("fail: a failed step, a red check, a failed job", () => {
    const noCommits = { ...job("lint"), id: "20261209-111000-toolkit-nocommits", pr: null, merge: { mode: "auto" as const, blocks: [], order: null, conflicts: [] } };
    expect(stages(STATE, noCommits)).toMatchObject({ badge: "done", focus: "checks" }); // its red gate is a note, not a needs-you item
    expect(summary({ ...STATE, jobs: [...STATE.jobs, noCommits] }, NOW).needs).toBe(summary(STATE, NOW).needs);
    expect(of("lint")).toMatchObject({ badge: "fail", focus: "checks" });
    expect(at("lint", "checks")).toMatchObject({ state: "fail", label: "gate", note: "exit 1" });
    expect(at("lint", "merge")).toMatchObject({ state: "fail", label: "2 of 2", note: "a red check" });
    expect(of("sweep").badge).toBe("fail");
    expect(at("old", "merge", { state: "closed" }).state).toBe("fail");
  });

  it("ask: a needs-you line, a merge by hand, a question", () => {
    expect(of("queue-ui")).toMatchObject({ badge: "ask", focus: "merge" });
    expect(at("queue-ui", "merge")).toMatchObject({ state: "ask", label: "1 of 2", note: "your answer" });
    expect(at("intro", "merge")).toMatchObject({ state: "ask", label: "manual", note: "your merge" });
    const blocked = of("sweep", { state: "blocked", steps: [step("agent", "failed", "x")] });
    expect(blocked).toMatchObject({ badge: "ask", focus: "agent" });
    expect(blocked.stages.find((s) => s.key === "agent")!.state).toBe("ask");
  });

  it("an archived blocked job has no open question", () => {
    const retried = { state: "blocked" as const, archived: true, steps: [step("agent", "failed", "x")] };
    expect(of("sweep", retried)).toMatchObject({ badge: "fail", focus: "agent" });
    expect(at("sweep", "agent", retried).state).toBe("fail");
  });

  it("wait: a queued job; a stage whose next round waits for a slot", () => {
    expect(of("hooks").badge).toBe("wait");
    const between = [step("code 1", "done", "x-review1", "1 → 1 fixed"), step("code 2", "todo", "x-review2")];
    expect(at("queue-ui", "code", { steps: between }).state).toBe("wait");
  });

  it("todo: a staged job; a step not started", () => {
    expect(of("ideas").badge).toBe("todo");
    expect(at("docs", "checks")).toMatchObject({ state: "todo", label: "gate" });
    expect(at("docs", "pr").state).toBe("todo");
  });

  it("skip: a check the job lacks; the merge of a report job", () => {
    expect(at("sweep", "checks")).toMatchObject({ state: "skip", label: "", steps: [] });
    const report = { state: "done" as const, steps: [step("agent", "done", "x"), step("report", "done", "x")] };
    expect(at("hooks", "pr", report)).toMatchObject({ state: "done", label: "report" });
    expect(at("hooks", "merge", report).state).toBe("skip");
    const running = { ...job("hooks"), state: "running" as const, steps: [step("agent", "running", "x"), step("report", "todo", null)] };
    expect(mergeWords(STATE, running, NOW)).toBe("No PR: the job writes a report.");
  });

  it("asks for a running or queued job with a needs-you line", () => {
    const line = { kind: "line" as const, id: `${job("docs").id}:1`, text: "Keep the old API?", options: ["yes", "no"] };
    expect(stages({ ...STATE, needs_you: [line] }, job("docs")).badge).toBe("ask");
    expect(stages({ ...STATE, needs_you: [{ ...line, id: job("hooks").id }] }, job("hooks")).badge).toBe("ask");
  });

  it("asks for a manual merge before the merge pass writes its blocks", () => {
    const manual = { merge: { mode: "manual" as const, blocks: [], order: null, conflicts: [] } };
    expect(at("intro", "merge", manual)).toMatchObject({ state: "ask", label: "manual", note: "your merge" });
    expect(of("intro", manual).badge).toBe("ask");
  });

  it("opens a red gate on Checks: the dir it failed passed its own step", () => {
    const end = (text: string) => ({ ...STATE, needs_you: [{ kind: "failed" as const, id: "x-verify", text, options: [] }] });
    const red = end("check failed after repair: gate exit 1");
    const run = (st: typeof STATE, steps: Job["steps"], state: Job["state"] = "failed") => {
      const x = { ...job("lint"), id: "x", state, steps };
      return stages({ ...st, jobs: [x] }, x);
    };
    const verify = [step("agent", "done", "x"), step("blast-radius", "failed", "x-verify", "pass"), step("gate", "failed", "x-verify", "exit 1"), step("pr", "done", "x-verify")];
    expect(run(red, verify).focus).toBe("checks");
    expect(run(red, verify).stages.map((s) => s.state)).toEqual(["done", "done", "fail", "done", "skip"]);
    const agentRed = run({ ...red, needs_you: [{ ...red.needs_you[0], id: "x" }] }, [step("agent", "failed", "x"), step("gate", "failed", "x", "exit 1")]);
    expect(agentRed.stages.find((s) => s.key === "agent")!.state).toBe("done");
    expect(agentRed.focus).toBe("checks");
    const first = run({ ...red, needs_you: [{ ...red.needs_you[0], id: "x" }] }, [step("agent", "failed", "x"), step("first-checks", "failed", "x", "gate exit 1 after a repair")]);
    expect(first.focus).toBe("first-checks");
    expect(first.stages.map((s) => s.state).slice(0, 3)).toEqual(["done", "fail", "skip"]); // no review, so the `checks` stage is skipped
    const verdict = [step("app", "failed", "x-verify", "fail: the page is blank"), step("gate", "failed", "x-verify", "exit 1")];
    expect(run(red, verdict).stages.find((s) => s.key === "app")!.state).toBe("fail");
    const push = [...verify.slice(0, 3), step("pr", "failed", "x-verify", "push failed")];
    expect(run(red, push).stages.find((s) => s.key === "pr")).toMatchObject({ state: "fail", note: "push failed" });
  });

  it("reads the red check of an archived job from its note: it has no needs-you item", () => {
    const x = { ...job("lint"), id: "x", state: "merged" as const, archived: true, steps: [step("agent", "failed", "x"), step("gate", "failed", "x", "exit 1")] };
    const st = { ...STATE, jobs: [x], needs_you: [] };
    expect(stages(st, x).stages.find((s) => s.key === "agent")!.state).toBe("fail");
    expect(stages(st, x, "check failed after repair: gate exit 1").stages.map((s) => s.state).slice(0, 2)).toEqual(["done", "fail"]);
    expect(stages(st, x, "agent exit 1: boom").stages.find((s) => s.key === "agent")!.state).toBe("fail");
  });

  it("keeps the agent's own end when the gate is red too: a question, exit 1, SIGKILL", () => {
    const steps = [step("agent", "failed", "x"), step("gate", "failed", "x", "exit 1")];
    const run = (text: string, state: Job["state"]) => {
      const x = { ...job("lint"), id: "x", state, steps };
      return stages({ ...STATE, jobs: [x], needs_you: [{ kind: "failed", id: "x", text, options: [] }] }, x);
    };
    expect(run("Keep the old API?", "blocked")).toMatchObject({ badge: "ask", focus: "agent" });
    expect(run("Keep the old API?", "blocked").stages.find((s) => s.key === "agent")!.state).toBe("ask");
    expect(run("agent exit 1: boom", "failed")).toMatchObject({ focus: "agent" });
    expect(run("agent killed (SIGKILL): past its memory cap", "failed").stages.find((s) => s.key === "agent")!.state).toBe("fail");
  });

  it("merges an earlier job on the branch with the newest one, never on its own", () => {
    const manual = { merge: { mode: "manual" as const, blocks: [], order: null, conflicts: [] } };
    const m1 = { ...job("intro"), ...manual };
    const m2 = { ...job("intro"), id: "20261209-150000-thesis-intro-m2", state: "running" as const, pr: null };
    const r = stages({ ...STATE, needs_you: [], jobs: [...STATE.jobs, m2] }, m1); // the merge pass writes no merge need for it
    expect(r.stages.find((s) => s.key === "merge")).toMatchObject({ state: "todo", note: "with intro-m2" });
    expect(r.badge).toBe("done");
  });

  it("names a later job on the same branch by its title, or by its time on the same title", () => {
    const titled = { ...job("intro"), id: "20261209-160000-thesis-intro", state: "failed" as const, title: "agent(intro): the second milestone" };
    expect(mergeWords({ ...STATE, needs_you: [], jobs: [...STATE.jobs, titled] }, job("intro"), NOW)).toBe('No merge: "agent(intro): the second milestone" failed.');
    const fix = { ...job("intro"), id: "20261209-160000-thesis-intro", state: "failed" as const };
    const st = { ...STATE, needs_you: [], jobs: [...STATE.jobs, fix] };
    expect(mergeWords(st, job("intro"), NOW)).toBe("No merge: the job of 9 Dec 16:00 failed.");
    expect(stages(st, job("intro")).stages.find((s) => s.key === "merge")!.note).toBe("no merge: the job of 9 Dec 16:00 failed");
    const queued = { ...fix, state: "queued" as const, wait: job("intro").id, pr: null };
    expect(queuedWords({ ...st, jobs: [...STATE.jobs, queued] }, queued)).toBe("Queued. Waits for the job of 8 Dec 09:00 to merge.");
  });

  it("says no merge for an earlier job whose later job on the PR failed or is blocked", () => {
    const m2 = { ...job("intro"), id: "20261209-150000-thesis-intro-m2", state: "failed" as const };
    const st = { ...STATE, needs_you: [], jobs: [...STATE.jobs, m2] };
    expect(stages(st, job("intro")).stages.find((s) => s.key === "merge")).toMatchObject({ state: "skip", note: "no merge: intro-m2 failed" });
    expect(mergeWords(st, job("intro"), NOW)).toBe("No merge: intro-m2 failed.");
    const blocked = { ...STATE, needs_you: [], jobs: [...STATE.jobs, { ...m2, state: "blocked" as const }] };
    expect(mergeWords(blocked, job("intro"), NOW)).toBe("No merge: intro-m2 has a question.");
  });

  it("says no merge for a failed or blocked job with a PR, and for a done job with no PR", () => {
    expect(at("lint", "merge", { state: "failed", merge: { mode: "auto", blocks: [], order: null, conflicts: [] } })).toMatchObject({ state: "skip", note: "no merge: failed" });
    expect(at("lint", "merge", { state: "blocked" })).toMatchObject({ state: "skip", note: "no merge: has a question" });
    expect(at("lint", "merge", { pr: null, steps: [step("agent", "done", "x")] })).toMatchObject({ state: "skip", note: "no PR" });
    expect(at("docs", "merge").state).toBe("todo");
  });

  it("marks the shared verdict of app and blast-radius; a repo with no verify skill gives /verify-* no run", () => {
    const both = [step("agent", "done", "x"), step("app", "failed", "x-verify", "fail"), step("blast-radius", "failed", "x-verify", "fail")];
    expect(of("queue-ui", { steps: both }).stages.filter((s) => s.key === "app" || s.key === "blast-radius").map((s) => [s.state, s.label])).toEqual([
      ["fail", "shared verdict"],
      ["fail", "shared verdict"],
    ]);
    const none = [step("agent", "done", "x"), step("app", "done", "x-verify", "pass, no verify skill"), step("blast-radius", "done", "x-verify", "pass, no verify skill")];
    expect(at("queue-ui", "app", { steps: none })).toMatchObject({ state: "skip", label: "", note: "no verify skill" });
    expect(at("queue-ui", "blast-radius", { steps: none })).toMatchObject({ state: "done", label: "1 round" });
  });

  it("gives a skill box its round count and each round's result", () => {
    const rounds = [step("agent", "done", "x"), step("code 1", "done", "x-review1", "3 → 3 fixed"), step("code 2", "running", "x-review2"), step("unslop", "todo", null)];
    expect(at("docs", "code", { steps: rounds })).toMatchObject({ state: "run", label: "2 rounds", note: "R1: 3 → 3 fixed" });
    expect(at("docs", "unslop", { steps: rounds })).toMatchObject({ state: "todo", label: "" });
    expect(at("queue-ui", "code")).toMatchObject({ state: "done", label: "1 round", note: "R1: 2 findings → 2 fixed" });
    const queued = [step("agent", "done", "x"), step("code 1", "done", "x-review1"), step("code 2", "todo", "x-review2")];
    expect(at("hooks", "code", { steps: queued }).label).toBe("1 round"); // a queued round has a dir, but it did not run
  });
});

describe("babysitLink", () => {
  const url = "https://claude.ai/code/session_01abc";
  it("links a live session: the app on a desk, the web on a phone", () => {
    expect(babysitLink({ url, state: "idle" }, false)).toEqual({ text: "Babysit session", href: "claude://claude.ai/code/session_01abc", dot: "idle" });
    expect(babysitLink({ url, state: "busy" }, true)).toEqual({ text: "Babysit session", href: url, dot: "busy" });
    expect(babysitLink({ url, state: "unknown" }, false).dot).toBe("unknown");
  });

  it("offers a new session when none is recorded or it is gone; a phone copies the start prompt", () => {
    expect(babysitLink(null, false)).toEqual({ text: "New babysit session", href: `claude://code/new?q=${encodeURIComponent(BABYSIT_PROMPT)}` });
    expect(babysitLink({ url, state: "gone" }, true)).toEqual({ text: "New babysit session", href: "https://claude.ai/code", copy: BABYSIT_PROMPT });
  });
});

describe("configLines", () => {
  it("keeps each key=value line in file order and splits at the first =", () => {
    expect(configLines(JOB_FILE).map((l) => l.key)).toEqual(["repo", "branch", "model", "effort", "after", "check"]);
    expect(configLines(JOB_FILE).at(-1)!.value).toBe('test "$(wc -l <README.md)" -lt 120');
    expect(configLines("a=\n\n=x\nno key\nb=1=2")).toEqual([{ key: "a", value: "" }, { key: "b", value: "1=2" }]);
  });
});
