import { expect, test, type Page } from "@playwright/test";
import type { State, Step } from "../src/api";
import { JOB_FILE, NOW, PR_BODY, PROMPT_MD, SPEC_MD, STATE } from "../src/lib/fixture";

/** Opens the page with the fixture state and the clock fixed at NOW, then clicks the job row ROW if given. Records each non-GET request in `writes`. */
async function open(page: Page, state = STATE, row?: RegExp) {
  await page.clock.setFixedTime(NOW * 1000);
  const writes: string[] = [];
  page.on("request", (r) => r.method() !== "GET" && writes.push(`${r.method()} ${r.url()}`));
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: state }));
  await page.route("**/dev/api/settings", (r) => r.fulfill({ json: { commit: "1234abc", toolkit: [], servers: ["toolkit", "thesis"], conf: "~/.config/vibe" } }));
  await page.route("**/dev/api/job/*/pr-body.md", (r) => r.fulfill({ body: PR_BODY, contentType: "text/plain" }));
  await page.route("**/dev/api/job/*/job", (r) => r.fulfill({ body: JOB_FILE, contentType: "text/plain" }));
  await page.route("**/dev/api/job/*/prompt.md", (r) => r.fulfill({ body: PROMPT_MD, contentType: "text/plain" }));
  await page.route("**/dev/api/job/*/spec.md", (r) => r.fulfill({ status: 404, json: { error: "no file" } }));
  await page.route("**/dev/api/job/*-docs/spec.md", (r) => r.fulfill({ body: SPEC_MD, contentType: "text/plain" }));
  await page.route("**/dev/api/job/*/log/stream", (r) =>
    r.fulfill({ contentType: "text/event-stream", body: 'data: "14:52 Edit: trim the README"\n\nevent: end\ndata: \n\n' }),
  );
  await page.goto("./");
  await expect(page.getByText("Sweep the learning rate").first()).toBeVisible();
  if (row) await side(page).getByRole("button", { name: row }).click();
  return writes;
}

/** The fixture with the running job's steps replaced. */
const withSteps = (steps: Step[]): State => ({
  ...STATE,
  jobs: STATE.jobs.map((j) => (j.id.endsWith("-docs") ? { ...j, steps } : j)),
});
const DOCS = "20261209-140000-toolkit-docs";
const SWEEP = /Sweep the learning rate/; // SWEEP is the failed lab job in the fixture.
// Give each step the role vibe-state gives it.
const role = (name: string): Step["role"] => (["app", "blast-radius"].includes(name) ? "check" : /^(code|unslop)/.test(name) ? "fix" : null);
const at = (name: string, state: Step["state"], dir: string | null): Step => ({ name, state, text: "", dir, cmd: "make", role: role(name) });

const side = (page: Page) => page.getByRole("navigation", { name: "Jobs by repo" });
const bar = (page: Page) => page.getByRole("banner");
const filter = (page: Page, name: string) => side(page).getByRole("group", { name: "Filter" }).getByRole("button", { name: new RegExp(`^${name}`) });
const repos = (page: Page) => side(page).getByRole("region");
const rows = (page: Page) => side(page).locator("button[data-job]"); // the job rows, not the repo labels
const pill = (page: Page) => page.getByRole("main").getByRole("article").getByTestId("pill");
const job = (page: Page) => page.getByRole("main").getByRole("article");
// A card's name starts with its badge word, so find it by its text.
const card = (page: Page, name: string) => job(page).getByRole("list").getByRole("button").filter({ hasText: new RegExp(`^${name}`) });
const tabBar = (page: Page) => page.getByRole("navigation", { name: "Views" });
const graph = (page: Page) => job(page).getByRole("region", { name: "Graph of the pipeline" });
const home = (page: Page) => page.getByRole("main").getByRole("region", { name: "All jobs" });
const boxOf = (page: Page, name: string) => graph(page).locator("li[data-box]").filter({ has: page.getByRole("button").filter({ hasText: new RegExp(`^${name}`) }) });

test("The same build works under the old /queue/: its assets and API URLs are relative", async ({ page }) => {
  // The preview server serves the build at /dev/ only; this test serves the same files at /queue/.
  await page.route("**/dev/**", (r) => r.abort()); // aborts a request from an absolute asset URL
  await page.route("**/queue/**", async (r) => r.fulfill({ response: await r.fetch({ url: r.request().url().replace("/queue/", "/dev/") }) }));
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: STATE })); // Playwright uses the route added last
  await page.goto("/queue/");
  await expect(page.getByText("Sweep the learning rate").first()).toBeVisible();
  await page.unrouteAll({ behavior: "ignoreErrors" }); // ignores "Fetch response has been disposed" from a font request that is still open
});

test("Desk: the top bar, then the job list and the job", async ({ page }) => {
  const writes = await open(page, STATE, SWEEP);
  await expect(bar(page).getByRole("link", { name: "agentic-dev" })).toHaveAttribute("href", "#/");
  await expect(bar(page).getByRole("navigation", { name: "Tabs" }).getByRole("link")).toHaveText(["Home", /^Recurring/, "Settings"]);
  await expect(bar(page).getByRole("link", { name: "Home" })).toHaveAttribute("aria-current", "page");
  await expect(bar(page).locator("svg")).toHaveCount(0); // no logo
  await expect(repos(page)).toHaveText([/^lab2Sweep/, /^thesis1Next merge: PR #31, by hand/, /^toolkit5fix\(lint\)/]); // the label, the row count; no Next merge line that says none
  await expect(side(page)).not.toContainText("Next merge: none");
  await expect(filter(page, "Running")).toHaveText("Running2");
  await expect(filter(page, "Open")).toHaveText("Open8");
  await expect(filter(page, "Archived")).toHaveText("Archived2");
  await expect(filter(page, "Open")).toHaveAttribute("aria-pressed", "true");
  await expect(side(page)).toContainText("Read-only · updated 15:00");
  const sweep = side(page).getByRole("button", { name: /Sweep the learning rate/ });
  await expect(sweep).toHaveAttribute("aria-current", "page");
  await expect(sweep).toHaveText("Sweep the learning rateFailedAgent · ended 20 min ago");
  await expect(sweep.getByRole("img")).toHaveAccessibleName("failed");
  await expect(side(page).getByRole("button", { name: /React queue page/ })).toContainText("Needs you");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Sweep the learning rate");
  await expect(pill(page)).toHaveText("Failed");
  await expect(job(page).getByRole("definition")).toHaveCount(0); // no Status, Stage, Time and Merge list
  await expect(card(page, "Checks")).toContainText("not in this job"); // a job with no check keeps a dashed Checks box
  await expect(page).toHaveTitle("(3) agentic-dev");
  expect((await side(page).boundingBox())!.width).toBe(280);
  // No fullPage on the desk: it resizes the viewport and remounts JobView.
  await page.screenshot({ path: "test-results/desk-1440.png" });
  expect(writes).toEqual([]);
});

test("Desk, no job open: the page opens on Home: the header, the pipeline of the open jobs and the heat strip; no row is current; a mark opens its job", async ({ page }) => {
  const writes = await open(page);
  await expect(side(page).locator("[aria-current]")).toHaveCount(0);
  await expect(job(page)).toHaveCount(0);
  await expect(home(page).getByRole("heading", { level: 1 })).toHaveText("All jobs");
  await expect(home(page).getByText("3 repos")).toBeVisible(); // lab, thesis, toolkit
  const boxes = home(page).locator("li[data-box]");
  await expect(boxes).toHaveText(["Agent3", "/code-review0", "Checks0", "PR3", "Merge0"]); // a done job that waits for its merge is in PR; a queued job is in no box
  const widths = await boxes.evaluateAll((all) => all.map((b) => Math.round(b.getBoundingClientRect().width)));
  expect(new Set(widths).size).toBe(1);
  expect(widths[0]).toBeGreaterThanOrEqual(104);
  expect((await boxes.first().boundingBox())!.height).toBe(150);
  await expect(boxes.nth(1).locator(":scope > div")).toHaveClass(/graph-box-quiet/); // count 0: muted, regular weight
  await expect(boxes.nth(1).getByText("0")).toHaveCSS("font-weight", "400");
  await expect(boxes.first().getByText("3")).toHaveCSS("font-weight", "600");
  await expect(boxes.first().getByRole("button").first()).toHaveAttribute("title", "Sweep the learning rate · lab · Agent · ended 20 min ago");
  await expect(boxes.nth(3).getByRole("button")).toHaveCount(3);
  await expect(home(page).locator('[data-link="strong"]')).toHaveCount(4); // no job runs past Agent, so no link moves
  const strip = home(page).getByRole("img", { name: /^Average running jobs per 30 min, last 24 h/ });
  const cells = strip.locator("span");
  await expect(cells).toHaveCount(48);
  await expect(cells.first()).toHaveAttribute("title", "15:00 to 15:30 · no job");
  await expect(cells.first()).toHaveCSS("background-color", "rgb(241, 238, 230)"); // soft
  await expect(cells.nth(44)).toHaveAttribute("title", "13:00 to 13:30 · 2 jobs");
  await expect(cells.last()).toHaveAttribute("title", "14:30 to 15:00 · 0.8 jobs");
  expect((await strip.boundingBox())!.height).toBe(36);
  await expect(home(page).getByRole("img", { name: "PR merged at 13:00" })).toHaveCount(1);
  await expect(home(page).getByTestId("legend")).toHaveText("08 jobsPR merged");
  await expect(home(page).getByText("now", { exact: true })).toBeVisible();
  for (const t of ["18:00", "00:00", "06:00", "12:00"]) await expect(home(page).getByText(t, { exact: true })).toBeVisible();
  await page.screenshot({ path: "test-results/desk-home-1440.png", animations: "disabled" });
  await home(page).getByRole("button", { name: /^Train the small model/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Train the small model");
  await expect(side(page).getByRole("button", { name: /Train the small model/ })).toHaveAttribute("aria-current", "page");
  expect(writes).toEqual([]);
});

test("Desk, no job open: a row click opens its job, a second click on the row closes it", async ({ page }) => {
  await open(page);
  const sweep = side(page).getByRole("button", { name: SWEEP });
  const h1 = page.getByRole("heading", { level: 1 });
  await sweep.click();
  await expect(sweep).toHaveAttribute("aria-current", "page");
  await expect(h1).toHaveText("Sweep the learning rate");
  await sweep.click();
  await expect(sweep).not.toHaveAttribute("aria-current");
  await expect(h1).toHaveText("All jobs");
});

test("Desk, no job open: the Home tab and the agentic-dev name close the open job", async ({ page }) => {
  await open(page, STATE, SWEEP);
  const h1 = page.getByRole("heading", { level: 1 });
  for (const name of ["Home", "agentic-dev", "Home"]) {
    await side(page).getByRole("button", { name: /Train the small model/ }).click();
    await expect(h1).toHaveText("Train the small model");
    await bar(page).getByRole("link", { name }).click();
    await expect(h1).toHaveText("All jobs");
    await expect(side(page).locator("[aria-current]")).toHaveCount(0);
  }
});

test("Desk, no job open: a row hover rings its mark and dashes the boxes of the stages the job lacks; focus does the same; a mark hover greys its row", async ({ page }) => {
  await open(page);
  const box = (name: string) => home(page).locator("li[data-box]").filter({ hasText: new RegExp(`^${name}`) }).locator(":scope > div");
  const mark = (title: RegExp) => home(page).getByRole("button", { name: title });
  await side(page).getByRole("button", { name: SWEEP }).hover();
  await expect(box("PR")).toHaveClass(/graph-box-dashed/); // the failed job has an Agent stage only
  await expect(box("Agent")).not.toHaveClass(/graph-box-dashed/);
  await expect(mark(/^Sweep the learning rate/)).toHaveCSS("box-shadow", /rgb\(251, 250, 246\) 0px 0px 0px 1px, rgb\(31, 29, 26\) 0px 0px 0px 3px$/); // a 1 px gap, then a 2 px ink ring
  const room = await mark(/^Sweep the learning rate/).evaluate((m) => {
    const a = m.getBoundingClientRect();
    const b = m.closest("ul")!.getBoundingClientRect(); // the list clips what leaves its padding box
    return [a.top - b.top, a.left - b.left, b.right - a.right, b.bottom - a.bottom];
  });
  expect(Math.min(...room)).toBeGreaterThanOrEqual(3); // the 3 px ring is inside the list on all four sides
  await page.screenshot({ path: "test-results/desk-home-hover-1440.png", animations: "disabled" });
  await page.mouse.move(700, 990); // the empty main area
  await expect(box("PR")).not.toHaveClass(/graph-box-dashed/);
  await expect(mark(/^Sweep the learning rate/)).toHaveCSS("box-shadow", "none");
  await side(page).getByRole("button", { name: /React queue page/ }).focus();
  await expect(box("Agent")).not.toHaveClass(/graph-box-dashed/);
  await expect(box("Merge")).not.toHaveClass(/graph-box-dashed/);
  await side(page).getByRole("button", { name: /hooks: one more guard/ }).focus(); // queued: Agent and Merge only
  await expect(box("Checks")).toHaveClass(/graph-box-dashed/);
  await expect(box("Merge")).not.toHaveClass(/graph-box-dashed/);
  await mark(/^Train the small model/).hover();
  await expect(side(page).getByRole("button", { name: /Train the small model/ })).toHaveCSS("background-color", "rgb(232, 228, 217)"); // bg-hover
});

test("Desk, no job open: a poll that moves the hovered job to another box clears the ring, the grey row and the dashed boxes", async ({ page }) => {
  await open(page);
  const TRAIN = /^Train the small model/; // the last mark of the Agent box, so no other mark moves under the pointer
  const marks = (box: string) => home(page).locator("li[data-box]").filter({ hasText: new RegExp(`^${box}`) }).getByRole("button", { name: TRAIN });
  const row = side(page).getByRole("button", { name: /Train the small model/ });
  await marks("Agent").hover();
  await expect(marks("Agent")).toHaveCSS("box-shadow", /rgb\(31, 29, 26\) 0px 0px 0px 3px$/);
  await expect(row).toHaveCSS("background-color", "rgb(232, 228, 217)");
  await expect(home(page).locator(".graph-box-dashed").first()).toBeVisible();
  const steps = [at("agent", "done", "20261209-130000-lab-train"), at("gate", "running", "20261209-130000-lab-train"), at("pr", "todo", null)];
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-lab-train") ? { ...j, steps } : j)) } }));
  await expect(marks("Checks")).toBeVisible({ timeout: 8000 }); // the pointer stays where the old mark was
  await expect(marks("Checks")).toHaveCSS("box-shadow", "none");
  await expect(row).toHaveCSS("background-color", "rgba(0, 0, 0, 0)");
  await expect(home(page).locator(".graph-box-dashed")).toHaveCount(0);
});

test("Desk, no job open: the link into a box with a running job flows, and stands still with reduced motion", async ({ page }) => {
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  const flow = home(page).locator('[data-link="flow"]');
  await expect(flow).toHaveCount(1);
  await expect(home(page).locator("li[data-box]").filter({ has: page.locator('[data-link="flow"]') })).toHaveText(/^Checks1/);
  await expect(flow).toHaveCSS("animation-name", "flow");
  await page.emulateMedia({ reducedMotion: "reduce" });
  await expect(flow).toHaveCSS("animation-name", "none");
});

test("Desk: at 2560 px the list column stays 280 px and the job article stops at 1680 px; the graph band spans the article", async ({ page }) => {
  await page.setViewportSize({ width: 2560, height: 1440 });
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  expect((await side(page).boundingBox())!.width).toBe(280);
  expect((await job(page).boundingBox())!.width).toBe(1680);
  expect((await graph(page).boundingBox())!.width).toBe(1680); // edge to edge, over the article's padding
  await page.screenshot({ path: "test-results/desk-job-2560.png" });
});

test("Desk: one bar: the brand in mono, the tabs at the job area's text edge, the counts and babysit; no Summary band, no path row", async ({ page }) => {
  const writes = await open(page, STATE, SWEEP);
  const header = bar(page);
  expect((await header.boundingBox())!.height).toBe(56);
  await expect(header.getByRole("link", { name: "agentic-dev" })).toHaveCSS("font-family", /IBM Plex Mono/);
  await expect(page.getByRole("region", { name: "Summary" })).toHaveCount(0);
  const counts = header.getByRole("list", { name: "Summary" }).getByRole("listitem");
  await expect(counts).toHaveText(["4 need you", "2 running", "2 waiting", "1 merged today"]);
  await expect(counts.first()).toHaveClass(/bg-ink/); // need you > 0: a filled ink chip
  await expect(page.locator("body")).not.toContainText(/failed\stoday/i);
  const recurring = header.getByRole("link", { name: /^Recurring/ });
  await expect(recurring).toHaveText("RecurringDec 10");
  await expect(recurring.getByText("Dec 10")).toHaveAttribute("title", "proofread (thesis) on 2026-12-10");
  const babysit = header.getByRole("link", { name: /Babysit session/ });
  expect((await babysit.boundingBox())!.x).toBeGreaterThan((await counts.last().boundingBox())!.x);
  // The first tab's text starts at the job area's text edge, also beside the centered article.
  for (const width of [1440, 2560, 3440]) {
    await page.setViewportSize({ width, height: 1000 });
    const home = (await header.getByRole("link", { name: "Home" }).boundingBox())!;
    expect(home.x + 12).toBeCloseTo((await job(page).boundingBox())!.x + 48, 0); // 12 px: the pill's padding
  }
  await page.setViewportSize({ width: 1440, height: 1000 });
  // No path row: the repo is a muted line 4 px above the title.
  const repo = job(page).getByText("lab", { exact: true });
  await expect(repo).toHaveAttribute("title", "/home/me/github/lab");
  const line = (await repo.boundingBox())!;
  expect((await page.getByRole("heading", { level: 1 }).boundingBox())!.y - (line.y + line.height)).toBe(4);
  await expect(page.getByRole("main").getByText("/", { exact: true })).toHaveCount(0);
  await page.setViewportSize({ width: 1024, height: 800 });
  expect(await header.evaluate((h) => h.scrollWidth <= h.clientWidth)).toBe(true); // one row, nothing cut off
  await page.screenshot({ path: "test-results/desk-bar-1024.png" });
  // A count of 0 is muted, and "need you" at 0 has no chip. With no next run, the tab shows no date.
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: [], recurring: [] } }));
  await page.reload();
  await expect(counts).toHaveText(["0 need you", "0 running", "0 waiting", "0 merged today"]);
  await expect(counts.first()).not.toHaveClass(/bg-ink/);
  await expect(recurring).toHaveText("Recurring");
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, recurring: [{ ...STATE.recurring[0], next_run: null, state: "invalid" }] } }));
  await page.reload();
  await expect(recurring).toHaveText("Recurring1 invalid"); // with no valid next run, the tab shows the number of invalid jobs
  await expect(recurring.getByText("1 invalid")).toHaveAttribute("title", "1 recurring job is invalid");
  await recurring.click();
  await expect(counts).toHaveCount(4); // the counts stay on every tab
  expect(writes).toEqual([]);
});

test("Desk: the filters Running, Open and Archived; one is always pressed; Archived has no Next merge line; a click on a repo label folds its rows", async ({ page }) => {
  const writes = await open(page);
  const lab = side(page).getByRole("region", { name: "lab" });
  await lab.getByRole("button", { name: /^lab/ }).click();
  await expect(lab.getByRole("button")).toHaveCount(1);
  await expect(lab.getByRole("button")).toHaveAttribute("aria-expanded", "false");
  await lab.getByRole("button", { name: /^lab/ }).click();
  await expect(lab.getByRole("button")).toHaveCount(3);
  await filter(page, "Running").click();
  await expect(filter(page, "Running")).toHaveAttribute("aria-pressed", "true");
  await expect(filter(page, "Open")).toHaveAttribute("aria-pressed", "false");
  await expect(rows(page)).toHaveText([/Train the small model/, /docs: trim the README/]);
  await filter(page, "Running").click();
  await expect(filter(page, "Running")).toHaveAttribute("aria-pressed", "true");
  await filter(page, "Archived").click();
  await expect(repos(page)).toHaveText([/^toolkit2feat/]);
  await expect(side(page)).not.toContainText("Next merge");
  await expect(rows(page)).toHaveText(["feat(vibe): state JSONMergedMerged 2 h ago", "chore: archived by handDoneEnded 5 d ago"]);
  await side(page).getByRole("button", { name: /chore: archived by hand/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("chore: archived by hand");
  await expect(job(page).getByRole("region", { name: "Log" })).toHaveCount(0); // The job never started, so it has no log.
  await bar(page).getByRole("link", { name: "Settings" }).click();
  await bar(page).getByRole("link", { name: "Home" }).click();
  await expect(filter(page, "Archived")).toHaveAttribute("aria-pressed", "true"); // a tab change keeps the filter
  await side(page).getByRole("button", { name: /chore: archived by hand/ }).click(); // the Home tab closed it
  await filter(page, "Open").click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("chore: archived by hand"); // a filter does not change the shown job
  expect(writes).toEqual([]);
});

test("Desk: a job shows its status pill, the needs-you box, the pipeline, the stage evidence, the log and the PR text", async ({ page }) => {
  await page.route("**/dev/api/job/*-review1/round-details.md", (r) =>
    r.fulfill({ body: "**R1** — 2 findings → 2 fixed\n\nweb/a.ts:3 a bug → fixed\n\n**R2** — 0 findings\n", contentType: "text/plain" }),
  );
  const writes = await open(page);
  await page.route("**/dev/api/job/*-review1/log/stream", (r) => r.fulfill({ contentType: "text/event-stream", body: "event: end\ndata: \n\n" }));
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  await expect(pill(page)).toHaveText("Needs you");
  await expect(job(page).getByRole("complementary", { name: "Needs you" })).toHaveText("?Keep the old page one more week?Options: yes · no");
  await expect(job(page).getByRole("complementary", { name: "Note" })).toHaveText("The old page stays at /old.");
  await expect(job(page).getByRole("list").getByRole("button")).toHaveText([/^Agent/, /^\/code-review1 roundR1: 2 findings → 2 fixed$/, /^Checks/, /^PR/, /^Merge/]);
  await expect(card(page, "Merge")).toHaveAttribute("aria-expanded", "true");
  await expect(card(page, "/code-review").getByRole("img")).toHaveAccessibleName("done");
  await expect(job(page).getByRole("region", { name: "Stage" })).toContainText("Merge 1 of 2. Waits for your answer.");
  await card(page, "/code-review").click();
  await expect(card(page, "Merge")).toHaveAttribute("aria-expanded", "false");
  await expect(card(page, "/code-review")).toHaveAttribute("aria-expanded", "true");
  const stage = job(page).getByRole("region", { name: "Stage" });
  await expect(stage).toContainText("web/a.ts:3 a bug → fixed");
  await expect(stage).not.toContainText("R2");
  const log = job(page).getByRole("region", { name: "Log" });
  await log.getByRole("button").click();
  await expect(log).toContainText("14:52 Edit: trim the README"); // the review dir has no agent text, so the log shows the job agent's lines
  await expect(job(page).getByRole("region", { name: "PR text" })).toContainText("WhyA calm page shows only decisions.");
  await expect(page.getByRole("main").getByRole("link", { name: "PR #250 ↗" })).toHaveAttribute("href", "https://github.com/me/toolkit/pull/250");
  await page.screenshot({ path: "test-results/desk-job-1440.png" });
  expect(writes).toEqual([]);
});

test("Desk: the graph has one open box, the focus stage, with its evidence below its button; a click opens a closed box, a click on the open box closes it", async ({ page }) => {
  await page.route("**/dev/api/job/*-review1/round-details.md", (r) => r.fulfill({ body: "**R1** — 2 findings → 2 fixed\n\nweb/a.ts:3 a bug → fixed\n", contentType: "text/plain" }));
  const writes = await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const expanded = job(page).getByRole("list").getByRole("button", { expanded: true });
  await expect(expanded).toHaveCount(1);
  await expect(card(page, "Merge")).toHaveAttribute("aria-expanded", "true");
  await expect(card(page, "Merge").getByRole("region")).toHaveCount(0); // the evidence is not inside the button
  await expect(boxOf(page, "Merge").getByRole("region", { name: "Stage" })).toHaveText("Merge 1 of 2. Waits for your answer.");
  expect((await boxOf(page, "Merge").boundingBox())!.width).toBeCloseTo(248, 0);
  expect((await boxOf(page, "Agent").boundingBox())!.width).toBeCloseTo(124, 0);
  expect((await boxOf(page, "Agent").boundingBox())!.height).toBeCloseTo(88, 0);
  await expect(card(page, "Checks")).toHaveText("Checksgate"); // a closed box: the name, the label, the note (none here)
  await card(page, "/code-review").click();
  await expect(expanded).toHaveCount(1);
  await expect(card(page, "/code-review")).toHaveAttribute("aria-expanded", "true");
  await expect(boxOf(page, "/code-review").getByRole("region", { name: "Stage" })).toContainText("web/a.ts:3 a bug → fixed");
  await card(page, "/code-review").click();
  await expect(expanded).toHaveCount(0);
  await expect(job(page).getByRole("region", { name: "Stage" })).toHaveCount(0);
  const tops = async () => new Set(await Promise.all((await graph(page).locator("li[data-box]").all()).map(async (li) => Math.round((await li.boundingBox())!.y)))).size;
  await expect.poll(tops, { timeout: 8000 }).toBe(1); // at rest the top edges are in line
  await card(page, "Merge").click();
  await page.mouse.move(0, 0); // move the pointer away, so no hover dims a box in the screenshot
  await page.screenshot({ path: "test-results/desk-graph-1440.png", animations: "disabled" });
  expect(writes).toEqual([]);
});

test("Desk: a switch between two open boxes keeps the band height until the new box shows its evidence, so the page does not jump", async ({ page }) => {
  const tall = "**R1** — 20 findings → 20 fixed\n\n" + Array.from({ length: 20 }, (_, i) => `web/a.ts:${i} a bug → fixed`).join("\n\n");
  await page.route("**/dev/api/job/*-review1/round-details.md", (r) => r.fulfill({ body: tall, contentType: "text/plain" }));
  let release = () => {};
  const held = new Promise<void>((done) => (release = done));
  await page.route("**/dev/api/job/*/gate.log", async (r) => (await held, r.fulfill({ body: "ok 1 the gate\n", contentType: "text/plain" })));
  await page.setViewportSize({ width: 1440, height: 700 });
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  await card(page, "/code-review").click();
  await expect(boxOf(page, "/code-review").getByRole("region", { name: "Stage" })).toContainText("web/a.ts:19");
  const height = () => graph(page).evaluate((e) => (e as HTMLElement).offsetHeight);
  await expect.poll(height).toBeGreaterThan(300);
  const tallBand = await height();
  // Record the lowest band height over all frames until the evidence of Checks shows; after it the band may shrink.
  await graph(page).evaluate((e) => {
    const w = window as unknown as { low: number };
    w.low = Infinity;
    const look = () => {
      if (e.textContent?.includes("ok 1 the gate")) return;
      w.low = Math.min(w.low, (e as HTMLElement).offsetHeight);
      requestAnimationFrame(look);
    };
    look();
  });
  await card(page, "Checks").click();
  await expect(card(page, "Checks")).toHaveAttribute("aria-expanded", "true");
  await page.waitForTimeout(300);
  release();
  await expect(boxOf(page, "Checks").getByRole("region", { name: "Stage" })).toContainText("ok 1 the gate");
  expect(await page.evaluate(() => (window as unknown as { low: number }).low)).toBeGreaterThanOrEqual(tallBand);
  await expect.poll(height).toBeLessThan(tallBand); // then the band fits the new box
});

test("Desk: the graph camera: + and − keep k in 0.35–1.6; the wheel zooms and the page does not scroll; a drag on the ground pans; Fit fits again", async ({ page }) => {
  await page.setViewportSize({ width: 1440, height: 700 });
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const width = async () => (await boxOf(page, "Agent").boundingBox())!.width;
  const x = async () => (await boxOf(page, "Agent").boundingBox())!.x;
  await expect.poll(width).toBeCloseTo(124, 0);
  for (let i = 0; i < 6; i++) await graph(page).getByRole("button", { name: "Zoom in" }).click();
  expect(await width()).toBeCloseTo(124 * 1.6, 0);
  for (let i = 0; i < 10; i++) await graph(page).getByRole("button", { name: "Zoom out" }).click();
  expect(await width()).toBeCloseTo(124 * 0.35, 0);
  await graph(page).getByRole("button", { name: "Fit the graph" }).click();
  expect(await width()).toBeCloseTo(124, 0);
  const main = page.getByRole("main");
  expect(await main.evaluate((e) => e.scrollHeight > e.clientHeight)).toBe(true);
  const g = (await graph(page).boundingBox())!;
  await page.mouse.move(g.x + g.width - 30, g.y + 10); // the empty background, right of the row
  await page.mouse.wheel(0, 300);
  await expect.poll(width).toBeCloseTo(124 * Math.exp(-0.45), 0);
  expect(await main.evaluate((e) => e.scrollTop)).toBe(0);
  await graph(page).getByRole("button", { name: "Fit the graph" }).click();
  const x0 = await x();
  await page.mouse.move(g.x + g.width - 30, g.y + 10);
  await page.mouse.down();
  await page.mouse.move(g.x + g.width - 130, g.y + 10, { steps: 5 });
  await page.mouse.up();
  expect(await x()).toBeCloseTo(x0 - 100, 0);
  await expect(graph(page)).toHaveCSS("cursor", "grab"); // not grabbing after the release
  await graph(page).getByRole("button", { name: "Fit the graph" }).click();
  expect(await x()).toBeCloseTo(x0, 0);
  await page.mouse.move(g.x + g.width - 30, g.y + 3);
  await page.mouse.down();
  await page.mouse.move(g.x + g.width - 30, g.y - 60); // out of the band before it captures the pointer
  await page.mouse.up();
  await page.mouse.move(g.x + g.width - 230, g.y + 10, { steps: 5 });
  expect(await x()).toBeCloseTo(x0, 0); // the view does not pan when no button is pressed
  await page.mouse.wheel(40, 2); // a mostly sideways swipe keeps the fit
  await page.setViewportSize({ width: 1024, height: 700 });
  await expect.poll(async () => (await boxOf(page, "Merge").boundingBox())!.x + (await boxOf(page, "Merge").boundingBox())!.width).toBeLessThanOrEqual(1024);
  await expect(graph(page)).toHaveCSS("overflow-x", "clip"); // a box that takes the focus cannot scroll the band
  await expect(boxOf(page, "Merge").getByRole("region", { name: "Stage" })).toHaveCSS("overscroll-behavior-y", "contain"); // evidence at its end does not scroll the page
});

test("Desk: Tab to a box outside the view pans the camera to it", async ({ page }) => {
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const g = (await graph(page).boundingBox())!;
  await page.mouse.move(g.x + g.width - 30, g.y + 10);
  await page.mouse.down();
  await page.mouse.move(g.x + g.width - 830, g.y + 10, { steps: 5 });
  await page.mouse.up();
  await graph(page).getByRole("button", { name: "Zoom in" }).click();
  await job(page).getByRole("link", { name: "PR #250 ↗" }).focus(); // the last header action
  for (const name of ["Agent", "/code-review", "Checks", "PR", "Merge"]) {
    await page.keyboard.press("Tab");
    await expect(card(page, name)).toBeFocused();
    const b = (await card(page, name).boundingBox())!;
    expect(b.x).toBeGreaterThanOrEqual(g.x);
    expect(b.x + b.width).toBeLessThanOrEqual(g.x + g.width);
  }
});

test("Desk: the open box wraps a long word in its note, and its evidence takes a sideways wheel", async ({ page }) => {
  const url = "https://api.github.com/repos/me/toolkit/pulls/a-very-long-branch-name-with-no-break-at-all-in-it";
  const path = "/home/me/github/toolkit/.claude/worktrees/a-very-long-branch-name/tests/a-very-long-test-file-name.bats";
  await page.route("**/dev/api/job/*/gate.log", (r) => r.fulfill({ body: `not ok 1 ${path}\n`, contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  const evidence = boxOf(page, "Checks").getByRole("region", { name: "Stage" });
  await expect(evidence).toContainText("not ok 1");
  const e = (await evidence.boundingBox())!;
  await page.mouse.move(e.x + e.width / 2, e.y + e.height / 2);
  await page.mouse.wheel(300, 0);
  await expect.poll(() => evidence.evaluate((el) => el.scrollLeft)).toBeGreaterThan(0);
  // A pinch (a wheel with ctrlKey) over evidence that can scroll zooms the graph, not the page.
  await page.route("**/dev/api/job/*/gate.log", (r) => r.fulfill({ body: "not ok 1 a line\n".repeat(40), contentType: "text/plain" }));
  await expect.poll(() => evidence.evaluate((el) => el.scrollHeight > el.clientHeight), { timeout: 8000 }).toBe(true);
  const pinch = await evidence.evaluate((el) => !el.dispatchEvent(new WheelEvent("wheel", { deltaY: -10, ctrlKey: true, bubbles: true, cancelable: true })));
  expect(pinch).toBe(true);
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "done", DOCS), at("gate", "done", DOCS), { ...at("pr", "failed", DOCS), text: `PR not created: ${url}` }]) }));
  await expect(card(page, "PR")).toHaveAttribute("aria-expanded", "true", { timeout: 8000 });
  await expect(card(page, "PR")).toContainText(url);
  expect(await boxOf(page, "PR").locator(":scope > div").evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(true);
});

test("Desk: Enter opens and closes a box, and the focus stays on its button", async ({ page }) => {
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  await card(page, "Agent").focus();
  await page.keyboard.press("Enter");
  await expect(card(page, "Agent")).toHaveAttribute("aria-expanded", "true");
  await expect(card(page, "Agent")).toBeFocused();
  await page.keyboard.press("Enter");
  await expect(card(page, "Agent")).toHaveAttribute("aria-expanded", "false");
  await expect(card(page, "Agent")).toBeFocused();
});

test("Desk: a drag on a box pulls it and it floats back; the drag does not open it, a press opens it; a hover dims the boxes not joined to it", async ({ page }) => {
  await open(page);
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const agent = boxOf(page, "Agent");
  const home = (await agent.boundingBox())!;
  await page.mouse.move(home.x + 60, home.y + 40);
  await page.mouse.down();
  await page.mouse.move(home.x + 60, home.y + 120, { steps: 8 });
  expect((await agent.boundingBox())!.y).toBeCloseTo(home.y + 80, 0);
  await page.mouse.up();
  await expect(card(page, "Agent")).toHaveAttribute("aria-expanded", "false");
  await expect.poll(async () => Math.round((await agent.boundingBox())!.y), { timeout: 8000 }).toBe(Math.round(home.y));
  await card(page, "Checks").hover();
  await expect(boxOf(page, "Agent")).toHaveCSS("opacity", "0.3");
  await expect(boxOf(page, "/code-review")).toHaveCSS("opacity", "1");
  await expect(boxOf(page, "PR")).toHaveCSS("opacity", "1");
  await expect(graph(page).locator("path").first()).toHaveCSS("opacity", "0.3"); // the link from Agent to /code-review
  await card(page, "Agent").click();
  await expect(card(page, "Agent")).toHaveAttribute("aria-expanded", "true");
});

test("Desk: the link from a done box to a running one flows, and stands still with reduced motion", async ({ page }) => {
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  const flow = graph(page).locator('[data-link="flow"]');
  await expect(flow).toHaveCount(1);
  await expect(flow).toHaveCSS("animation-name", "flow");
  await expect(graph(page).locator('[data-link="strong"]')).toHaveCount(2); // the links from Checks to PR and from PR to Merge
  await page.emulateMedia({ reducedMotion: "reduce" });
  await expect(flow).toHaveCSS("animation-name", "none");
});

test("Desk: the log is collapsed and opens on a click", async ({ page }) => {
  await open(page);
  await side(page).getByRole("button", { name: /Train the small model/ }).click();
  const log = job(page).getByRole("region", { name: "Log" });
  const header = log.getByRole("button", { name: /^Live log/ });
  const line = log.getByText("14:52 Edit: trim the README");
  await expect(header).toHaveAttribute("aria-expanded", "false");
  await expect(header.getByRole("img", { name: "live" })).toBeVisible();
  await expect(line).toBeHidden();
  await header.click();
  await expect(header).toHaveAttribute("aria-expanded", "true");
  await expect(line).toBeVisible();
  await header.click();
  await expect(header).toHaveAttribute("aria-expanded", "false");
  await expect(line).toBeHidden();
  await header.press("Enter");
  await expect(line).toBeVisible();
  await header.press("Space");
  await expect(line).toBeHidden();
});

test("Desk: the log header keeps the focus when the job moves to a step with no log yet", async ({ page }) => {
  await open(page, withSteps([at("agent", "running", DOCS)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  const log = job(page).getByRole("region", { name: "Log" });
  await log.getByRole("button").press("Enter");
  let asked = false;
  await page.route("**/dev/api/job/*-review1/log/stream", (r) => ((asked = true), r.fulfill({ contentType: "text/event-stream", body: "event: end\ndata: \n\n" })));
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "done", DOCS), at("code", "running", `${DOCS}-review1`)]) }));
  await expect.poll(() => asked, { timeout: 8000 }).toBe(true);
  await expect(log).toContainText("14:52 Edit: trim the README");
  await expect(log.getByRole("button")).toBeFocused();
});

test("Desk: a red check opens on its log", async ({ page }) => {
  await page.route("**/dev/api/job/*/gate.log", (r) => r.fulfill({ body: "$ bats tests/\nnot ok 3 the gate\n", contentType: "text/plain" }));
  await open(page);
  await side(page).getByRole("button", { name: /shellcheck the hooks/ }).click();
  await expect(card(page, "Checks")).toHaveAttribute("aria-expanded", "true");
  await expect(card(page, "Checks").getByRole("img")).toHaveAccessibleName("failed");
  await expect(job(page).getByRole("region", { name: "Stage" })).toContainText("not ok 3 the gate");
});

test("Desk: a running step's evidence refreshes, and once more when the step ends", async ({ page }) => {
  let log = "$ make\nline 1\n";
  await page.route("**/dev/api/job/*/gate.log", (r) => r.fulfill({ body: log, contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("gate", "running", DOCS), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(card(page, "Checks")).toHaveAttribute("aria-expanded", "true");
  const stage = job(page).getByRole("region", { name: "Stage" });
  await expect(stage).toContainText("line 1");
  log += "line 2\n";
  await expect(stage).toContainText("line 2", { timeout: 8000 });
  log += "not ok 3 the end\n";
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "done", DOCS), at("gate", "failed", DOCS), at("pr", "todo", null)]) }));
  await expect(stage).toContainText("not ok 3 the end", { timeout: 8000 });
});

test("Desk: app and blast-radius get a box each, in step order, marked as one shared verdict; the open box with a label and no note shows its state word; each shows the verify section once", async ({ page }) => {
  await page.route("**/dev/api/job/*-verify/round-details.md", (r) => r.fulfill({ body: "**V** — pass\n\nthe page builds\n", contentType: "text/plain" }));
  await open(page, withSteps([at("agent", "done", DOCS), at("app", "done", `${DOCS}-verify`), at("blast-radius", "done", `${DOCS}-verify`), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(job(page).getByRole("list").getByRole("button")).toHaveText([/^Agent/, "/verify-*shared verdict", "/blast-radiusshared verdictdone", /^Checks/, /^PR/, /^Merge/]);
  const stage = job(page).getByRole("region", { name: "Stage" });
  for (const name of ["/verify-*", "/blast-radius"]) {
    await card(page, name.replace("*", "\\*")).click();
    await expect(stage.getByText("the page builds")).toHaveCount(1);
  }
});

test("a job with two Checks boxes shows one before the reviews", async ({ page }) => {
  await page.route("**/dev/api/job/*/gate-agent.log", (r) => r.fulfill({ body: "$ bats tests/\nok 1 after the agent\n", contentType: "text/plain" }));
  await page.route("**/dev/api/job/*/check-agent.log", (r) => r.fulfill({ status: 404, json: { error: "no file" } })); // the job has no check=
  const first = { ...at("first-checks", "done", DOCS), text: "repaired" };
  await open(page, withSteps([at("agent", "done", DOCS), first, at("code 1", "running", `${DOCS}-review1`), at("gate", "todo", null), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(job(page).getByRole("list").getByRole("button")).toHaveText([/^Agent/, "Checksdonerepaired", /^\/code-review/, /^Checks/, /^PR/, /^Merge/]);
  await card(page, "Checks").first().click(); // two boxes read "Checks"; the first shows the run after the agent
  const stage = boxOf(page, "Checks").first().getByRole("region", { name: "Stage" });
  await expect(stage).toContainText("ok 1 after the agent");
  await expect(stage).not.toContainText("No evidence yet."); // the absent log leaves no line
  await page.mouse.move(0, 0);
  await page.screenshot({ path: "test-results/desk-first-checks-1440.png", animations: "disabled" });
});

test("Desk: a clicked box that leaves the pipeline on a poll gives the selection back to the focus box", async ({ page }) => {
  await open(page, withSteps([at("agent", "running", DOCS), at("unslop", "todo", null), at("gate", "todo", null), at("pr", "todo", null)]));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await card(page, "/unslop").click();
  await expect(card(page, "/unslop")).toHaveAttribute("aria-expanded", "true");
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: withSteps([at("agent", "failed", DOCS), at("gate", "todo", null), at("pr", "todo", null)]) }));
  await expect(card(page, "/unslop")).toHaveCount(0, { timeout: 8000 });
  await expect(card(page, "Agent")).toHaveAttribute("aria-expanded", "true");
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("docs: trim the README");
});

test("Desk, no job open: a poll keeps the choice: Home stays Home, an open job stays open; the page closes a job that is no longer in the queue state, and it stays closed", async ({ page }) => {
  await open(page);
  const h1 = page.getByRole("heading", { level: 1 });
  await expect(h1).toHaveText("All jobs");
  const sweep = STATE.jobs.find((j) => j.id.endsWith("-lab-sweep"))!;
  const sooner = { ...sweep, id: "20261209-150000-lab-sooner", title: "A sooner failure" };
  let polls = 0;
  const serve = (jobs: State["jobs"]) => page.route("**/dev/api/state", (r) => (polls++, r.fulfill({ json: { ...STATE, jobs } })));
  const twoPolls = async () => {
    const seen = polls;
    await expect.poll(() => polls, { timeout: 8000 }).toBeGreaterThan(seen + 1);
  };
  await serve([...STATE.jobs, sooner]);
  await expect(side(page).getByRole("button", { name: /A sooner failure/ })).toBeVisible({ timeout: 8000 });
  await expect(home(page).locator("li[data-box]").first()).toHaveText("Agent4"); // the poll counts the new job
  await twoPolls();
  await expect(h1).toHaveText("All jobs");
  await side(page).getByRole("button", { name: SWEEP }).click();
  await twoPolls();
  await expect(h1).toHaveText("Sweep the learning rate");
  await serve(STATE.jobs.filter((j) => j !== sweep));
  await expect(h1).toHaveText("All jobs", { timeout: 8000 });
  await serve(STATE.jobs);
  await expect(side(page).getByRole("button", { name: SWEEP })).toBeVisible({ timeout: 8000 });
  await twoPolls();
  await expect(h1).toHaveText("All jobs"); // the job came back, and stays closed
});

test("Desk: the status pill of a skipped job says Skipped; a red check on a done job says Failed", async ({ page }) => {
  await open(page, { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-lab-sweep") ? { ...j, state: "skipped" as const } : j)) }, SWEEP);
  await expect(pill(page)).toHaveText("Skipped");
  await side(page).getByRole("button", { name: /shellcheck the hooks/ }).click();
  await expect(pill(page)).toHaveText("Failed");
});

test("Desk: a queued job says which job it waits for", async ({ page }) => {
  await open(page, { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-hooks") ? { ...j, wait: DOCS, waits_for: "merge" as const } : j)) });
  await side(page).getByRole("button", { name: /hooks: one more guard/ }).click();
  await expect(pill(page)).toHaveText("Queued");
  await expect(job(page)).toContainText("Queued. Waits for docs to merge.");
});

test("Desk: source: a job a session did not add shows one grey line under its title; a native job shows none", async ({ page }) => {
  const PR = "https://github.com/me/toolkit/pull/62";
  const state = { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-hooks") ? { ...j, source: { kind: "fix" as const, ref: PR } } : j)) };
  await open(page, state);
  await side(page).getByRole("button", { name: /hooks: one more guard/ }).click();
  await expect(job(page).getByTestId("source")).toHaveText("Fix of PR #62");
  await expect(job(page).getByTestId("source").getByRole("link", { name: "#62" })).toHaveAttribute("href", PR);
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(job(page)).toContainText("trim the README");
  await expect(job(page).getByTestId("source")).toHaveCount(0);
});

test("Desk: the source line of a fix links to the job it fixes first, then to the PR; the job link opens that job", async ({ page }) => {
  const PR = "https://github.com/me/toolkit/pull/250";
  const state = { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-hooks") ? { ...j, source: { kind: "fix" as const, ref: PR } } : j)) };
  await open(page, state);
  await side(page).getByRole("button", { name: /hooks: one more guard/ }).click();
  const source = job(page).getByTestId("source");
  await expect(source).toHaveText("Fix of queue-ui on PR #250");
  await expect(source.getByRole("link", { name: "#250" })).toHaveAttribute("href", PR);
  await source.getByRole("link", { name: "queue-ui" }).click();
  await expect(job(page)).toHaveAccessibleName("agent(queue-ui): React queue page");
  await expect(job(page).getByTestId("source")).toHaveCount(0);
});

test("Desk: a long title with no break wraps and stays left of the actions", async ({ page }) => {
  await page.setViewportSize({ width: 1024, height: 800 });
  const title = "fix_the_very_long_unbreakable_identifier_name_in_the_queue_runner_state_module_x";
  await open(page, { ...STATE, jobs: STATE.jobs.map((j) => (j.id.endsWith("-hooks") ? { ...j, title } : j)) });
  await side(page).getByRole("button", { name: /fix_the_very_long/ }).click();
  const h1 = page.getByRole("heading", { level: 1 });
  await expect(h1).toHaveText(title);
  expect(await h1.evaluate((e) => e.scrollWidth <= e.clientWidth)).toBe(true);
  expect((await h1.boundingBox())!.x + (await h1.boundingBox())!.width).toBeLessThanOrEqual((await job(page).getByRole("button", { name: "Config and prompt" }).boundingBox())!.x);
});

test("Desk: a log stream that got a 404 (no log yet) connects again", async ({ page }) => {
  let calls = 0;
  await open(page);
  await page.route("**/dev/api/job/*-review1/log/stream", (r) =>
    ++calls === 1 ? r.fulfill({ status: 404, json: { error: "no file" } }) : r.fulfill({ contentType: "text/event-stream", body: 'data: "15:10 Edit: fix the finding"\n\nevent: end\ndata: \n\n' }),
  );
  await side(page).getByRole("button", { name: /React queue page/ }).click();
  const log = job(page).getByRole("region", { name: "Log" });
  await log.getByRole("button").click();
  await expect(log).toContainText("15:10 Edit: fix the finding", { timeout: 10000 });
});

test("Desk: Config and prompt opens a modal window: the config lines, the spec and the prompt; Esc, the Esc × button and the backdrop close it; the focus goes back", async ({ page }) => {
  const writes = await open(page);
  await page.route("**/dev/api/job/*-docs/prompt.md", (r) => r.fulfill({ body: PROMPT_MD + "\nA line of the task.\n".repeat(80), contentType: "text/plain" }));
  await side(page).getByRole("button", { name: /docs: trim the README/ }).click();
  const button = job(page).getByRole("button", { name: "Config and prompt" });
  const dialog = page.getByRole("dialog", { name: "Config and prompt" });
  await expect(button).toHaveAttribute("aria-haspopup", "dialog");
  await expect(dialog).toBeHidden();
  await button.click();
  await expect(dialog).toBeVisible();
  await expect(dialog.getByRole("heading", { level: 2 }).first()).toHaveText("Config and prompt"); // the spec adds its own h2 headings when it loads
  await expect(dialog).toContainText("docs: trim the README");
  await expect(dialog.getByRole("heading", { level: 3 })).toHaveText(["Config", "Spec", "Prompt"]);
  await expect(dialog.getByRole("term")).toHaveText(["repo", "branch", "model", "effort", "after", "check"]);
  await expect(dialog.getByRole("definition").last()).toHaveText('test "$(wc -l <README.md)" -lt 120');
  await expect(dialog.getByRole("region", { name: "Spec" })).toContainText("Cut the rationale");
  await expect(dialog.getByRole("region", { name: "Prompt" }).getByRole("heading", { level: 1 })).toHaveText("Agent job: docs: trim the README");
  const box = (await dialog.boundingBox())!;
  expect(box.width).toBe(760);
  expect(box.y).toBe(72);
  expect(box.height).toBeLessThanOrEqual(1000 - 144);
  expect(await dialog.evaluate((d) => (d.lastElementChild as HTMLElement).scrollHeight > (d.lastElementChild as HTMLElement).clientHeight)).toBe(true); // the body scrolls
  await page.screenshot({ path: "test-results/desk-overlay.png", animations: "disabled" });
  await page.keyboard.press("Escape");
  await expect(dialog).toBeHidden();
  await expect(button).toBeFocused();
  await button.click();
  await expect(dialog.getByRole("button", { name: "Close" }).getByText("Esc")).toBeVisible();
  await dialog.getByRole("button", { name: "Close" }).click();
  await expect(dialog).toBeHidden();
  await expect(button).toBeFocused();
  await button.click();
  await dialog.getByRole("region", { name: "Config" }).click(); // a click inside keeps it open
  await expect(dialog).toBeVisible();
  const text = (await dialog.getByRole("region", { name: "Prompt" }).getByText("You run unattended.").boundingBox())!;
  await page.mouse.move(text.x + 4, text.y + text.height / 2);
  await page.mouse.down();
  await page.mouse.move(10, 10, { steps: 5 }); // a text selection that ends on the backdrop keeps it open
  await page.mouse.up();
  await expect(dialog).toBeVisible();
  await page.mouse.click(10, 10); // the backdrop
  await expect(dialog).toBeHidden();
  await expect(button).toBeFocused();
  await side(page).getByRole("button", { name: /Train the small model/ }).click();
  // Safari does not focus a clicked button. A click that moves no focus must still return the focus to the button.
  await job(page).getByRole("button", { name: "Config and prompt" }).dispatchEvent("click");
  await expect(dialog.getByRole("heading", { level: 3 })).toHaveText(["Config", "Prompt"]); // the job has no spec.md, so the window has no Spec section
  await page.keyboard.press("Escape");
  await expect(job(page).getByRole("button", { name: "Config and prompt" })).toBeFocused();
  expect(writes).toEqual([]);
});

test("Desk: no button but the filters, repo labels, job rows, stage boxes, the graph's zoom buttons, Config and prompt and the log header; Recurring and Settings fill the area below the top bar; the title leads back", async ({ page }) => {
  const writes = await open(page, { ...STATE, paused: true }, SWEEP);
  await expect(bar(page).getByText("Paused")).toBeVisible();
  await expect(rows(page)).toHaveCount(8); // the open jobs
  await expect(job(page).getByRole("list").getByRole("button")).toHaveCount(4); // only Agent, Checks, PR and Merge, because the job has no skill step
  await expect(graph(page).getByRole("button", { name: /^(Zoom in|Zoom out|Fit the graph)$/ })).toHaveCount(3);
  await expect(page.getByRole("button")).toHaveCount(3 + 3 + 8 + 4 + 3 + 1);
  await bar(page).getByRole("link", { name: "Recurring" }).click();
  await expect(bar(page).getByRole("link", { name: "Recurring" })).toHaveAttribute("aria-current", "page");
  await expect(bar(page).getByRole("link", { name: "Home" })).not.toHaveAttribute("aria-current");
  await expect(page.getByRole("main").getByRole("rowgroup", { name: "thesis" })).toContainText("2026-12-10"); // one table, a group per repo
  await expect(side(page)).toHaveCount(0);
  await expect(page.getByRole("button")).toHaveCount(0);
  await bar(page).getByRole("link", { name: "Settings" }).click();
  await expect(page.getByRole("main").getByLabel("Toolkit")).toContainText("At 1234abc, up to date with origin.");
  await expect(page.getByRole("main").locator(".bg-white")).toHaveCount(0); // flat: no white box
  await expect(side(page)).toHaveCount(0);
  await bar(page).getByRole("link", { name: "agentic-dev" }).click();
  await expect(page).toHaveURL(/#\/$/);
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("All jobs");
  await bar(page).getByRole("link", { name: "Settings" }).click();
  await bar(page).getByRole("link", { name: "Home" }).click();
  await side(page).getByRole("button", { name: /Train the small model/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Train the small model");
  await expect(page.getByRole("button")).toHaveCount(3 + 3 + 8 + 4 + 3 + 1 + 1); // this job started, so it has the log header
  await expect(page).toHaveURL(/#\/$/);
  expect(writes).toEqual([]);
});

test("Desk: the babysit dot is steady ink when idle, blinks when busy, grey when unknown; with none, a link to start one; no job: a muted line, also in the list", async ({ page }) => {
  const writes = await open(page);
  await expect(bar(page).getByRole("link", { name: /Babysit session/ })).toHaveAttribute("href", "claude://claude.ai/code/session_01abc");
  const dot = bar(page).getByTestId("babysit-dot");
  await expect(dot).toHaveClass(/bg-ink/);
  await expect(dot).not.toHaveClass(/animate-pulse-dot/);
  await open(page, { ...STATE, babysit: { url: "https://claude.ai/code/session_01abc", state: "busy" } });
  await expect(dot).toHaveClass(/bg-ink.*animate-pulse-dot|animate-pulse-dot.*bg-ink/);
  await open(page, { ...STATE, babysit: { url: "https://claude.ai/code/session_01abc", state: "unknown" } });
  await expect(dot).toHaveClass(/bg-edge/);
  await open(page, { ...STATE, babysit: null });
  await expect(bar(page).getByRole("link", { name: "New babysit session" })).toHaveAttribute("href", /^claude:\/\/code\/new\?q=Babysit%20the%20vibe%20queue/);
  await expect(dot).toHaveCount(0);
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: [] } }));
  await page.reload();
  await expect(page.getByRole("main").getByText("No job yet.")).toBeVisible();
  await expect(side(page).getByText("No job yet.")).toBeVisible();
  expect(writes).toEqual([]);
});

test.describe("a phone, 390x844", () => {
  test.use({ viewport: { width: 390, height: 844 } });
  const list = side;
  const chip = (page: Page, name: string) => list(page).getByRole("group", { name: "Filter" }).getByRole("button", { name: new RegExp(`^${name}`) });
  const row = (page: Page, title: RegExp) => list(page).getByRole("button", { name: title });
  const stage = (page: Page, name: string) => job(page).getByRole("list").getByRole("button").filter({ hasText: new RegExp(`^${name}`) });

  test("Phone: Home shows the title row, one line of counts and no Summary box, then the filters and the repos with two-line rows; the tab bar is at the bottom", async ({ page }) => {
    const writes = await open(page);
    const title = page.getByRole("heading", { level: 1 });
    await expect(title).toHaveText("agentic-dev");
    await expect(title.getByText("agentic-dev")).toHaveCSS("font-family", /IBM Plex Mono/);
    await expect(title).toHaveCSS("font-size", "22px");
    const titleRow = title.locator("..");
    expect((await titleRow.boundingBox())!.height).toBe(44);
    const babysit = page.getByRole("link", { name: /Babysit session/ });
    await expect(babysit).toHaveAttribute("href", "https://claude.ai/code/session_01abc");
    expect((await babysit.boundingBox())!.y).toBeGreaterThanOrEqual((await titleRow.boundingBox())!.y); // the babysit link is in the title row
    expect((await babysit.boundingBox())!.x).toBeGreaterThan(200);
    await expect(page.getByRole("region", { name: "Summary" })).toHaveCount(0); // no Summary box
    const counts = page.getByRole("list", { name: "Summary" }).getByRole("listitem");
    await expect(counts).toHaveText(["4 need you", "2 running", "2 waiting", "1 merged today"]);
    await expect(counts.first()).toHaveClass(/bg-ink/);
    expect((await page.getByRole("list", { name: "Summary" }).boundingBox())!.height).toBe(24); // one line: the need-you chip's height
    expect((await counts.first().boundingBox())!.y).toBeGreaterThan((await title.boundingBox())!.y); // under the title
    await expect(page.getByText("Next recurring run")).toHaveCount(0); // the next run is on Recurring
    expect((await title.boundingBox())!.x).toBe(20); // the page's 20 px edge
    expect(await list(page).getByRole("group", { name: "Filter" }).boundingBox()).toMatchObject({ x: 20, width: 350 }); // the filter track starts at the 20 px edge
    expect((await list(page).getByText(/^Read-only/).boundingBox())!.x).toBe(20); // so does the footer's hairline
    await expect(repos(page)).toHaveText([/^lab2Sweep/, /^thesis1Next merge: PR #31, by hand/, /^toolkit5fix\(lint\)/]);
    await expect(row(page, /Sweep the learning rate/)).toHaveText("Sweep the learning rateFailedAgent · ended 20 min ago");
    await expect(row(page, /hooks: one more guard/)).toContainText("Queued 50 min");
    for (const r of await list(page).getByRole("region").getByRole("button").all()) expect((await r.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    const targets = [chip(page, "Running"), chip(page, "Open"), chip(page, "Archived"), ...(await tabBar(page).getByRole("link").all()), babysit];
    for (const t of targets) expect((await t.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(list(page)).toContainText("Read-only · updated 15:00");
    await expect(page.getByRole("navigation", { name: "Tabs" })).toHaveCount(0);
    await expect(tabBar(page).getByRole("link")).toHaveText(["Home", "Recurring", "Settings"]);
    await expect(tabBar(page).getByRole("link", { name: "Home" })).toHaveAttribute("aria-current", "page");
    expect((await tabBar(page).boundingBox())!.y + (await tabBar(page).boundingBox())!.height).toBe(844);
    await page.screenshot({ path: "test-results/phone-list.png", fullPage: true });
    await expect(list(page).getByRole("group", { name: "Filter" }).getByRole("button")).toHaveText(["Running2", "Open8", "Archived2"]);
    await chip(page, "Running").click();
    await expect(chip(page, "Running")).toHaveAttribute("aria-pressed", "true");
    await expect(rows(page)).toHaveText([/^Train the small model/, /^docs: trim the README/]);
    await chip(page, "Archived").click();
    await expect(rows(page)).toHaveText([/^feat\(vibe\): state JSON/, /^chore: archived by hand/]);
    expect(writes).toEqual([]);
  });

  test("Phone: a row opens the job screen; a tap on a stage shows its evidence below it, a second tap closes it", async ({ page }) => {
    await page.route("**/dev/api/job/*-review1/round-details.md", (r) =>
      r.fulfill({ body: "**R1** — 2 findings → 2 fixed\n\nweb/a.ts:3 a bug → fixed\n\n**R2** — 0 findings\n", contentType: "text/plain" }),
    );
    const writes = await open(page);
    await row(page, /React queue page/).click();
    await expect(list(page)).toBeHidden();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("agent(queue-ui): React queue page");
    await expect(page.getByRole("main").getByRole("link", { name: "Home" })).toBeVisible();
    for (const name of ["Home", "PR #250 ↗"]) expect((await page.getByRole("main").getByRole("link", { name }).boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(page.getByRole("main").getByRole("link", { name: "PR #250 ↗" })).toHaveAttribute("href", "https://github.com/me/toolkit/pull/250");
    await expect(pill(page)).toHaveText("Needs you");
    await expect(job(page).getByRole("definition")).toHaveCount(0);
    await expect(job(page).getByRole("complementary", { name: "Needs you" })).toHaveText("?Keep the old page one more week?Options: yes · no");
    await expect(job(page).getByRole("list").getByRole("button")).toHaveText([/^Agent/, /^\/code-review/, /^Checks/, /^PR/, /^Merge/]);
    await expect(stage(page, "Merge")).toHaveAttribute("aria-pressed", "true");
    await expect(job(page).getByRole("region", { name: "Stage" })).toHaveText("Merge 1 of 2. Waits for your answer.");
    await stage(page, "/code-review").click();
    await expect(stage(page, "Merge")).toHaveAttribute("aria-pressed", "false");
    const evidence = job(page).getByRole("listitem").filter({ hasText: /^\/code-review/ }).getByRole("region", { name: "Stage" });
    await expect(evidence).toContainText("web/a.ts:3 a bug → fixed");
    await expect(job(page).getByRole("region", { name: "Stage" })).toHaveCount(1);
    const log = job(page).getByRole("region", { name: "Log" });
    const header = log.getByRole("button");
    const line = log.getByText("14:52 Edit: trim the README");
    await expect(header).toHaveAttribute("aria-expanded", "false");
    await expect(header).toHaveText("Log");
    await expect(header.locator("svg")).toHaveCount(0); // no chevron
    expect((await header.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await expect(line).toBeHidden();
    await header.click();
    await expect(line).toBeVisible();
    await header.click();
    await expect(line).toBeHidden();
    await expect(job(page).getByRole("region", { name: "PR text" })).toContainText("WhyA calm page shows only decisions.");
    expect((await job(page).getByRole("region", { name: "PR text" }).getByText("Details").boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await page.screenshot({ path: "test-results/phone-job.png" });
    await stage(page, "/code-review").click();
    await expect(stage(page, "/code-review")).toHaveAttribute("aria-pressed", "false");
    await expect(job(page).getByRole("region", { name: "Stage" })).toHaveCount(0);
    await page.getByRole("main").getByRole("link", { name: "Home" }).click();
    await expect(job(page)).toHaveCount(0);
    await expect(list(page)).toBeVisible();
    expect(writes).toEqual([]);
  });

  test("Phone: Config and prompt fills the screen and closes back to its button", async ({ page }) => {
    const writes = await open(page);
    await row(page, /docs: trim the README/).click();
    const button = job(page).getByRole("button", { name: "Config and prompt" });
    expect((await button.boundingBox())!.height).toBeGreaterThanOrEqual(44);
    await button.click();
    const dialog = page.getByRole("dialog", { name: "Config and prompt" });
    await expect(dialog.getByRole("heading", { level: 3 })).toHaveText(["Config", "Spec", "Prompt"]);
    expect(await dialog.boundingBox()).toEqual({ x: 0, y: 0, width: 390, height: 844 });
    const close = dialog.getByRole("button", { name: "Close" });
    await expect(close.getByText("Esc")).toBeHidden(); // only the ×
    await expect(close.locator("svg")).toBeVisible();
    expect(await close.boundingBox()).toMatchObject({ width: 44, height: 44 });
    await page.screenshot({ path: "test-results/phone-overlay.png" });
    await close.click();
    await expect(dialog).toBeHidden();
    await expect(button).toBeFocused();
    expect(writes).toEqual([]);
  });

  test("Phone: Recurring starts with its title row, then one muted line with the next recurring run, then flat groups; a long line truncates", async ({ page }) => {
    await open(page);
    await tabBar(page).getByRole("link", { name: "Recurring" }).click();
    const title = page.getByRole("heading", { level: 1 });
    await expect(title).toHaveText("Recurring");
    await expect(title).toHaveCSS("font-size", "22px");
    const next = page.getByRole("main").getByText(/^Next recurring run/);
    await expect(next).toHaveText("Next recurring run: proofread (thesis) on 2026-12-10");
    await expect(next).toHaveCSS("color", "rgb(94, 90, 80)"); // muted
    expect((await next.boundingBox())!.y).toBeGreaterThan((await title.boundingBox())!.y);
    expect((await page.getByRole("region", { name: "thesis" }).boundingBox())!.y).toBeGreaterThan((await next.boundingBox())!.y);
    await expect(page.getByRole("main").locator(".bg-white")).toHaveCount(0); // flat: no white box
    const bad = { ...STATE.recurring[0], next_run: null, state: "invalid" as const };
    await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, recurring: [bad, { ...bad, job: "proofread" }] } }));
    await page.reload();
    await expect(page.getByRole("main").getByText("2 recurring jobs are invalid", { exact: true })).toBeVisible(); // no label before it
    await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, recurring: [{ ...STATE.recurring[1], repo: "/home/me/github/agentic-development-toolkit-with-a-long-name" }] } }));
    await page.reload();
    await expect(next).toContainText("proofread (agentic-development-toolkit-with-a-long-name)");
    expect((await next.boundingBox())!.height).toBe(20); // one line
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390);
  });

  test("Phone: the job screen starts with ‹ Home, then the repo line over the title and the buttons under the title; ‹ Home goes back", async ({ page }) => {
    const writes = await open(page);
    await row(page, /React queue page/).click();
    const back = page.getByRole("main").getByRole("link", { name: "Home" });
    await expect(back).toHaveText("Home");
    await expect(back.locator("svg")).toBeVisible(); // the chevron
    await expect(back).toHaveCSS("font-size", "16px");
    await expect(back).toHaveCSS("text-decoration-line", "none");
    await expect(back).toHaveCSS("color", "rgb(43, 74, 155)"); // accent
    const repo = job(page).getByText("toolkit", { exact: true });
    await expect(repo).toHaveAttribute("title", "/home/me/github/toolkit");
    const h1 = page.getByRole("heading", { level: 1 });
    expect((await back.boundingBox())!.y).toBeLessThan((await repo.boundingBox())!.y);
    expect((await h1.boundingBox())!.y - ((await repo.boundingBox())!.y + (await repo.boundingBox())!.height)).toBe(4); // as on the desk
    const config = job(page).getByRole("button", { name: "Config and prompt" });
    expect((await config.boundingBox())!.y).toBeGreaterThan((await h1.boundingBox())!.y + (await h1.boundingBox())!.height - 1); // under the title
    await page.screenshot({ path: "test-results/phone-job-top.png" });
    await back.click();
    await expect(job(page)).toHaveCount(0);
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    expect(writes).toEqual([]);
  });

  test("Phone: a long word in the PR text wraps inside its card", async ({ page }) => {
    await open(page);
    const word = "fix_the_very_long_unbreakable_identifier_name_in_the_queue_runner_state_module_x";
    await page.route("**/dev/api/job/*/pr-body.md", (r) => r.fulfill({ body: PR_BODY.replace("A calm page shows only decisions.", word), contentType: "text/plain" }));
    await row(page, /React queue page/).click();
    await expect(job(page).getByRole("region", { name: "PR text" })).toContainText(word);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(390);
  });

  test("Phone: back closes the job screen, not the page; its entry goes when its job leaves the state; a reload keeps it", async ({ page }) => {
    await open(page);
    await row(page, /Sweep the learning rate/).click();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("Sweep the learning rate");
    await page.goBack();
    await expect(job(page)).toHaveCount(0);
    await expect(row(page, /Sweep the learning rate/)).toBeVisible(); // back closed the job screen, not the page
    await row(page, /staged: ideas pass/).click();
    await expect(job(page)).toBeVisible();
    await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: STATE.jobs.filter((j) => !j.id.endsWith("-ideas")) } }));
    await expect(job(page)).toHaveCount(0, { timeout: 8000 });
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    await page.route("**/dev/api/state", (r) => r.fulfill({ json: STATE }));
    await row(page, /docs: trim the README/).click();
    await page.reload();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("docs: trim the README");
    await page.getByRole("main").getByRole("link", { name: "Home" }).click();
    await expect(job(page)).toHaveCount(0);
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    await page.goForward();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("docs: trim the README");
    await page.route("**/dev/api/state", (r) => r.fulfill({ json: { ...STATE, jobs: STATE.jobs.filter((j) => !j.id.endsWith("-docs")) } }));
    await page.reload(); // The open job left the state, so the reload shows the list.
    await expect(row(page, /Sweep the learning rate/)).toBeVisible();
    await expect.poll(() => page.evaluate(() => history.state)).toBeNull();
    await expect(job(page)).toHaveCount(0);
  });

  test("Phone: the job screen takes the focus; closing it gives the focus back to its row", async ({ page }) => {
    await open(page);
    const r = row(page, /Train the small model/);
    await r.focus();
    await page.keyboard.press("Enter");
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("Train the small model");
    await expect(page.getByRole("heading", { level: 1 })).toBeFocused();
    await page.goBack();
    await expect(r).toBeFocused();
  });

  test("Phone: no button but the filter chips, repo labels, job rows, stage rows, Config and prompt and the log header", async ({ page }) => {
    const writes = await open(page, { ...STATE, paused: true });
    await expect(page.getByText("Paused")).toBeVisible();
    await expect(page.getByRole("button")).toHaveCount(3 + 3 + 8);
    await row(page, /Train the small model/).click();
    await expect(page.getByRole("button")).toHaveCount(4 + 1 + 1);
    expect(writes).toEqual([]);
  });

  test("Phone: Recurring, Settings and Home open from the tab bar", async ({ page }) => {
    await open(page);
    await tabBar(page).getByRole("link", { name: "Recurring" }).click();
    await expect(tabBar(page).getByRole("link", { name: "Recurring" })).toHaveAttribute("aria-current", "page");
    await expect(page.getByRole("region", { name: "thesis" })).toContainText("proofread");
    await expect(page.getByRole("table")).toHaveCount(0);
    await page.screenshot({ path: "test-results/phone-recurring.png", fullPage: true });
    // A server name with hyphens, as rc_servers in bin/vibe gives it, stays on one line.
    await page.route("**/dev/api/settings", (r) => r.fulfill({ json: { commit: "1234abc", toolkit: [], servers: ["agentic-dev-toolkit"], conf: "~/.config/vibe" } }));
    await tabBar(page).getByRole("link", { name: "Settings" }).click();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("Settings");
    expect((await page.getByRole("region", { name: "Session servers" }).getByText("agentic-dev-toolkit").boundingBox())!.height).toBeLessThanOrEqual(24);
    await expect(page.getByRole("heading", { level: 1 })).toHaveCSS("font-size", "22px");
    await expect(page.getByRole("region", { name: "Toolkit" })).toContainText("At 1234abc");
    await expect(page.getByRole("main").locator(".bg-white")).toHaveCount(0); // flat: no white box
    await page.screenshot({ path: "test-results/phone-settings.png", fullPage: true });
    await tabBar(page).getByRole("link", { name: "Home" }).click();
    await expect(list(page)).toBeVisible();
  });

  test("Phone: Home in the tab bar closes a job screen and leaves no history entry, with or without #/ in the URL", async ({ page }) => {
    await open(page);
    const length = () => page.evaluate(() => history.length);
    for (const hash of ["", "#/"]) {
      if (hash) await tabBar(page).getByRole("link", { name: "Home" }).click(); // the URL is #/
      await expect.poll(() => page.evaluate(() => location.hash)).toBe(hash);
      await row(page, /docs: trim the README/).click();
      await expect(job(page)).toBeVisible();
      const n = await length();
      await tabBar(page).getByRole("link", { name: "Home" }).click();
      await expect(job(page)).toHaveCount(0);
      await expect(list(page)).toBeVisible();
      expect(await page.evaluate(() => history.state)).toBeNull();
      expect(await length()).toBe(n); // Back cannot open the job again
    }
  });

  test("Phone: Tab through the list: the tab bar never covers the focused row", async ({ page }) => {
    await open(page);
    const bar = (await tabBar(page).boundingBox())!;
    for (let i = 0; i < 40; i++) {
      await page.keyboard.press("Tab");
      const box = await page.evaluate(() => (document.activeElement?.matches("button[data-job]") ? document.activeElement.getBoundingClientRect().toJSON() : null));
      if (box) expect(box.bottom).toBeLessThanOrEqual(bar.y);
      if (await page.evaluate(() => document.activeElement?.closest("nav[data-tab-bar]") !== null)) break; // past the list
    }
  });

  test("Phone: a tab opens at its top, also after a scroll down the list", async ({ page }) => {
    const more = Array.from({ length: 30 }, (_, i) => ({ ...STATE.jobs[2], id: `20261209-14${String(i).padStart(2, "0")}30-toolkit-more${i}`, title: `More ${i}` }));
    const rows = Array.from({ length: 30 }, (_, i) => ({ ...STATE.recurring[0], job: `job-${i}` })); // Recurring is long too, so its scroll is not cut to 0
    await open(page, { ...STATE, jobs: [...STATE.jobs, ...more], recurring: [...STATE.recurring, ...rows] });
    await page.evaluate(() => scrollTo(0, document.documentElement.scrollHeight));
    await expect.poll(() => page.evaluate(() => scrollY)).toBeGreaterThan(1000);
    await tabBar(page).getByRole("link", { name: "Recurring" }).click();
    await expect(page.getByRole("heading", { level: 1 })).toHaveText("Recurring");
    await expect.poll(() => page.evaluate(() => scrollY)).toBe(0);
  });

  test("Phone: Home Screen app: index.html links the manifest and the icon", async ({ page, request }) => {
    await open(page);
    await expect(page.locator('link[rel="manifest"]')).toHaveAttribute("href", "./manifest.webmanifest");
    const manifest = await (await request.get("manifest.webmanifest")).json();
    expect(manifest).toMatchObject({ name: "agentic-dev", short_name: "agentic-dev", display: "standalone", start_url: "./", scope: "./", theme_color: "#fbfaf6" });
    await expect(page.locator('meta[name="apple-mobile-web-app-title"]')).toHaveAttribute("content", "agentic-dev");
    expect((await request.get("apple-touch-icon.png")).status()).toBe(200);
    await expect(page.locator('link[rel="icon"][type="image/svg+xml"]')).toHaveAttribute("href", "./favicon.svg");
    await expect(page.locator('link[rel="icon"][sizes="32x32"]')).toHaveAttribute("href", "./favicon-32.png");
    expect((await request.get("favicon.svg")).status()).toBe(200);
    expect((await request.get("favicon-32.png")).status()).toBe(200);
  });
});
