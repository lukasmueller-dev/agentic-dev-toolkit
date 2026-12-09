import { expect, test, type Page } from "@playwright/test";
import { PR_BODY, STATE } from "../src/lib/fixture";

/** The page with the fixture state; each POST body lands in posts by verb. */
async function open(page: Page, login = true) {
  const posts: Record<string, unknown[]> = {};
  await page.route("**/queue/api/state", (r) => r.fulfill({ json: STATE }));
  await page.route("**/queue/api/whoami", (r) => (login ? r.fulfill({ json: { login: "me@example.com" } }) : r.fulfill({ status: 403, json: { error: "login" } })));
  await page.route("**/queue/api/settings", (r) => r.fulfill({ json: { commit: "1234abc", toolkit: [], servers: ["toolkit", "thesis"], conf: "~/.config/vibe" } }));
  await page.route("**/queue/api/job/*/pr-body.md", (r) => r.fulfill({ body: PR_BODY, contentType: "text/plain" }));
  await page.route("**/queue/api/job/*/log/stream", (r) =>
    r.fulfill({ contentType: "text/event-stream", body: 'data: "14:52 Edit: trim the README"\n\nevent: end\ndata: \n\n' }),
  );
  await page.route(/\/queue\/api\/(?!state|whoami|settings|job)([a-z-]+)$/, (r) => {
    const verb = new URL(r.request().url()).pathname.split("/").pop()!;
    (posts[verb] ??= []).push(r.request().postDataJSON());
    return r.fulfill({ json: { code: 0, out: "" } });
  });
  await page.goto("./");
  await expect(page.getByRole("heading", { name: "3 things need you" })).toBeVisible();
  return posts;
}

test("Home: needs you, summary, since, repos; the panel opens on the first needs-you job", async ({ page }) => {
  const posts = await open(page);
  await expect.poll(() => posts.seen?.length).toBe(1); // seen goes out once at load
  await expect(page.getByLabel("Summary")).toContainText("1 job runs · 2 wait");
  await expect(page.getByLabel("Since your last visit")).toContainText("Merged: feat(vibe): state JSON");
  const panel = page.getByRole("complementary", { name: "Job" });
  await expect(panel).toContainText("Done. Checks passed. Merges after your answer.");
  await expect(panel.getByRole("region", { name: "PR" })).toContainText("A calm page shows only decisions.");
  await expect(page).toHaveTitle("(3) vibe queue");
  await page.screenshot({ path: "test-results/home-1440.png", fullPage: true });
});

test("an option button answers the line with choose; a click on a row changes the panel", async ({ page }) => {
  const posts = await open(page);
  await page.getByRole("list").getByRole("button", { name: "yes" }).click();
  await expect.poll(() => posts.choose).toEqual([{ id: "20261209-100000-toolkit-queue-ui", line: "2", option: "yes" }]);
  await page.getByRole("button", { name: /Sweep the learning rate/ }).click();
  const panel = page.getByRole("complementary", { name: "Job" });
  await expect(panel.getByText("Failed.")).toHaveClass(/text-danger/);
  await expect(panel.getByRole("link", { name: "Job page ↗" })).toHaveAttribute("href", "https://desk.example.ts.net/lab/#/sweep");
  await page.getByRole("button", { name: /docs: trim the README/ }).click();
  await expect(panel.getByRole("region", { name: "Log" })).toContainText("14:52 Edit: trim the README");
});

test("Drop opens a dialog that names the job: Esc cancels, Enter confirms; Retry opens its note field on the click", async ({ page }) => {
  const posts = await open(page);
  await page.getByRole("button", { name: /hooks: one more guard/ }).click();
  const panel = page.getByRole("complementary", { name: "Job" });
  await expect(panel.getByRole("button", { name: "Retry with note" })).toHaveCount(0); // not for a queued job
  await panel.getByRole("button", { name: "Drop" }).click();
  await expect(page.getByRole("dialog")).toContainText("Drop hooks (toolkit)?");
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await panel.getByRole("button", { name: "Drop" }).click();
  await page.keyboard.press("Enter");
  await expect.poll(() => posts.cancel).toEqual([{ id: "20261209-141000-toolkit-hooks" }]);
  await page.getByRole("button", { name: /Sweep the learning rate/ }).click();
  await expect(panel.getByLabel("Note")).toHaveCount(0);
  await panel.getByRole("button", { name: "Retry with note" }).click();
  await panel.getByLabel("Note").fill("Use a smaller grid.");
  await panel.getByRole("button", { name: "Retry", exact: true }).click();
  await expect.poll(() => posts.retry).toEqual([{ id: "20261209-120000-lab-sweep", note: "Use a smaller grid." }]);
});

test("without the login the page shows no button", async ({ page }) => {
  await open(page, false);
  await expect(page.getByRole("main").getByRole("button", { name: /yes|Drop|Merge|Pause/ })).toHaveCount(0);
  await expect(page.getByRole("button", { name: "Pause" })).toHaveCount(0);
});

test("Recurring and Settings tabs; Remove asks first", async ({ page }) => {
  const posts = await open(page);
  await page.getByRole("link", { name: "Recurring" }).click();
  await expect(page.getByRole("region", { name: "thesis" })).toContainText("2026-12-10");
  await page.getByRole("region", { name: "thesis" }).getByRole("button", { name: "Run now" }).click();
  await expect.poll(() => posts.run).toEqual([{ repo: "/home/me/github/thesis", job: "proofread" }]);
  await page.getByRole("link", { name: "Settings" }).click();
  await expect(page.getByLabel("Toolkit")).toContainText("At 1234abc, up to date with origin.");
  await page.getByRole("region", { name: "Session servers" }).getByRole("button", { name: "Remove" }).first().click();
  await expect(page.getByRole("dialog")).toContainText("claude-rc@toolkit");
  await page.keyboard.press("Enter");
  await expect.poll(() => posts["server-remove"]).toEqual([{ server: "toolkit" }]);
});

test("a phone shows one column", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page);
  const needs = await page.getByRole("list").boundingBox();
  const panel = await page.getByRole("complementary", { name: "Job" }).boundingBox();
  expect(panel!.y).toBeGreaterThan(needs!.y + needs!.height);
  await page.screenshot({ path: "test-results/home-390.png", fullPage: true });
});
