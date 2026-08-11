// Prefetch cache behavior — characterization tests.
//
// These pin what the server ACTUALLY does today, which is not what ADR-007
// assumes. See RECONCILIATION.md (appendix) for the measurement these encode.
//
// Why characterization rather than aspiration: `prefetchHover` fires a fetch on
// hover so the subsequent click is free. That only works if the browser stores
// the response and reuses it. Today no HTML response carries a freshness
// directive or a validator, so there is nothing to store and nothing to
// revalidate — the click re-fetches and the hover is pure overhead.
//
// When cache headers are decided (RECONCILIATION.md W6), these assertions MUST
// be inverted. That is the point of pinning them: the change becomes a
// deliberate, visible decision instead of a silent behavior shift.
const { test, expect } = require('@playwright/test');

const TARGET = '/en/posts';

test('HTML responses carry no cache directives or validators', async ({ request }) => {
  // Deterministic — no browser cache involved. Verified independently by curl.
  for (const path of ['/en', '/en/about', '/en/posts', '/en/posts/1']) {
    const res = await request.get(path);
    expect(res.status()).toBe(200);
    const h = res.headers();
    expect(h['cache-control'], `${path} cache-control`).toBeUndefined();
    expect(h['etag'], `${path} etag`).toBeUndefined();
    expect(h['last-modified'], `${path} last-modified`).toBeUndefined();
    expect(h['expires'], `${path} expires`).toBeUndefined();
  }
});

test('static assets DO carry validators (Bun routes:{dir} supplies them)', async ({ request }) => {
  // The contrast that shows the HTML asymmetry is accidental, not policy.
  const res = await request.get('/css/styles.css');
  expect(res.status()).toBe(200);
  const h = res.headers();
  expect(h['etag'] ?? h['last-modified']).toBeTruthy();
});

test('hover prefetch is not reused by the click', async ({ page, context }) => {
  const cdp = await context.newCDPSession(page);
  await cdp.send('Network.enable');

  const seen = [];
  cdp.on('Network.responseReceived', (e) => {
    if (e.response.url.includes(TARGET)) {
      seen.push({
        url: e.response.url,
        status: e.response.status,
        fromDiskCache: e.response.fromDiskCache === true,
        fromPrefetchCache: e.response.fromPrefetchCache === true,
      });
    }
  });

  await page.goto('/en');
  const link = page.locator(`header a[href="${TARGET}"]`).first();

  await link.hover();
  await page.waitForTimeout(1000);
  const afterHover = seen.length;

  await link.click();
  await page.waitForSelector('main');
  await page.waitForTimeout(1000);

  const cached = seen.filter((r) => r.fromDiskCache || r.fromPrefetchCache);

  // Surfaced in the run log so the numbers are visible, not just the verdict.
  console.log(
    `[prefetch-cache] responses during hover=${afterHover} ` +
      `total=${seen.length} servedFromCache=${cached.length}`
  );
  seen.forEach((r, i) => {
    const phase = i < afterHover ? 'load+hover' : 'click';
    console.log(
      `[prefetch-cache]   #${i} (${phase}) ${r.status} ${r.url} ` +
        `disk=${r.fromDiskCache} prefetch=${r.fromPrefetchCache}`
    );
  });

  // The hover must actually issue a request — otherwise this test proves nothing.
  expect(afterHover, 'hover should trigger a prefetch request').toBeGreaterThan(0);

  // MEASURED: <link rel="prefetch"> populates Chromium's prefetch cache even
  // though the response carries no Cache-Control and no validator, and the
  // hover fetch is then served from it. So the hover is nearly free — the
  // opposite of what reasoning from response headers alone predicted.
  expect(
    cached.length,
    'Expected at least one response served from the prefetch cache. If this ' +
      'fails, rel=prefetch stopped populating the prefetch cache and the ' +
      'hover-prefetch optimisation is now pure overhead.'
  ).toBeGreaterThan(0);

  // MEASURED and NOT yet fixed: the click reuses nothing. Every click response
  // comes from the network, because the prefetch cache entry was already
  // consumed by the hover and nothing makes the response storable for reuse.
  // This is the real defect — the click is what the optimisation exists to
  // accelerate. Invert this assertion when W6 lands.
  const clickResponses = seen.slice(afterHover);
  expect(
    clickResponses.filter((r) => r.fromDiskCache || r.fromPrefetchCache).length,
    'Click responses are currently all network fetches — see RECONCILIATION.md W6.'
  ).toBe(0);

  // MEASURED: a real mouse click costs MORE than one request. Isolated by
  // comparing against a programmatic click that never moves the pointer:
  //
  //   programmatic click (no pointer)      1 request  — the navigation
  //   hover, move away, programmatic click 2 requests — + the hover prefetch
  //   real hover + real click              3 requests — + a post-swap re-fire
  //
  // The third is waste: after the AJAX swap re-renders the header, the new link
  // lands under the stationary cursor, mouseenter fires again, and it prefetches
  // the route the user is now already on. Pinned at >= 2 rather than == 3 so
  // this is not brittle to pointer timing; the point is that a click is not one
  // request. See RECONCILIATION.md.
  expect(
    clickResponses.length,
    'A real click currently costs more than one request — nav plus a post-swap ' +
      'mouseenter re-fire. If this drops to 1, the redundant self-prefetch was ' +
      'fixed and RECONCILIATION.md should be updated.'
  ).toBeGreaterThanOrEqual(2);
});
