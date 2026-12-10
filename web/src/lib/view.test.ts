import { describe, expect, it } from "vitest";
import type { Job } from "@/api";
import { NOW, PR_BODY, STATE } from "@/lib/fixture";
import { BABYSIT_PROMPT, babysitLink, evidenceFile, evidenceText, filterCount, finished, mergeLines, prParts, repos, stages, stateGroups, statusSentence, summary, summaryLine } from "@/lib/view";

const job = (id: string) => STATE.jobs.find((j) => j.id.endsWith(id))!;
const ids = (f: Parameters<typeof repos>[1]) => repos(STATE, f).flatMap((g) => g.rows.map((r) => r.job.id.replace(/^\d{8}-\d{6}-/, "")));

describe("summary", () => {
  it("says what runs and waits, what merged and failed today, and the next recurring run", () => {
    expect(summary(STATE, NOW)).toEqual(["2 jobs run · 2 wait", "1 PR merged today · 1 job failed today", "Next recurring run: proofread (thesis) on 2026-12-10"]);
    expect(summary({ ...STATE, jobs: [], recurring: [] }, NOW)).toEqual(["0 jobs run · 0 wait", "0 PRs merged today · 0 jobs failed today", "No recurring job"]);
  });

  it("counts a blocked job as a question, not as failed", () => {
    const blocked = { ...STATE, jobs: STATE.jobs.map((j) => (j.state === "failed" ? { ...j, state: "blocked" as const } : j)) };
    expect(summary(blocked, NOW)[1]).toBe("1 PR merged today · 0 jobs failed today");
  });
});

describe("filters", () => {
  it("call a job finished when archived, merged or closed", () => {
    expect(STATE.jobs.filter(finished).map((j) => j.state)).toEqual(["merged", "done"]);
    expect(finished({ ...job("docs"), state: "closed" } as Job)).toBe(true);
    expect(finished({ ...job("docs"), archived: true })).toBe(true);
  });

  it("count each filter: Running, Open, Finished", () => {
    expect((["running", "open", "finished"] as const).map((f) => filterCount(STATE, f))).toEqual([2, 8, 2]);
  });

  it("show only the filter's rows; a repo with none is left out; the count is the shown rows", () => {
    expect(repos(STATE, "running").map((g) => [g.name, g.rows.length])).toEqual([
      ["toolkit", 1],
      ["lab", 1],
    ]);
    expect(ids("finished")).toEqual(["toolkit-old", "toolkit-stale"]);
    expect(repos({ ...STATE, jobs: STATE.jobs.filter((j) => j.state !== "running") }, "running")).toEqual([]);
  });

  it("sort open rows by rank: failed, skipped, blocked; running; queued, staged; done; newest id first within a rank", () => {
    expect(ids("open")).toEqual(["lab-sweep", "lab-train", "toolkit-docs", "toolkit-ideas", "toolkit-hooks", "toolkit-lint", "toolkit-queue-ui", "thesis-intro"]);
    const g = repos(STATE, "open");
    expect(g.map((r) => r.name)).toEqual(["lab", "toolkit", "thesis"]);
    expect(g[1].rows[0]).toMatchObject({ meta: "docs", word: "Running", tone: "run" });
    expect(g[1].rows[4].meta).toBe("queue-ui · PR #250 · merge 1 of 2");
    const mixed: Job[] = (["done", "queued", "blocked", "running", "skipped"] as const).map((state, i) => ({ ...job("docs"), id: `2026120${i}-000000-toolkit-${state}`, state }));
    expect(repos({ ...STATE, jobs: mixed }, "open")[0].rows.map((r) => r.job.state)).toEqual(["skipped", "blocked", "running", "queued", "done"]);
  });
});

describe("the phone", () => {
  it("says the summary in one line", () => {
    expect(summaryLine(STATE, NOW)).toBe("2 jobs run · 2 wait · 1 PR merged today");
  });

  it("groups the open jobs by state: Needs you first; then the finished jobs", () => {
    const { groups, finished } = stateGroups(STATE);
    const short = (rows: { job: Job }[]) => rows.map((r) => r.job.id.replace(/^\d{8}-\d{6}-/, ""));
    expect(groups.map((g) => [g.name, short(g.rows)])).toEqual([
      ["Needs you", ["lab-sweep", "toolkit-lint", "toolkit-queue-ui", "thesis-intro"]],
      ["Running", ["toolkit-docs", "lab-train"]],
      ["Waits", ["toolkit-ideas", "toolkit-hooks"]],
    ]);
    expect(groups[0].rows.map((r) => [r.mark, r.tone, r.meta])).toEqual([
      ["x", "fail", "lab · Failed"],
      ["x", "fail", "toolkit · PR #251 · Checks failed (exit 1)"],
      ["help", "fail", "toolkit · PR #250 · Has a question"],
      ["check", "pass", "thesis · PR #31 · Waits for your merge"],
    ]);
    expect(groups[2].rows.map((r) => r.mark)).toEqual(["dashed", "clock"]);
    const checks = { kind: "merge" as const, id: job("intro").id, text: "PR #31 waits: checks", options: [] };
    const red = { ...STATE, needs_you: [checks], jobs: STATE.jobs.map((j) => (j === job("intro") ? { ...j, merge: { ...j.merge, mode: "auto" as const, blocks: ["checks"] } } : j)) };
    expect(stateGroups(red).groups[0].rows.find((r) => r.job.id === job("intro").id)).toMatchObject({ mark: "x", tone: "fail", meta: "thesis · PR #31 · Waits for a red check" });
    const conflict = { kind: "conflict" as const, id: job("intro").id, text: "PR #31: its conflict repair failed; merge it by hand", options: [] };
    expect(stateGroups({ ...STATE, needs_you: [conflict] }).groups[0].rows.find((r) => r.job === job("intro"))).toMatchObject({
      mark: "x",
      tone: "fail",
      meta: "thesis · PR #31 · its conflict repair failed; merge it by hand",
    });
    expect(short(finished)).toEqual(["toolkit-old", "toolkit-stale"]);
    const calm = { ...STATE, needs_you: [] };
    expect(stateGroups(calm).groups.map((g) => [g.name, g.rows.length])).toEqual([
      ["Needs you", 1],
      ["Running", 2],
      ["Waits", 2],
      ["Done", 3],
    ]);
  });
});

describe("the panel", () => {
  it("says one status sentence; red on failure", () => {
    expect(statusSentence(job("queue-ui"), [], STATE)).toEqual({ text: "Done. Checks passed. Merges after your answer.", fail: false });
    expect(statusSentence(job("lint"), STATE.needs_you.slice(1, 2), STATE)).toEqual({ text: "Done. Checks failed. Waits for a red check.", fail: true });
    expect(statusSentence(job("sweep"), [], STATE).fail).toBe(true);
    expect(statusSentence(job("intro"), [], STATE).text).toBe("Done. Waits for your merge.");
  });

  it("says what a queued job waits for: a free slot, a job's merge, or a job that ended without a merge", () => {
    const waits = (wait: string | null, waited?: Job["state"], pr: string | null = null, archived = false) => {
      const queued = { ...job("hooks"), wait };
      const jobs = waited ? STATE.jobs.map((j) => (j.id === wait ? { ...j, state: waited, pr, archived } : j)) : STATE.jobs;
      return statusSentence(queued, [], { ...STATE, jobs });
    };
    const docs = job("docs").id;
    const ended = { text: "Queued. Waits for docs, which ended without a merge.", fail: true };
    expect(waits(null)).toEqual({ text: "Queued. Waits for a free slot.", fail: false });
    expect(waits(docs)).toEqual({ text: "Queued. Waits for docs to merge.", fail: false });
    expect(waits(docs, "done", "https://github.com/me/toolkit/pull/1").text).toBe("Queued. Waits for docs to merge.");
    expect(waits(docs, "done").text).toBe("Queued. Waits for a free slot.");
    expect(waits(docs, "done", "https://github.com/me/toolkit/pull/1", true)).toEqual({ text: "Queued. Waits for a free slot.", fail: false }); // merged by hand, then archived
    expect(waits(docs, "done", "push failed")).toEqual(ended);
    expect(waits(docs, "done", "push failed", true)).toEqual(ended);
    for (const s of ["failed", "skipped", "blocked", "closed"] as const) expect(waits(docs, s)).toEqual(ended);
    expect(waits(docs, "merged").text).toBe("Queued. Waits for a free slot.");
    expect(waits("20261101-000000-toolkit-archived").text).toBe("Queued. Waits for a free slot.");
  });

  it("gives the merge lines", () => {
    expect(mergeLines(job("intro"))).toEqual(["manual · order 1 · no conflict", "Waits for your merge."]);
    expect(mergeLines(job("docs"))).toBeNull();
  });

  it("splits the PR text into Changed, Why, Trust and the details", () => {
    const p = prParts(PR_BODY);
    expect(p.fields.map((f) => f.label)).toEqual(["Changed", "Why", "Trust"]);
    expect(p.details).toBe("- `web/` builds into the page folder.");
  });

  it("opens a step row with its evidence: result line, log tail, its round's or the verify section", () => {
    const [agent, code, gate, pr] = job("queue-ui").steps;
    expect([agent, code, gate, pr, job("docs").steps[1]].map(evidenceFile)).toEqual(["result", "round-details.md", "gate.log", null, null]);
    expect(evidenceText(agent, "done: the page\nmore")).toBe("done: the page");
    const log = ["$ make", ...Array.from({ length: 25 }, (_, i) => `line ${i + 1}`)].join("\n") + "\n";
    expect(evidenceText(gate, log).split("\n")).toEqual(Array.from({ length: 20 }, (_, i) => `line ${i + 6}`));
    const details = "**R1** — 2 findings → 2 fixed\n\na.ts:3 bug → fixed\n\n**R2** — 0 findings\n\n**V** — pass\n\n    $ npm test\n";
    expect(evidenceText(code, details)).toBe("**R1** — 2 findings → 2 fixed\n\na.ts:3 bug → fixed");
    expect(evidenceText({ ...code, name: "app", dir: "x-verify" }, details)).toBe("**V** — pass\n\n    $ npm test");
    expect(evidenceText({ ...code, dir: "x-review3" }, details)).toBe(""); // R3 cut off: R1's findings are not its evidence
  });
});

describe("stages", () => {
  const of = (id: string, patch: Partial<Job> = {}) => stages(STATE, { ...job(id), ...patch });
  const at = (id: string, key: string, patch: Partial<Job> = {}) => of(id, patch).stages.find((s) => s.key === key)!;
  const step = (name: string, state: Job["steps"][0]["state"], dir: string | null, text = "") => ({ name, state, text, dir, cmd: "" });

  it("gives six stages in order", () => {
    expect(of("queue-ui").stages.map((s) => s.name)).toEqual(["Agent", "Review", "Verify", "Checks", "PR", "Merge"]);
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
    expect(blocked.stages[0].state).toBe("ask");
  });

  it("wait: a queued job; a stage whose next round waits for a slot", () => {
    expect(of("hooks").badge).toBe("wait");
    const between = [step("code 1", "done", "x-review1", "1 → 1 fixed"), step("unslop", "todo", null)];
    expect(at("queue-ui", "review", { steps: between }).state).toBe("wait");
  });

  it("todo: a staged job; a step not started", () => {
    expect(of("ideas").badge).toBe("todo");
    expect(at("docs", "checks")).toMatchObject({ state: "todo", label: "gate" });
    expect(at("docs", "pr").state).toBe("todo");
  });

  it("skip: a stage the job lacks; the merge of a report job", () => {
    expect(at("docs", "verify")).toMatchObject({ state: "skip", label: "", steps: [] });
    expect(at("docs", "review").state).toBe("skip");
    const report = { state: "done" as const, steps: [step("agent", "done", "x"), step("report", "done", "x")] };
    expect(at("hooks", "pr", report)).toMatchObject({ state: "done", label: "report" });
    expect(at("hooks", "merge", report).state).toBe("skip");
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
    expect(run(red, verify).stages.map((s) => s.state)).toEqual(["done", "skip", "done", "fail", "done", "skip"]);
    const agentRed = run({ ...red, needs_you: [{ ...red.needs_you[0], id: "x" }] }, [step("agent", "failed", "x"), step("gate", "failed", "x", "exit 1")]);
    expect(agentRed.stages[0].state).toBe("done");
    expect(agentRed.focus).toBe("checks");
    const verdict = [step("app", "failed", "x-verify", "fail: the page is blank"), step("gate", "failed", "x-verify", "exit 1")];
    expect(run(red, verdict).stages[2].state).toBe("fail");
    const push = [...verify.slice(0, 3), step("pr", "failed", "x-verify", "push failed")];
    expect(run(red, push).stages[4]).toMatchObject({ state: "fail", note: "push failed" });
  });

  it("keeps the agent's own end when the gate is red too: a question, exit 1, SIGKILL", () => {
    const steps = [step("agent", "failed", "x"), step("gate", "failed", "x", "exit 1")];
    const run = (text: string, state: Job["state"]) => {
      const x = { ...job("lint"), id: "x", state, steps };
      return stages({ ...STATE, jobs: [x], needs_you: [{ kind: "failed", id: "x", text, options: [] }] }, x);
    };
    expect(run("Keep the old API?", "blocked")).toMatchObject({ badge: "ask", focus: "agent" });
    expect(run("Keep the old API?", "blocked").stages[0].state).toBe("ask");
    expect(run("agent exit 1: boom", "failed")).toMatchObject({ focus: "agent" });
    expect(run("agent killed (SIGKILL): past its memory cap", "failed").stages[0].state).toBe("fail");
  });

  it("merges an earlier job on the branch with the newest one, never on its own", () => {
    const manual = { merge: { mode: "manual" as const, blocks: [], order: null, conflicts: [] } };
    const m1 = { ...job("intro"), ...manual };
    const m2 = { ...job("intro"), id: "20261209-150000-thesis-intro-m2", state: "running" as const, pr: null };
    const r = stages({ ...STATE, needs_you: [], jobs: [...STATE.jobs, m2] }, m1); // the merge pass writes no merge need for it
    expect(r.stages[5]).toMatchObject({ state: "todo", note: "with intro-m2" });
    expect(r.badge).toBe("done");
  });

  it("says no merge for a failed or blocked job with a PR, and for a done job with no PR", () => {
    expect(at("lint", "merge", { state: "failed", merge: { mode: "auto", blocks: [], order: null, conflicts: [] } })).toMatchObject({ state: "skip", note: "no merge: failed" });
    expect(at("lint", "merge", { state: "blocked" })).toMatchObject({ state: "skip", note: "no merge: has a question" });
    expect(at("lint", "merge", { pr: null, steps: [step("agent", "done", "x")] })).toMatchObject({ state: "skip", note: "no PR" });
    expect(at("docs", "merge").state).toBe("todo");
  });

  it("makes all review rounds one stage: rounds per step, each round's result", () => {
    const rounds = [step("agent", "done", "x"), step("code 1", "done", "x-review1", "3 → 3 fixed"), step("code 2", "running", "x-review2"), step("unslop", "todo", null)];
    expect(at("docs", "review", { steps: rounds })).toMatchObject({ state: "run", label: "code ×2 · unslop", note: "R1: 3 → 3 fixed" });
    expect(at("queue-ui", "review")).toMatchObject({ state: "done", label: "code ×1", note: "R1: 2 findings → 2 fixed" });
  });
});

describe("babysitLink", () => {
  const url = "https://claude.ai/code/session_01abc";
  it("links a live session: the app on a desk, the web on a phone", () => {
    expect(babysitLink({ url, state: "idle" }, false)).toEqual({ text: "Babysit session", href: "claude://claude.ai/code/session_01abc", live: true });
    expect(babysitLink({ url, state: "busy" }, true)).toEqual({ text: "Babysit session", href: url, live: true });
    expect(babysitLink({ url, state: "unknown" }, false).live).toBe(false);
  });

  it("offers a new session when none is recorded or it is gone; a phone copies the start prompt", () => {
    expect(babysitLink(null, false)).toEqual({ text: "New babysit session", href: `claude://code/new?q=${encodeURIComponent(BABYSIT_PROMPT)}` });
    expect(babysitLink({ url, state: "gone" }, true)).toEqual({ text: "New babysit session", href: "https://claude.ai/code", copy: BABYSIT_PROMPT });
  });
});
