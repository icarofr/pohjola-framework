// Prefetch / cache behaviour: measured, not assumed.
//
// This file exists because reasoning about these headers predicted the wrong
// answer twice. Every assertion here was arrived at by running a real browser
// and reading CDP's fromDiskCache / fromPrefetchCache, which the Playwright
// request API does not expose.
//
// Current policy (ADR-021): every successful document is `private, max-age=10`
// with no validator; errors are `no-store`; redirects are `no-store`; the
// sitemap is publicly cacheable and robots is not. `private` is load-bearing:
// a document embeds a per-request CSP nonce, so a shared cache must never
// replay one visitor's nonce to everyone else.
//
// If you change the cache policy, these tests fail. That is deliberate: the
// change should be a visible decision, not a silent behaviour shift.
import { test, expect } from "@playwright/test";

const TARGET = "/en/guarantees";

test("HTML responses are private and carry no validators", async ({
  request,
}) => {
  // Deterministic — no browser cache involved.
  //
  // These are successful full pages, so `private` prevents a shared cache from
  // replaying one visitor's per-request CSP nonce. `max-age` is required because
  // without a freshness lifetime the response is never reusable, with no
  // validator to revalidate against — so nothing is reused and the prefetch
  // becomes pure overhead. No ETag/Last-Modified is emitted; the max-age is the
  // whole freshness story. See App.Server.htmlCacheControl.
  for (const path of ["/en", "/en/about", TARGET]) {
    const res = await request.get(path);
    expect(res.status()).toBe(200);
    const h = res.headers();
    expect(h["cache-control"], `${path} cache-control`).toBe(
      "private, max-age=10",
    );
    expect(h["etag"], `${path} etag`).toBeUndefined();
    expect(h["last-modified"], `${path} last-modified`).toBeUndefined();
    expect(h["expires"], `${path} expires`).toBeUndefined();
  }
});

test("sitemap is shared-cacheable; robots is no-store", async ({ request }) => {
  const sitemap = await request.get("/sitemap.xml");
  expect(sitemap.status()).toBe(200);
  expect(sitemap.headers()["cache-control"]).toBe("public, max-age=86400");
  const robots = await request.get("/robots.txt");
  expect(robots.status()).toBe(200);
  expect(robots.headers()["cache-control"]).toBe("no-store");
});

test("static assets carry year-long immutable cache headers", async ({
  request,
}) => {
  const res = await request.get("/css/styles.css");
  expect(res.status()).toBe(200);
  const h = res.headers();
  expect(h["etag"] ?? h["last-modified"]).toBeTruthy();
  expect(h["cache-control"]).toBe("public, max-age=31536000, immutable");
  expect(h["cdn-cache-control"]).toBe("public, max-age=31536000, immutable");
  expect(h["cloudflare-cdn-cache-control"]).toBe(
    "public, max-age=31536000, immutable",
  );
});

test("there is exactly one response shape per URL", async ({ request }) => {
  // ADR-021: with no patch transport, a request header cannot select a second
  // representation. `Vary` on a request header that no longer changes anything
  // would be a lie told to every cache, so it must be absent too.
  const plain = await request.get("/en/about");
  const withOldHeader = await request.get("/en/about", {
    headers: { "datastar-request": "true", "sec-fetch-site": "same-origin" },
  });

  for (const res of [plain, withOldHeader]) {
    expect(res.status()).toBe(200);
    expect(res.headers()["content-type"]).toContain("text/html");
    const raw = await res.text();
    expect(raw.toLowerCase()).toContain("<!doctype");
    expect(raw).toContain("<html");
    expect(raw).toContain('id="content"');
    expect(raw).toContain('data-page-title');
    expect(raw).toContain('data-template="site-header"');
  }

  const h = withOldHeader.headers();
  expect(h["cache-control"]).toBe("private, max-age=10");
  expect(h["vary"] ?? "").not.toContain("datastar-request");
  expect(h["etag"]).toBeUndefined();
});

test("the emitted Cache-Control survives the Bun bridge", async ({
  request,
}) => {
  // The ContractSpec assertion models the bridge (tuple ordering + Headers.set).
  // This exercises it: the header below is what the bridge actually emitted, so
  // a bridge change breaks this even if the unit-level model stays green.
  const err = await request.get("/en/definitely-not-a-route");
  expect(err.headers()["cache-control"], "error through the bridge").toBe(
    "no-store",
  );
  const ok = await request.get("/en/about");
  expect(ok.headers()["cache-control"], "success through the bridge").toBe(
    "private, max-age=10",
  );
  const red = await request.get("/", { maxRedirects: 0 });
  expect(red.status(), "root redirect").toBe(302);
  expect(red.headers()["cache-control"], "redirect through the bridge").toBe(
    "no-store",
  );
});

test("error responses are never stored", async ({ request }) => {
  // A transient 502 cached for ten seconds would answer a retry from cache,
  // which defeats the point of retrying. See App.Server.errorCacheControl.
  const res = await request.get("/en/definitely-not-a-route");
  expect(res.status()).toBe(404);
  expect(res.headers()["cache-control"]).toBe("no-store");
});

test("a normal request for an unknown route gets a full document", async ({
  request,
}) => {
  const res = await request.get("/en/definitely-not-a-route");
  expect(res.status()).toBe(404);
  const body = await res.text();
  expect(body.toLowerCase()).toContain("<!doctype");
  expect(body).toContain("<html");
  expect(body).toContain('data-template="site-header"');
});

test("the click is served from the prefetch cache", async ({
  page,
  context,
}) => {
  const cdp = await context.newCDPSession(page);
  await cdp.send("Network.enable");

  // One event stream, keyed by CDP requestId. Matching cache provenance to
  // bodies by COUNT is cardinality within a phase, not identity; requestId
  // ties each observed click response to its cache provenance.
  const methodOf = new Map();
  const clickRequestIds = new Set();
  let clickPhase = false;
  cdp.on("Network.requestWillBeSent", (e) => {
    methodOf.set(e.requestId, e.request.method);
    if (clickPhase && e.request.method === "GET" && e.request.url.includes(TARGET)) {
      clickRequestIds.add(e.requestId);
    }
  });

  const seen = [];
  cdp.on("Network.responseReceived", (e) => {
    if (e.response.url.includes(TARGET) && methodOf.get(e.requestId) === "GET") {
      seen.push({
        requestId: e.requestId,
        url: e.response.url,
        status: e.response.status,
        fromDiskCache: e.response.fromDiskCache === true,
        fromPrefetchCache: e.response.fromPrefetchCache === true,
      });
    }
  });

  await page.goto("/en");
  const link = page.locator(`header a[href="${TARGET}"]`).first();

  await link.hover();
  await page.waitForTimeout(2500);
  const afterHover = seen.length;

  clickPhase = true;
  await link.click();
  await page.waitForSelector("main");
  await page.waitForTimeout(1000);

  const cached = seen.filter((r) => r.fromDiskCache || r.fromPrefetchCache);
  console.log(
    `[prefetch-cache] responses during hover=${afterHover} ` +
      `total=${seen.length} servedFromCache=${cached.length}`,
  );
  seen.forEach((r, i) => {
    const phase = clickRequestIds.has(r.requestId) ? "click" : "load+hover";
    console.log(
      `[prefetch-cache]   #${i} (${phase}) ${r.status} ${r.url} ` +
        `disk=${r.fromDiskCache} prefetch=${r.fromPrefetchCache}`,
    );
  });

  // The hover must actually issue a request — otherwise this test proves nothing.
  expect(afterHover, "hover should trigger a prefetch request").toBeGreaterThan(0);

  const clickResponses = seen.filter((r) => clickRequestIds.has(r.requestId));
  expect(
    clickResponses.filter((r) => r.fromDiskCache || r.fromPrefetchCache).length,
    "the click response must come from the prefetch cache",
  ).toBe(clickResponses.length);

  // A click costs exactly one response: the navigation itself. More than that
  // means something is fetching the document twice.
  expect(
    clickResponses.length,
    "a click should cost exactly one response",
  ).toBe(1);

  for (const r of clickResponses) {
    expect(methodOf.get(r.requestId), "the click navigation must be GET").toBe(
      "GET",
    );
    expect(r.status, "the click response should be a 200").toBe(200);
    expect(r.url, "the correlated response must be the target URL").toContain(
      TARGET,
    );
  }
  expect(
    await page.locator("#content").count(),
    "exactly one swap target",
  ).toBe(1);
});
