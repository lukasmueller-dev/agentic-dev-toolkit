import { expect, type Page } from "@playwright/test";
import type { State, Step } from "../src/api";
import { JOB_FILE, NOW, PR_BODY, PROMPT_MD, SPEC_MD, STATE } from "../src/lib/fixture";

/** The jobs' Claude login in the settings fixture. The method is the token file. */
export const LOGIN = { loggedIn: true, method: "token", email: "jobs@example.com", org: "Example Org", plan: "max", expires: "2027-12-01T10:00:00Z" };

/** Opens the page with the fixture state and the clock fixed at NOW, then clicks the job row ROW if given. Records each non-GET request in `writes`. */
export async function open(page: Page, state = STATE, row?: RegExp) {
  await page.clock.setFixedTime(NOW * 1000);
  const writes: string[] = [];
  page.on("request", (r) => r.method() !== "GET" && writes.push(`${r.method()} ${r.url()}`));
  await page.route("**/dev/api/state", (r) => r.fulfill({ json: state }));
  await page.route("**/dev/api/settings", (r) => r.fulfill({ json: { commit: "1234abc", toolkit: [], servers: ["toolkit", "thesis"], conf: "~/.config/vibe", login: LOGIN } }));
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
export const withSteps = (steps: Step[]): State => ({
  ...STATE,
  jobs: STATE.jobs.map((j) => (j.id.endsWith("-docs") ? { ...j, steps } : j)),
});
// Give each step the role vibe-state gives it.
const role = (name: string): Step["role"] => (["app", "blast-radius"].includes(name) ? "check" : /^(code|unslop)/.test(name) ? "fix" : null);
export const at = (name: string, state: Step["state"], dir: string | null): Step => ({ name, state, text: "", dir, cmd: "make", role: role(name) });

export const side = (page: Page) => page.getByRole("navigation", { name: "Jobs by repo" });
export const bar = (page: Page) => page.getByRole("banner");
export const filter = (page: Page, name: string) => side(page).getByRole("group", { name: "Filter" }).getByRole("button", { name: new RegExp(`^${name}`) });
export const repos = (page: Page) => side(page).getByRole("region");
export const rows = (page: Page) => side(page).locator("button[data-job]"); // the job rows, not the repo labels
export const pill = (page: Page) => page.getByRole("main").getByRole("article").getByTestId("pill");
export const job = (page: Page) => page.getByRole("main").getByRole("article");
// A card's name starts with its badge word, so find it by its text.
export const card = (page: Page, name: string) => job(page).getByRole("list").getByRole("button").filter({ hasText: new RegExp(`^${name}`) });
export const tabBar = (page: Page) => page.getByRole("navigation", { name: "Views" });
export const graph = (page: Page) => job(page).getByRole("region", { name: "Graph of the pipeline" });
export const home = (page: Page) => page.getByRole("main").getByRole("region", { name: "All jobs" });
export const boxOf = (page: Page, name: string) => graph(page).locator("li[data-box]").filter({ has: page.getByRole("button").filter({ hasText: new RegExp(`^${name}`) }) });
