import { expect, test, type Page } from "@playwright/test";
import type { State, Step } from "../src/api";
import { NOW, PR_BODY, STATE } from "../src/lib/fixture";

/** Opens the page with the fixture state and the clock fixed at NOW. Records each non-GET request in `writes`. */
async function open(page: Page, state = STATE) {
  await page.clock.setFixedTime(NOW * 1000);
  const writes: string[] = [];
  page.on("request", (r) => r.method() !== "GET" && writes.push(`${r.method()} ${r.url()}`));
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: state }));
  await page.route("**/queue/api/settings", (r) => r.fulfill({ json: { commit: "1234abc", toolkit: [], servers: ["toolkit", "thesis"], conf: "~/.config/vibe" } }));
  await page.route("**/queue/api/job/*/pr-body.md", (r) => r.fulfill({ body: PR_BODY, contentType: "text/plain" }));
  await page.route("**/queue/api/job/*/log/stream", (r) =>
    r.fulfill({ contentType: "text/event-stream", body: 'data: "14:52 Edit: trim the README"\n\nevent: end\ndata: \n\n' }),
  );
  await page.goto("./");
  await expect(page.getByText("Sweep the learning rate").first()).toBeVisible();
  return writes;
}

/** The fixture with the running job's steps replaced. */
const withSteps = (steps: Step[]): State => ({
  ...STATE,
  jobs: STATE.jobs.map((j) => (j.id.endsWith("-docs") ? { ...j, steps } : j)),
});
const DOCS = "20261209-140000-toolkit-docs";
const at = (name: string, state: Step["state"], dir: string | null): Step => ({ name, state, text: "", dir, cmd: "make" });

const side = (page: Page) => page.getByRole("navigation", { name: "Sidebar" });
const view = (page: Page, name: string) => side(page).getByRole("group", { name: "Filter" }).getByRole("button", { name: new RegExp(`^${name}`) });
const job = (page: Page) => page.getByRole("main").getByRole("article");
// A card's name starts with its badge word, so find it by its text.
const card = (page: Page, name: string) => job(page).getByRole("list").getByRole("button").filter({ hasText: new RegExp(`^${name}`) });

test("Desk: the sidebar lists the repos and their jobs; the page opens on the first job that needs you", async ({ page }) => {
  const writes = await open(page);
  await expect(side(page).getByRole("region")).toHaveText([/^lab2Next merge: none/, /^thesis1Next merge: PR #31, by hand/, /^toolkit5Next merge: PR #250, then PR #251.*Finished · 2$/]);
  await expect(view(page, "Needs you")).toHaveText("Needs you4");
  await expect(view(page, "Running")).toHaveText("Running2");
  await expect(side(page)).toContainText("Read-only · updated 15:00");
  await expect(side(page).getByRole("button", { name: /Sweep the learning rate/ })).toHaveAttribute("aria-current", "page");
  await expect(side(page).getByRole("button", { name: /Sweep the learning rate/ }).getByRole("img")).toHaveAccessibleName("failed");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Sweep the learning rate");
  await expect(job(page).getByRole("definition").first()).toContainText("Failed");
  await expect(page).toHaveTitle("(3) vibe queue");
  await page.screenshot({ path: "test-results/desk-1440.png" });
  expect(writes).toEqual([]);
});

test("Desk: a view filters the sidebar; a Finished row opens the finished jobs", async ({ page }) => {
  const writes = await open(page);
  await view(page, "Running").click();
  await expect(view(page, "Running")).toHaveAttribute("aria-pressed", "true");
  await expect(side(page).getByRole("region").getByRole("button")).toHaveText([/Train the small model/, /docs: trim the README/]);
  await view(page, "Running").click();
  await expect(view(page, "Running")).toHaveAttribute("aria-pressed", "false");
  await view(page, "Needs you").click();
  await expect(side(page).getByRole("region")).toHaveCount(3);
  await expect(side(page).getByRole("button", { name: /^Finished/ })).toHaveCount(0);
  await view(page, "Needs you").click();
  const toggle = side(page).getByRole("button", { name: "Finished · 2" });
  await expect(side(page).getByRole("button", { name: /state JSON/ })).toHaveCount(0);
  await toggle.click();
  await expect(toggle).toHaveAttribute("aria-expanded", "true");
  await side(page).getByRole("button", { name: /chore: archived by hand/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("chore: archived by hand");
  await expect(job(page).getByRole("region", { name: "Log" })).toHaveCount(0); // never started: no log
  expect(writes).toEqual([]);
});

test("Desk: a job shows its status, the needs-you box, the pipeline, the stage evidence, the log and the PR text", async ({ page }) => {
  await page.route("**/queue/api/job/*-review1/round-details.md", (r) =>
    r.fulfill({ body: "**R1** — 2 findings → 2 fixed\n\nweb/a.ts:3 a bug → fixed\n\n**R2** — 0 findings\n", contentType: "text/plain" }),
  );
  const writes = await open(page);
  await page.route("**/queue/api/job/*-review1/log/stream", (r) => r.fulfill({ contentType: "text/event-stream", body: "event: end\ndata: \n\n" }));
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const fields = job(page).getByRole("definition");
  await expect(fields).toHaveText(["Needs you Done. Checks passed. Merges after your answer.", "Merge · 1 of 2", "ended 1 h ago", "Merge 1 of 2. Waits for your answer."]);
  await expect(job(page).getByRole("complementary", { name: "Needs you" })).toHaveText("?Keep the old page one more week?Options: yes · no");
  await expect(job(page).getByRole("list").getByRole("button")).toHaveText([/^Agent/, /^Review/, /^Verify/, /^Checks/, /^PR/, /^Merge/]);
  await expect(card(page, "Merge")).toHaveAttribute("aria-pressed", "true");
  await expect(card(page, "Verify")).toContainText("not in this job");
  await expect(card(page, "Review").getByRole("img")).toHaveAccessibleName("done");
  await expect(job(page).getByRole("region", { name: "Stage" })).toContainText("Merge 1 of 2. Waits for your answer.");
  await card(page, "Review").click();
  await expect(card(page, "Merge")).toHaveAttribute("aria-pressed", "false");
  const stage = job(page).getByRole("region", { name: "Stage" });
  await expect(stage).toContainText("Review · code ×1");
  await expect(stage).toContainText("web/a.ts:3 a bug → fixed");
  await expect(stage).not.toContainText("R2");
  await expect(job(page).getByRole("region", { name: "Log" })).toContainText("14:52 Edit: trim the README"); // the review dir has no agent text, so the log shows the job agent's lines
  await expect(job(page).getByRole("region", { name: "PR text" })).toContainText("Why: A calm page shows only decisions.");
  await expect(page.getByRole("main").getByRole("link", { name: "PR #250 ↗" })).toHaveAttribute("href", "https://github.com/me/toolkit/pull/250");
  await page.screenshot({ path: "test-results/desk-job-1440.png" });
  expect(writes).toEqual([]);
});

test("Desk: a red check opens on its log; a failed job links its job page", async ({ page }) => {
  await page.route("**/queue/api/job/*/gate.log", (r) => r.fulfill({ body: "$ bats tests/\nnot ok 3 the gate\n", contentType: "text/plain" }));
  await open(page);
  await expect(page.getByRole("main").getByRole("link", { name: "Job page ↗" })).toHaveAttribute("href", "https://desk.example.ts.net/lab/#/sweep");
  await side(page).getByRole("button", { name: /shellcheck the hooks/ }).click();
  await expect(card(page, "Checks")).toHaveAttribute("aria-pressed", "true");
  await expect(card(page, "Checks").getByRole("img")).toHaveAccessibleName("failed");
  await expect(job(page).getByRole("region", { name: "Stage" })).toContainText("not ok 3 the gate");
});

test("Desk: a running step's evidence refreshes, and once more when the step ends", async ({ page }) => {
  let log = "$ make\nline 1\n";
  await page.route("**/queue/api/job/*/gate.log", (r) => r.fulfill({ body: log, contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(card(page, "Checks")).toHaveAttribute("aria-pressed", "true");
  const stage = job(page).getByRole("region", { name: "Stage" });
  await expect(stage).toContainText("line 1");
  log += "line 2\n";
  await expect(stage).toContainText("line 2", { timeout: 8000 });
  log += "not ok 3 the end\n";
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "done", DOCS), at("gate", "failed", DOCS), at("pr", "todo", null)]) }));
  await expect(stage).toContainText("not ok 3 the end", { timeout: 8000 });
});

test("Desk: app and blast-radius share one verify section: it shows once", async ({ page }) => {
  await page.route("**/queue/api/job/*-verify/round-details.md", (r) => r.fulfill({ body: "**V** — pass\n\nthe page builds\n", contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("app", "done", `${DOCS}-verify`), at("blast-radius", "done", `${DOCS}-verify`), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await card(page, "Verify").click();
  const stage = job(page).getByRole("region", { name: "Stage" });
  await expect(stage.getByText("the page builds")).toHaveCount(1);
});

test("Desk: a poll does not move the page to a job that needs you sooner", async ({ page }) => {
  await open(page);
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Sweep the learning rate");
  const sooner = { ...STATE.jobs.find((j) => j.id.endsWith("-lab-sweep"))!, id: "20261209-150000-lab-sooner", title: "A sooner failure" };
  let polls = 0;
  await page.route("**/queue/api/state", (r) => (polls++, r.fulfill({ json: { ...STATE, jobs: [...STATE.jobs, sooner] } })));
  await expect(side(page).getByRole("button", { name: /A sooner failure/ })).toBeVisible({ timeout: 8000 });
  await expect.poll(() => polls, { timeout: 8000 }).toBeGreaterThan(1);
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Sweep the learning rate");
});

test("Desk: the status pill of a skipped job says Skipped; a red check on a done job says Failed", async ({ page }) => {
  await open(page, { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-lab-sweep") ? { ...j, state: "skipped" as const } : j)) });
  await expect(job(page).getByRole("definition").first()).toHaveText(/^Skipped /);
  await side(page).getByRole("button", { name: /shellcheck the hooks/ }).click();
  await expect(job(page).getByRole("definition").first()).toHaveText(/^Failed /);
});

test("Desk: a log stream that got a 404 (no log yet) connects again", async ({ page }) => {
  let calls = 0;
  await open(page);
  await page.route("**/queue/api/job/*-review1/log/stream", (r) =>
    ++calls === 1 ? r.fulfill({ status: 404, json: { error: "no file" } }) : r.fulfill({ contentType: "text/event-stream", body: 'data: "15:10 Edit: fix the finding"\n\nevent: end\ndata: \n\n' }),
  );
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  await expect(job(page).getByRole("region", { name: "Log" })).toContainText("15:10 Edit: fix the finding", { timeout: 10000 });
});

test("Desk: no button but the views, job rows, Finished rows and stage cards; Recurring and Settings open in the main area", async ({ page }) => {
  const writes = await open(page, { ...STATE, paused: true });
  await expect(side(page).getByText("Paused")).toBeVisible();
  const rows = side(page).getByRole("region").getByRole("button");
  await expect(rows).toHaveCount(9); // 8 open jobs and one Finished row
  await expect(page.getByRole("button")).toHaveCount(2 + 9 + 6);
  await expect(job(page).getByRole("list").getByRole("button")).toHaveCount(6);
  await side(page).getByRole("link", { name: "Recurring" }).click();
  await expect(side(page).getByRole("link", { name: "Recurring" })).toHaveAttribute("aria-current", "page");
  await expect(page.getByRole("main").getByRole("region", { name: "thesis" })).toContainText("2026-12-10");
  await expect(page.getByRole("button")).toHaveCount(2 + 9);
  await side(page).getByRole("link", { name: "Settings" }).click();
  await expect(page.getByRole("main").getByLabel("Toolkit")).toContainText("At 1234abc, up to date with origin.");
  await expect(page.getByRole("button")).toHaveCount(2 + 9);
  await side(page).getByRole("button", { name: /Train the small model/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Train the small model");
  await expect(page).toHaveURL(/#\/$/);
  expect(writes).toEqual([]);
});

test("Desk: the babysit link with an ink dot; with none, a link to start one; no job: a muted line", async ({ page }) => {
  const writes = await open(page);
  await expect(side(page).getByRole("link", { name: /Babysit session/ })).toHaveAttribute("href", "claude://claude.ai/code/session_01abc");
  await expect(side(page).getByTestId("babysit-dot")).toHaveClass(/bg-ink/);
  await open(page, { ...STATE, babysit: null });
  await expect(side(page).getByRole("link", { name: "New babysit session" })).toHaveAttribute("href", /^claude:\/\/code\/new\?q=Babysit%20the%20vibe%20queue/);
  await expect(side(page).getByTestId("babysit-dot")).toHaveCount(0);
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: [] } }));
  await page.reload();
  await expect(page.getByText("No job yet.")).toBeVisible();
  expect(writes).toEqual([]);
});

test.describe("a phone, 390x844", () => {
  test.use({ viewport: { width: 390, height: 844 } });

  test("Home: the jobs by state, Needs you first; the tab bar at the bottom; no filter", async ({ page }) => {
    const writes = await open(page);
    await expect(page.getByRole("heading", { name: "Queue", level: 1 })).toBeVisible();
    await expect(page.getByRole("banner").getByRole("link", { name: /Babysit session/ })).toHaveAttribute("href", "https://claude.ai/code/session_01abc");
    const groups = page.getByRole("main").getByRole("region");
    await expect(groups).toHaveText(["2 jobs run · 2 wait · 1 PR merged today", /^Needs you 4/, /^Running 2/, /^Waits 2/, /^Finished · 2/]);
    await expect(groups.nth(1).getByRole("button").first()).toContainText("lab · Failed");
    await expect(page.getByRole("group", { name: "Filter" })).toHaveCount(0);
    const bar = (await page.getByRole("navigation", { name: "Tabs" }).boundingBox())!;
    expect(bar.y + bar.height).toBe(844);
    await expect(page.getByRole("link", { name: "Home" })).toHaveAttribute("aria-current", "page");
    for (const row of await page.getByRole("main").getByRole("button").all()) expect((await row.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await page.getByRole("button", { name: /^Finished/ }).click();
    await expect(page.getByRole("region", { name: "Finished" })).toContainText("feat(vibe): state JSON");
    await page.screenshot({ path: "test-results/phone-home.png", fullPage: true });
    expect(writes).toEqual([]);
  });

  test("a row opens the job sheet; its x closes it, and so does the back gesture", async ({ page }) => {
    const writes = await open(page);
    await page.getByRole("button", { name: /Sweep the learning rate/ }).click();
    const sheet = page.getByRole("dialog", { name: "Sweep the learning rate" });
    await expect(sheet).toBeVisible();
    await expect(sheet.getByText("Failed.")).toHaveClass(/text-danger/);
    await page.screenshot({ path: "test-results/phone-sheet.png" });
    await sheet.getByRole("button", { name: "Close" }).click();
    await expect(sheet).toHaveCount(0);
    await page.getByRole("button", { name: /docs: trim the README/ }).click();
    await expect(page.getByRole("dialog")).toContainText("Running: agent.");
    await page.goBack();
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await expect(page.getByRole("heading", { name: "Queue", level: 1 })).toBeVisible(); // back closed the sheet, not the page
    expect(writes).toEqual([]);
  });

  test("the sheet's history entry goes when its job leaves the state; a reload keeps the sheet", async ({ page }) => {
    await open(page);
    await page.getByRole("button", { name: /staged: ideas pass/ }).click();
    await expect(page.getByRole("dialog")).toBeVisible();
    await page.route("**/queue/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: STATE.jobs.filter((j) => !j.id.endsWith("-ideas")) } }));
    await expect(page.getByRole("dialog")).toHaveCount(0, { timeout: 8000 });
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    await page.route("**/queue/api/state", (r) => r.fulfill({ json: STATE }));
    await page.getByRole("button", { name: /docs: trim the README/ }).click();
    await page.reload();
    await expect(page.getByRole("dialog", { name: "docs: trim the README" })).toBeVisible();
    await page.getByRole("dialog").getByRole("button", { name: "Close" }).click();
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
      await page.goForward();
    await expect(page.getByRole("dialog", { name: "docs: trim the README" })).toBeVisible();
    await page.goBack();
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await page.goForward(); // a reload with the sheet open whose job then left the state
    await page.route("**/queue/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: STATE.jobs.filter((j) => !j.id.endsWith("-docs")) } }));
    await page.reload();
    await expect(page.getByLabel("Summary")).toContainText("1 job runs");
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    await expect(page.getByRole("dialog")).toHaveCount(0);
  });

  test("closing the sheet gives the focus back to its row", async ({ page }) => {
    await open(page);
    const row = page.getByRole("button", { name: /Train the small model/ });
    await row.focus();
    await page.keyboard.press("Enter");
    await expect(page.getByRole("dialog")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await expect(row).toBeFocused();
    await row.press("Enter");
    await page.getByRole("dialog").getByRole("button", { name: "Close" }).click();
    await expect(row).toBeFocused();
  });

  test("Recurring: a list per repo; Settings: its lines in boxes", async ({ page }) => {
    await open(page);
    await page.getByRole("link", { name: "Recurring" }).click();
    await expect(page.getByRole("region", { name: "thesis" })).toContainText("proofread");
    await expect(page.getByRole("table")).toHaveCount(0);
    await page.screenshot({ path: "test-results/phone-recurring.png", fullPage: true });
    await page.getByRole("link", { name: "Settings" }).click();
    await expect(page.getByRole("region", { name: "Toolkit" })).toContainText("At 1234abc");
    await page.screenshot({ path: "test-results/phone-settings.png", fullPage: true });
  });

  test("Home Screen app: index.html links the manifest and the icon", async ({ page, request }) => {
    await open(page);
    await expect(page.locator('link[rel="manifest"]')).toHaveAttribute("href", "/queue/manifest.webmanifest");
    const manifest = await (await request.get("manifest.webmanifest")).json();
    expect(manifest).toMatchObject({ name: "vibe queue", display: "standalone", start_url: "./", scope: "./", theme_color: "#fbfaf6" });
    expect((await request.get("apple-touch-icon.png")).status()).toBe(200);
  });
});
