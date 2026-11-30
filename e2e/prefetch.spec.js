import { test, expect } from "@playwright/test";

// ADR-021: navigation is a cross-document request, and the SPA *feel* comes
// from the request happening early — not from avoiding it. One nonced
// Speculation Rules block (`eagerness: "moderate"`) starts the document
// request on hover; the click then finds it in the prefetch cache.
//
// These tests are the evidence the ADR cites. They assert the mechanism, not
// a stopwatch: wall-clock thresholds flake on a busy CI box, while
// `fromPrefetchCache` is a fact about what the browser did.

async function cdpSession(context, page) {
  const cdp = await context.newCDPSession(page);
  await cdp.send("Network.enable");
  const requests = [];
  const responses = new Map();
  cdp.on("Network.requestWillBeSent", (e) => {
    if (e?.request?.url) requests.push(e.request.url);
  });
  cdp.on("Network.responseReceived", (e) => {
    const r = e?.response;
    if (!r?.url) return;
    responses.set(e.requestId, {
      url: r.url,
      prefetch: !!r.fromPrefetchCache,
      disk: !!r.fromDiskCache,
    });
  });
  return { requests, responses };
}

// The nav renders the same route in several places (desktop bar, drawer, etc.);
// only one is visible at a time, and only a visible link can be hovered.
function aboutLink(page) {
  return page.locator('a[href="/en/about"]:visible').first();
}

test("the head carries one nonced speculation-rules block", async ({
  page,
  request,
}) => {
  // The nonce cannot be asserted from the DOM: Chrome hides `nonce` on script
  // elements after parsing specifically so CSS selectors cannot exfiltrate it,
  // so the live attribute reads as "". The contract is about the bytes the
  // server sent, so assert on those.
  const markup = await (await request.get("/en")).text();
  const blocks =
    markup.match(/<script nonce="[^"]+" type="speculationrules">[^<]*<\/script>/g) ?? [];
  expect(blocks, "exactly one nonced speculation-rules script").toHaveLength(1);

  const body = /type="speculationrules">([^<]*)<\/script>/.exec(blocks[0])[1];
  const rules = JSON.parse(body);
  expect(rules.prefetch).toHaveLength(1);
  expect(rules.prefetch[0].eagerness).toBe("moderate");
  expect(rules.prefetch[0].where.href_matches).toBe("/*");
  // Prerender would be a second hydration of a page that already hydrates
  // `<body>`; the ADR rejects it, so a regression to prerender must fail here.
  expect(rules.prerender).toBeUndefined();

  // And it is present in the live head as a script the browser accepted.
  await page.goto("/en");
  await expect(page.locator('script[type="speculationrules"]')).toHaveCount(1);
});

test("hovering a nav link starts the document request, before any click", async ({
  page,
  context,
}) => {
  const { requests, responses } = await cdpSession(context, page);
  await page.goto("/en");
  await page.waitForLoadState("load");

  await aboutLink(page).hover();
  await page.waitForTimeout(2500);

  const prefetched = [...responses.values()].filter((r) =>
    r.url.endsWith("/en/about"),
  );
  expect(prefetched.length, "hover must issue the document request").toBeGreaterThan(0);
  expect(prefetched.some((r) => r.prefetch), "request must be a prefetch").toBe(true);
  expect(requests.some((u) => u.endsWith("/en/about"))).toBe(true);
});

test("the click is served from the prefetch cache", async ({ page, context }) => {
  const { responses } = await cdpSession(context, page);
  await page.goto("/en");
  await page.waitForLoadState("load");

  const link = aboutLink(page);
  await link.hover();
  await page.waitForTimeout(2500);
  await link.click();
  await page.waitForLoadState("load");

  const served = [...responses.values()].filter((r) =>
    r.url.endsWith("/en/about"),
  );
  expect(
    served.some((r) => r.prefetch),
    "the click must reuse the prefetched response",
  ).toBe(true);
  await expect(page.locator("h1")).toBeVisible();
});

test("a prefetched document is still a real navigation, not a client swap", async ({
  page,
  context,
}) => {
  await page.goto("/en");
  await page.waitForLoadState("load");

  // Record a value on the current window. A client-side router would preserve
  // it in place; a real document navigation destroys the window. That
  // distinction is the whole architecture, so it is worth pinning.
  await page.evaluate(() => {
    window.__pohjolaMarker = "pre-navigation";
  });

  const link = aboutLink(page);
  await link.hover();
  await page.waitForTimeout(2500);
  await link.click();
  await page.waitForLoadState("load");

  const marker = await page.evaluate(() => window.__pohjolaMarker ?? null);
  expect(marker, "a document navigation clears the previous window").toBeNull();
  await expect(page).toHaveURL(/\/en\/about$/);
});

test("with JavaScript off, the rules are inert and links still navigate", async ({
  browser,
}) => {
  // The no-JS contract: prefetch is an optimisation, never a requirement.
  // A separate context is the only way to disable JS for an existing browser.
  const context = await browser.newContext({ javaScriptEnabled: false });
  const page = await context.newPage();
  await page.goto("/en");
  await page.locator('a[href="/en/about"]:visible').first().click();
  await page.waitForLoadState("load");
  await expect(page).toHaveURL(/\/en\/about$/);
  await expect(page.locator("h1")).toBeVisible();
  await context.close();
});
