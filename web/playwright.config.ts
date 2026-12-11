import { defineConfig } from "@playwright/test";
import { existsSync, readdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

/** $VIBE_TEST_BROWSER, else the first headless shell in the cache: `playwright install` cannot download in a job. */
function shell(): string | undefined {
  if (process.env.VIBE_TEST_BROWSER) return process.env.VIBE_TEST_BROWSER;
  const cache = join(homedir(), ".cache/ms-playwright");
  for (const dir of existsSync(cache) ? readdirSync(cache).filter((d) => d.startsWith("chromium_headless_shell-")) : []) {
    for (const sub of readdirSync(join(cache, dir))) {
      const path = join(cache, dir, sub, "chrome-headless-shell");
      if (existsSync(path)) return path;
    }
  }
  return undefined;
}

// The built page under /dev/, as behind `tailscale serve --set-path /dev`.
const URL = "http://127.0.0.1:4174/dev/";

export default defineConfig({
  testDir: "e2e",
  fullyParallel: true,
  reporter: "line",
  // --disable-gpu: in the job sandbox each screenshot fails with "Unable to capture screenshot" without it
  use: { baseURL: URL, viewport: { width: 1440, height: 1000 }, launchOptions: { executablePath: shell(), args: ["--disable-gpu"] } },
  webServer: { command: "npx vite preview --base /dev/ --port 4174 --strictPort", url: URL },
});
