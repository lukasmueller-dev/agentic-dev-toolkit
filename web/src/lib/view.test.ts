import { describe, expect, it } from "vitest";
import { LAST, NOW, PR_BODY, STATE } from "@/lib/fixture";
import { dropVerb, mergeLines, needRows, needsHeading, prParts, repos, since, statusSentence, summary } from "@/lib/view";

const job = (id: string) => STATE.jobs.find((j) => j.id.endsWith(id))!;

describe("needs-you rows", () => {
  it("label each kind, find the job of a line or a step dir, and name repo / branch", () => {
    const rows = needRows(STATE);
    expect(rows.map((r) => [r.label, r.where, r.line])).toEqual([
      ["Question", "toolkit / queue-ui", "2"],
      ["Failed", "toolkit / lint", null],
      ["Waits for a merge", "thesis / intro", null],
    ]);
    expect(needRows({ ...STATE, needs_you: [{ kind: "failed", id: "20261209-100000-toolkit-queue-ui-review1", text: "x", options: [] }] })[0].job?.id).toBe(
      "20261209-100000-toolkit-queue-ui",
    );
  });

  it("count in the heading", () => {
    expect([0, 1, 3].map(needsHeading)).toEqual(["Nothing needs you", "1 thing needs you", "3 things need you"]);
  });
});

describe("summary", () => {
  it("says what runs and waits, what merged and failed today, and the next recurring run", () => {
    expect(summary(STATE, NOW)).toEqual(["1 job runs · 2 wait", "1 PR merged today · 1 job failed today", "Next recurring run: proofread (thesis) on 2026-12-10"]);
    expect(summary({ ...STATE, jobs: [], recurring: [] }, NOW)).toEqual(["0 jobs run · 0 wait", "0 PRs merged today · 0 jobs failed today", "No recurring job"]);
  });
});

describe("since your last visit", () => {
  it("lists merged and failed jobs and counts new lines after the last visit", () => {
    const s = since(STATE, LAST);
    expect(s.merged.map((j) => j.title)).toEqual(["feat(vibe): state JSON"]);
    expect(s.failed.map((j) => j.title)).toEqual(["Sweep the learning rate"]);
    expect(s.newLines).toBe(1);
  });

  it("counts a blocked job as a question, not as failed", () => {
    const blocked = { ...STATE, jobs: STATE.jobs.map((j) => (j.state === "failed" ? { ...j, state: "blocked" as const } : j)) };
    expect(since(blocked, LAST).failed).toEqual([]);
    expect(summary(blocked, NOW)[1]).toBe("1 PR merged today · 0 jobs failed today");
  });

  it("counts nothing that ended before it", () => {
    expect(since(STATE, NOW)).toEqual({ merged: [], failed: [], newLines: 0 });
  });

  it("counts all of the state with no visit before", () => {
    expect(since(STATE, null).merged).toHaveLength(1);
  });
});

describe("repos and the panel", () => {
  it("group by repo without merged jobs; meta is id, PR and merge place", () => {
    const g = repos(STATE);
    expect(g.map((r) => [r.name, r.rows.length])).toEqual([
      ["toolkit", 5],
      ["thesis", 1],
      ["lab", 1],
    ]);
    expect(g[0].rows[0].meta).toBe("queue-ui · PR #250 · merge 1 of 2");
    expect(g[0].rows[2]).toMatchObject({ meta: "docs", word: "Running", tone: "run" });
  });

  it("say one status sentence; red on failure", () => {
    expect(statusSentence(job("queue-ui"), [])).toEqual({ text: "Done. Checks passed. Merges after your answer.", fail: false });
    expect(statusSentence(job("lint"), STATE.needs_you.slice(1, 2))).toEqual({ text: "Done. Checks failed. Waits for a red check.", fail: true });
    expect(statusSentence(job("sweep"), []).fail).toBe(true);
    expect(statusSentence(job("intro"), []).text).toBe("Done. Waits for your merge.");
  });

  it("give the merge lines and the Drop route", () => {
    expect(mergeLines(job("intro"))).toEqual(["manual · order 1 · no conflict", "Waits for your merge."]);
    expect(mergeLines(job("docs"))).toBeNull();
    expect(["staged", "running", "failed", "gpu", "merged"].map((s) => dropVerb(s as never))).toEqual(["cancel", "stop", "archive", null, null]);
  });

  it("split the PR text into Changed, Why, Trust and the details", () => {
    const p = prParts(PR_BODY);
    expect(p.fields.map((f) => f.label)).toEqual(["Changed", "Why", "Trust"]);
    expect(p.details).toBe("- `web/` builds into the page folder.");
  });
});
