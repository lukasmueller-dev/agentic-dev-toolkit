import { expect, test, type Page } from "@playwright/test";
import { PR_BODY, STATE } from "../src/lib/fixture";
import { job, open, pill, repos, rows, side, tabBar } from "./helpers";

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
    await expect(page.getByRole("region", { name: "Queue" })).toContainText("Claude loginUnknown."); // no login in the settings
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
