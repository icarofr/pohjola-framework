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

  // The hover must actually issue a request — otherwise this test proves nothing.
  expect(afterHover, 'hover should trigger a prefetch request').toBeGreaterThan(0);

  // CURRENT behavior: nothing is reused. Invert this when W6 lands.
  expect(
    cached.length,
    'No response should be served from cache today — see RECONCILIATION.md W6. ' +
      'If this fails, cache headers changed and the prefetch story needs re-deciding.'
  ).toBe(0);
});
