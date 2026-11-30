import { defineConfig, devices } from "@playwright/test";
import { resolvePort } from "./scripts/pick-port.js";

// `BASE_URL` is exported by the Makefile with a default of
// `http://localhost:3000`, so it is *always* set — including when nothing is
// listening there. Treating its presence as "a server is already running" made
// `make test/e2e` skip the webServer and drive the browser at a dead port
// (every spec failed with ERR_CONNECTION_REFUSED). Measuring an existing
// server is now an explicit opt-in (`E2E_USE_RUNNING=1`); otherwise the port is
// bound-and-proved the same way `make dev` and `make verify` do it, so a busy
// 3000 moves the whole run to 3001 instead of testing nothing.
//
// The resolution must happen exactly once per *run*, not once per process.
// Playwright imports this file in the runner and again in every worker, so a
// probe here is not a pure read of the environment — by the second import the
// webServer has already bound the port, the probe reports it busy, and the
// workers end up pointing at a port nobody serves (`ERR_CONNECTION_REFUSED at
// http://localhost:3007/en` while the server listened on 3002: three workers,
// three different answers). The first import therefore records its decision in
// the environment, which workers inherit, and later imports read it back.
const MEMO = "POHJOLA_E2E_ORIGIN";

const useRunning = process.env.E2E_USE_RUNNING === "1" && process.env.BASE_URL;

async function origin() {
  const seen = process.env[MEMO];
  if (seen) return JSON.parse(seen);
  const resolved = useRunning
    ? { port: process.env.PORT || "3000", baseUrl: process.env.BASE_URL }
    : await resolvePort({});
  process.env[MEMO] = JSON.stringify(resolved);
  return resolved;
}

const { port, baseUrl } = await origin();

export default defineConfig({
  testDir: "./e2e",
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: "html",
  use: {
    baseURL: baseUrl,
    trace: "on-first-retry",
  },
  projects: [
    {
      name: "chromium",
      use: { ...devices["Desktop Chrome"] },
    },
    {
      name: "no-js",
      testMatch: "**/nojs.spec.js",
      use: {
        ...devices["Desktop Chrome"],
        javaScriptEnabled: false,
      },
    },
  ],
  ...(useRunning
    ? {}
    : {
        webServer: {
          // `make run` rebinds with the same resolver, and `PORT` pins it to
          // the port proved free above — the alternative is a run that waits
          // 180s for a readiness URL nobody is serving.
          env: { PORT: String(port), BASE_URL: baseUrl, RATE_LIMIT_MAX: "0" },
          command: "make run",
          url: `${baseUrl}/en`,
          reuseExistingServer: !process.env.CI,
          timeout: 180_000,
        },
      }),
});
