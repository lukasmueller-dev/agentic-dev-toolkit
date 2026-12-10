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
  await expect(page.getByLabel("Summary")).toContainText("2 wait");
  return writes;
}

const filter = (page: Page, name: string) => page.getByRole("group", { name: "Filter" }).getByRole("button", { name: new RegExp(`^${name}`) });
const rows = (page: Page) => page.getByRole("region", { name: "Repos" }).getByRole("group").filter({ hasNot: page.getByRole("button", { pressed: true }) }).getByRole("button");

test("Home: Running is pressed on load and shows only running jobs; the panel opens on the first", async ({ page }) => {
  const writes = await open(page);
  await expect(filter(page, "Running")).toHaveAttribute("aria-pressed", "true");
  await expect(filter(page, "Open")).toHaveAttribute("aria-pressed", "false");
  await expect(filter(page, "Running")).toHaveText("Running 2");
  await expect(rows(page)).toHaveText([/docs: trim the README/, /Train the small model/]);
  const panel = page.getByRole("complementary", { name: "Job" });
  await expect(panel).toContainText("Running: agent.");
  await expect(panel.getByRole("region", { name: "Log" })).toContainText("14:52 Edit: trim the README");
  await expect(page).toHaveTitle("(3) vibe queue");
  await page.screenshot({ path: "test-results/home-1440.png", fullPage: true });
  expect(writes).toEqual([]);
});

test("Finished shows a finished job; its row opens the panel; Open shows the failed job first", async ({ page }) => {
  const writes = await open(page);
  await filter(page, "Finished").click();
  await expect(filter(page, "Finished")).toHaveAttribute("aria-pressed", "true");
  await expect(rows(page)).toHaveText([/feat\(vibe\): state JSON/, /chore: archived by hand/]);
  await page.getByRole("button", { name: /chore: archived by hand/ }).click();
  const panel = page.getByRole("complementary", { name: "Job" });
  await expect(panel.getByRole("heading", { name: "chore: archived by hand" })).toBeVisible();
  await expect(panel.getByRole("region", { name: "Log" })).toHaveCount(0); // never started: no log
  await filter(page, "Open").click();
  await expect(rows(page).first()).toContainText("Sweep the learning rate");
  await page.getByRole("button", { name: /Sweep the learning rate/ }).click();
  await expect(panel.getByText("Failed.")).toHaveClass(/text-danger/);
  await expect(panel.getByRole("link", { name: "Job page ↗" })).toHaveAttribute("href", "https://desk.example.ts.net/lab/#/sweep");
  await page.route("**/queue/api/job/*-review1/log/stream", (r) => r.fulfill({ contentType: "text/event-stream", body: "event: end\ndata: \n\n" }));
  await page.getByRole("button", { name: /React queue page/ }).click();
  await expect(panel.getByRole("region", { name: "Log" })).toContainText("14:52 Edit: trim the README"); // done, review dir with no agent text: the job agent's lines
  await expect(panel.getByRole("link", { name: "Log ↗" })).toHaveCount(0);
  await expect(panel.getByRole("region", { name: "Needs you" })).toContainText("Options: yes · no");
  await expect(panel.getByRole("region", { name: "PR" })).toContainText("A calm page shows only decisions.");
  expect(writes).toEqual([]);
});

test("a log stream that got a 404 (no log yet) connects again", async ({ page }) => {
  let calls = 0;
  await open(page);
  await page.route("**/queue/api/job/*-review1/log/stream", (r) =>
    ++calls === 1 ? r.fulfill({ status: 404, json: { error: "no file" } }) : r.fulfill({ contentType: "text/event-stream", body: 'data: "15:10 Edit: fix the finding"\n\nevent: end\ndata: \n\n' }),
  );
  await filter(page, "Open").click();
  await page.getByRole("button", { name: /React queue page/ }).click();
  await expect(page.getByRole("complementary", { name: "Job" }).getByRole("region", { name: "Log" })).toContainText("15:10 Edit: fix the finding", { timeout: 10000 });
});

test("no running job: a muted line, no job in the panel", async ({ page }) => {
  await open(page, { ...STATE, jobs: STATE.jobs.filter((j) => j.state !== "running") });
  await expect(page.getByText("No job runs.")).toBeVisible();
  await expect(page.getByText("Pick a job to see it here.")).toBeVisible();
});

test("no button other than the filters and the job rows on any tab; Paused shows as text", async ({ page }) => {
  const writes = await open(page, { ...STATE, paused: true });
  await expect(page.getByRole("banner").getByText("Paused")).toBeVisible();
  for (const f of ["Running", "Open", "Finished"]) {
    await filter(page, f).click();
    const all = page.getByRole("button");
    const allowed = page.getByRole("group", { name: "Filter" }).getByRole("button").or(rows(page));
    await expect(all).toHaveCount(await allowed.count());
    await expect(page.getByRole("complementary", { name: "Job" }).getByRole("button")).toHaveCount(0);
  }
  await page.getByRole("link", { name: "Recurring" }).click();
  await expect(page.getByRole("region", { name: "thesis" })).toContainText("2026-12-10");
  await expect(page.getByRole("button")).toHaveCount(0);
  await page.getByRole("link", { name: "Settings" }).click();
  await expect(page.getByLabel("Toolkit")).toContainText("At 1234abc, up to date with origin.");
  await expect(page.getByRole("region", { name: "Session servers" })).toContainText("thesis");
  await expect(page.getByRole("button")).toHaveCount(0);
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

test("Steps: a row per step with its cmd and result; a row with a dir opens on its evidence", async ({ page }) => {
  await page.route("**/queue/api/job/*-review1/round-details.md", (r) =>
    r.fulfill({ body: "**R1** — 2 findings → 2 fixed\n\nweb/a.ts:3 a bug → fixed\n\n**R2** — 0 findings\n", contentType: "text/plain" }),
  );
  await page.route("**/queue/api/job/*/gate.log", (r) => r.fulfill({ body: "$ bats tests/\nnot ok 3 the gate\n", contentType: "text/plain" }));
  await open(page);
  await filter(page, "Open").click();
  await page.getByRole("button", { name: /React queue page/ }).click();
  const steps = page.getByRole("complementary", { name: "Job" }).getByRole("region", { name: "Steps" });
  await expect(steps).toContainText("/code-review high (sonnet)");
  await steps.getByText("2 findings → 2 fixed").click();
  await expect(steps).toContainText("web/a.ts:3 a bug → fixed");
  await expect(steps).not.toContainText("R2");
  await page.screenshot({ path: "test-results/steps-1440.png", fullPage: true });
  await page.getByRole("button", { name: /shellcheck the hooks/ }).click();
  await steps.locator("summary", { hasText: "gate" }).click();
  await expect(steps.getByText("not ok 3 the gate")).toBeVisible();
  await expect(steps.locator("summary", { hasText: "gate" }).getByText("exit 1")).toHaveClass(/text-danger/);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.screenshot({ path: "test-results/steps-390.png", fullPage: true });
});

/** The fixture with the running job's steps replaced. */
const withSteps = (steps: Step[]): State => ({
  ...STATE,
  jobs: STATE.jobs.map((j) => (j.id.endsWith("-docs") ? { ...j, steps } : j)),
});
const DOCS = "20261209-140000-toolkit-docs";
const at = (name: string, state: Step["state"], dir: string | null): Step => ({ name, state, text: "", dir, cmd: "make" });

test("Steps: an open row follows its step when the list changes", async ({ page }) => {
  await page.route("**/queue/api/job/*/gate.log", (r) => r.fulfill({ body: "$ make\nnot ok 3 the gate\n", contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("code", "done", `${DOCS}-review1`), at("gate", "done", `${DOCS}-review1`), at("pr", "todo", null)]));
  const steps = page.getByRole("complementary", { name: "Job" }).getByRole("region", { name: "Steps" });
  await steps.locator("summary", { hasText: "gate" }).click();
  await expect(steps.getByText("not ok 3 the gate")).toBeVisible();
  const next = withSteps([at("agent", "done", DOCS), at("code", "done", `${DOCS}-review1`), at("code", "running", `${DOCS}-review2`), at("gate", "todo", null), at("pr", "todo", null)]);
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: next }));
  await expect(steps.locator("summary", { hasText: "code" })).toHaveCount(2, { timeout: 8000 });
  await expect(steps.locator("details[open]")).toHaveCount(0);
});

test("Steps: a running step's log refreshes while its row is open, and once more when the step ends", async ({ page }) => {
  let log = "$ make\nline 1\n";
  await page.route("**/queue/api/job/*/gate.log", (r) => r.fulfill({ body: log, contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  const steps = page.getByRole("complementary", { name: "Job" }).getByRole("region", { name: "Steps" });
  await steps.locator("summary", { hasText: "gate" }).click();
  await expect(steps).toContainText("line 1");
  log += "line 2\n";
  await expect(steps).toContainText("line 2", { timeout: 8000 });
  log += "not ok 3 the end\n";
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "done", DOCS), at("gate", "failed", DOCS), at("pr", "todo", null)]) }));
  await expect(steps).toContainText("not ok 3 the end", { timeout: 8000 });
});

test("header: the babysit session link with a green dot; with none, a link to start one", async ({ page }) => {
  const writes = await open(page);
  const header = page.getByRole("banner");
  await expect(header.getByRole("link", { name: /Babysit session/ })).toHaveAttribute("href", "claude://claude.ai/code/session_01abc");
  await expect(header.getByTestId("babysit-dot")).toHaveClass(/bg-pass/);
  await open(page, { ...STATE, babysit: null });
  await expect(header.getByRole("link", { name: "New babysit session" })).toHaveAttribute("href", /^claude:\/\/code\/new\?q=Babysit%20the%20vibe%20queue/);
  await expect(header.getByTestId("babysit-dot")).toHaveCount(0);
  expect(writes).toEqual([]);
});
