#!/usr/bin/env bun
/**
 * Serve on a proven origin, then measure the claims in ADR-017/ADR-021 in real
 * Chrome.
 *
 * This is the evidence script, not a smoke test: every field it prints is a
 * sentence from an ADR. It starts the bundled server on the origin
 * `pick-port.js` resolves — which is verified to answer as *this* server, so a
 * squatter forwarding `localhost:3000` cannot make the run measure somebody
 * else's app — drives the locally installed Google Chrome, and prints JSON.
 *
 *   bun scripts/verify-origin.mjs
 *   VERIFY_USE_RUNNING=1 BASE_URL=http://<ip>:3000 bun scripts/verify-origin.mjs
 *     # measure an already-running server instead of spawning dist-server
 *
 * The measurements, and the claim each one settles:
 *
 *   home            one first-party script, no retired runtime global, hydrated
 *   nav             a click is a document request that navigates, not a swap
 *   prefetch        the head carries exactly one nonced speculation-rules block
 *   cache           the document is `private, max-age=10` and carries no ETag
 *   theme           a theme choice persists through a real navigation
 *   drawer          the CSS-only drawer closes on Escape, with focus on <body>
 *   errors          the run produced no console or page errors
 */
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import { chromium } from "playwright-core";
import { resolvePort } from "./pick-port.js";

const CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";

// `BASE_URL` is exported by the Makefile with a default of
// `http://localhost:3000`, so it is always set — including when nothing is
// listening there. Treating its presence as "a server is already running" made
// `make verify` skip the spawn and drive Chrome at a dead port. The server is
// started unless the caller explicitly opts into an existing one, which is a
// separate variable rather than a defaulted one.
const existing = process.env.VERIFY_USE_RUNNING === "1" ? process.env.BASE_URL : null;
const { port, baseUrl } = existing
  ? { port: process.env.PORT ?? "3000", baseUrl: existing }
  : await resolvePort({});
console.log(`[verify] origin = ${baseUrl}`);

// `resolvePort` binds to prove the port is free and then releases it, so a
// squatter can take the port in the gap between the two. The measurement is
// only evidence if the answer on `${baseUrl}` is this checkout's server: pin
// the origin to the `PORT` we just proved, and confirm a marker that only this
// repo's bundle emits before a single claim is read.
const serverEnv = { ...process.env, PORT: String(port), BASE_URL: baseUrl, RATE_LIMIT_MAX: "0" };

async function answersAsThisServer(origin) {
  try {
    const res = await fetch(`${origin}/en`, { signal: AbortSignal.timeout(4000) });
    if (!res.ok) return false;
    const body = await res.text();
    // The shell's own markers: the hydration key attribute and the nonced
    // speculation-rules block this repo's `App.Layout.Head` emits. Another
    // app answering on the port has neither.
    return body.includes("_hk=") && body.includes('type="speculationrules"');
  } catch {
    return false;
  }
}

let server = null;
if (existing) {
  if (!(await answersAsThisServer(baseUrl))) {
    throw new Error(`${baseUrl} is not serving this checkout; nothing measured`);
  }
} else {
  // Probe before spawning: an already-serving origin would satisfy the
  // readiness loop immediately and every claim below would describe that
  // server, not the one this run built.
  if (await answersAsThisServer(baseUrl)) {
    throw new Error(`${baseUrl} already serves this app; rerun with VERIFY_USE_RUNNING=1 to measure it`);
  }
  server = spawn("bun", ["dist-server/server.js"], {
    env: serverEnv,
    stdio: ["ignore", "ignore", "inherit"],
  });

  // Every path out of this script — success, a thrown error, the watchdog —
  // must take the server this run started with it. A leaked `dist-server`
  // keeps the port bound and the *next* run measures it instead of a fresh
  // build, which is exactly how a stale bundle gets reported as a pass.
  const stopServer = () => {
    if (server !== null && server.exitCode === null && server.signalCode === null) {
      server.kill("SIGKILL");
    }
  };
  process.on("exit", stopServer);
  let running = false;
  server.on("exit", (code, signal) => {
    if (running) return;
    console.error(`[verify] server exited before answering (code ${code}, signal ${signal})`);
    process.exit(2);
  });
  const deadline = Date.now() + 30_000;
  for (;;) {
    if (await answersAsThisServer(baseUrl)) break;
    if (Date.now() > deadline) {
      stopServer();
      throw new Error(`server did not start at ${baseUrl}`);
    }
    await new Promise((r) => setTimeout(r, 200));
  }
  running = true;
}

// `networkidle` waits for 500 ms of silence, and a dev-mode page keeps a
// `/dev/live-reload` EventSource open, so it never goes idle. This run serves
// the production bundle (no live reload), but the measurement should not
// depend on that: wait for the DOM and the hydration marker instead.
const DOM_READY = { waitUntil: "domcontentloaded" };

// A hung run is worse than a failed one — it leaves the spawned server behind
// and the caller learns nothing. Bound the whole measurement.
const watchdog = setTimeout(() => {
  console.error("[verify] timed out after 90s");
  if (server !== null) server.kill("SIGKILL");
  process.exit(2);
}, 90_000);
watchdog.unref?.();

const browser = await chromium.launch(existsSync(CHROME) ? { executablePath: CHROME } : {});
const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
const errors = [];
page.on("console", (m) => {
  if (m.type() === "error") errors.push(m.text());
});
page.on("pageerror", (e) => errors.push(String(e)));

const result = { origin: baseUrl };

// 1. The document: one first-party script, no retired runtime, hydrated.
const homeResponse = await page.goto(`${baseUrl}/en`, DOM_READY);
const homeHeaders = homeResponse?.headers() ?? {};
result.home = await page.evaluate(() => ({
  title: document.title,
  datastar: typeof window.datastar,
  scripts: [...document.querySelectorAll("script[src]")].map((s) => s.getAttribute("src")),
  hydrated: typeof window._$HY !== "undefined",
  content: document.querySelector("#content")?.id ?? null,
  pageTitle: document.querySelector("#content")?.getAttribute("data-page-title") ?? null,
}));

// 2. ADR-021: the cache policy is what makes the prefetch reusable, and the
//    document is private because of its nonce.
result.cache = {
  cacheControl: homeHeaders["cache-control"] ?? null,
  etag: homeHeaders["etag"] ?? null,
  vary: homeHeaders["vary"] ?? null,
  csp: (homeHeaders["content-security-policy"] ?? "").includes("'unsafe-eval'")
    ? "UNSAFE-EVAL"
    : "no unsafe-eval",
};

// 3. One nonced speculation-rules block in the head, and every link a plain
//    anchor — prefetch lives on the document, never on the link.
result.prefetch = await page.evaluate(() => {
  const blocks = [...document.querySelectorAll('script[type="speculationrules"]')];
  const parsed = blocks.map((b) => {
    try {
      return JSON.parse(b.textContent ?? "{}");
    } catch {
      return null;
    }
  });
  return {
    blocks: blocks.length,
    nonced: blocks.filter((b) => b.hasAttribute("nonce")).length,
    rules: parsed.map((p) => Object.values(p ?? {}).flat().length),
    anchors: document.querySelectorAll("a[href]").length,
    anchorsWithPrefetchAttr: document.querySelectorAll("a[data-prefetch], a[rel~='prefetch']").length,
  };
});

// 4. A click is a document request: the URL changes, a navigation happened,
//    and the freshly loaded page is hydrated again.
await page.goto(`${baseUrl}/en`, DOM_READY);
const clicked = await Promise.all([
  page.waitForURL("**/en/about", DOM_READY),
  page.click("header a[href='/en/about']"),
]).then(() => true).catch(() => false);
result.nav = {
  clicked,
  url: page.url(),
  hydrated: await page.evaluate(() => typeof window._$HY !== "undefined"),
  title: await page.title(),
};

// 5. The theme survives a real navigation (localStorage + the pre-paint script,
//    not a client-side store that a document request would lose).
await page.goto(`${baseUrl}/en`, DOM_READY);
await page.evaluate(() => {
  localStorage.setItem("theme", "dark");
});
await page.goto(`${baseUrl}/en/about`, DOM_READY);
result.theme = await page.evaluate(() => {
  const pref = localStorage.getItem("theme");
  const attribute = document.documentElement.getAttribute("data-theme");
  return {
    // The value written before the navigation and the attribute applied after
    // it, side by side — the claim is that the second follows from the first
    // across a document boundary, not merely that both exist.
    stored: pref,
    attribute,
    // `dark` is stored as a preference and applied as `pohjola-dark`; this is
    // the assertion, so a mismatch cannot print as a neutral "dark, dark".
    persisted: pref === "dark" && attribute === "pohjola-dark",
  };
});

// 6. Escape closes the CSS-only drawer, where focus stays on <body>.
await page.setViewportSize({ width: 390, height: 844 });
await page.goto(`${baseUrl}/en`, DOM_READY);
await page.locator("label.drawer-button[for='site-drawer']").click();
await page.waitForTimeout(200);
result.drawer = { opened: await page.locator("#site-drawer").isChecked() };
await page.keyboard.press("Escape");
await page.waitForTimeout(250);
result.drawer.closed = !(await page.locator("#site-drawer").isChecked());

result.errors = errors;
console.log(JSON.stringify(result, null, 2));

await browser.close();
if (server !== null) server.kill("SIGTERM");
process.exit(errors.length === 0 ? 0 : 1);
