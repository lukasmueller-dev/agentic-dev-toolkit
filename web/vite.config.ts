import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
import { fileURLToPath } from "node:url";
import { defineConfig, type Plugin } from "vitest/config";

// The built page runs only its own files: HTML an agent wrote into a note or PR text runs no script.
const CSP = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; object-src 'none'; frame-src 'none'; base-uri 'none'; form-action 'none'";
const csp: Plugin = {
  name: "csp",
  apply: "build", // the dev server injects inline scripts
  transformIndexHtml: () => [{ tag: "meta", attrs: { "http-equiv": "Content-Security-Policy", content: CSP }, injectTo: "head-prepend" }],
};

// base ./: one build works under /dev/ and the old /queue/. tailscale serves the build at /dev/ and proxies /dev/api to bin/vibe-web.
export default defineConfig({
  base: "./",
  plugins: [react(), tailwindcss(), csp],
  resolve: { alias: { "@": fileURLToPath(new URL("src", import.meta.url)) } },
  // npm run dev: open /dev/. At / the page finds no API.
  server: { proxy: { "/dev/api": "http://127.0.0.1:7341", "/queue/api": "http://127.0.0.1:7341" } },
  test: { include: ["src/**/*.test.{ts,tsx}"] },
});
