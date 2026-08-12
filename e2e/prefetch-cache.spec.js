// Prefetch / cache behavior — measured, not assumed.
//
// This file exists because reasoning about these headers predicted the wrong
// answer twice. Every assertion here was arrived at by running a real browser
// and reading CDP's fromDiskCache / fromPrefetchCache, which the Playwright
// request API does not expose. See RECONCILIATION.md (appendix + W6).
//
// Current policy: HTML responses are `private, max-age=10`.
//   * `private` because every HTML response embeds a per-request CSP nonce —
//     a shared cache would replay one visitor's nonce to everyone else.
//   * `max-age` because without a freshness lifetime the response is explicit
//     but never fresh, with no validator to revalidate against, so nothing is
//     reused and the hover prefetch becomes pure overhead.
//
// If you change the cache policy, these tests fail. That is deliberate: the
// change should be a visible decision, not a silent behavior shift.
const { test, expect } = require('@playwright/test');

const TARGET = '/en/posts';

test('HTML responses are private and carry no validators (W6)', async ({ request }) => {
  // Deterministic — no browser cache involved.
  //
  // `private` because every HTML response embeds a per-request CSP nonce; a
  // shared cache would replay one visitor's nonce to everyone else. `max-age`
  // because without a freshness lifetime the response is explicit but never
  // fresh, with no validator to revalidate against — so nothing is reused and
  // the hover prefetch becomes pure overhead. No ETag/Last-Modified is emitted;
  // the max-age is the whole freshness story.
  // See App.Server.htmlCacheControl and RECONCILIATION.md "W6 outcome".
  for (const path of ['/en', '/en/about', '/en/posts', '/en/posts/1']) {
    const res = await request.get(path);
    expect(res.status()).toBe(200);
    const h = res.headers();
    expect(h['cache-control'], `${path} cache-control`).toBe('private, max-age=10');
    expect(h['etag'], `${path} etag`).toBeUndefined();
    expect(h['last-modified'], `${path} last-modified`).toBeUndefined();
    expect(h['expires'], `${path} expires`).toBeUndefined();
  }
});

test('the streamed route varies on the Alpine header like every other page', async ({ request }) => {
  // /en/posts is the streamed route. It was the one HTML response missing Vary,
  // so a cache could serve this full document to a request that asked for a
  // fragment — the two differ only by that request header.
  const res = await request.get('/en/posts');
  expect(res.headers()['vary']).toContain('x-alpine-request');
});

test('public documents are not marked private', async ({ request }) => {
  // robots.txt and sitemap.xml carry no nonce and should stay shared-cacheable.
  for (const path of ['/robots.txt', '/sitemap.xml']) {
    const res = await request.get(path);
    expect(res.status()).toBe(200);
    expect(res.headers()['cache-control'], `${path}`).toBeUndefined();
  }
});

test('static assets DO carry validators (Bun routes:{dir} supplies them)', async ({ request }) => {
  // The contrast that shows the HTML asymmetry is accidental, not policy.
  const res = await request.get('/css/styles.css');
  expect(res.status()).toBe(200);
  const h = res.headers();
  expect(h['etag'] ?? h['last-modified']).toBeTruthy();
});


test('fragment signal matrix — header, query, both, neither (W2)', async ({ request }) => {
  // isFragmentRequest is a boolean OR over two signals with different
  // producers: Alpine sends the header, ?_frag=1 is header-free (curl,
  // integration tests, non-header clients). ADR-007 supports both
  // deliberately, so all four combinations need pinning — previously only
  // header-only and neither were covered.
  const isFragment = (body) => !body.includes('<!DOCTYPE') && body.includes('id="content"');

  const header = await (await request.get('/en/about', {
    headers: { 'x-alpine-request': 'true' },
  })).text();
  const query = await (await request.get('/en/about?_frag=1')).text();
  const both = await (await request.get('/en/about?_frag=1', {
    headers: { 'x-alpine-request': 'true' },
  })).text();
  const neither = await (await request.get('/en/about')).text();

  expect(isFragment(header), 'header only -> fragment').toBe(true);
  expect(isFragment(query), 'query only -> fragment').toBe(true);
  expect(isFragment(both), 'both signals -> fragment').toBe(true);
  expect(isFragment(neither), 'neither -> full document').toBe(false);
  expect(neither, 'neither -> full document').toContain('<!DOCTYPE');
});

test('error responses are never stored', async ({ request }) => {
  // A transient 502 cached for ten seconds would answer a retry from cache,
  // which defeats the point of retrying. See App.Server.errorCacheControl.
  const res = await request.get('/en/definitely-not-a-route');
  expect(res.status()).toBe(404);
  expect(res.headers()['cache-control']).toBe('no-store');
});

test('a fragment request for an unknown route gets a fragment, not a document', async ({ request }) => {
  // The route-miss path runs before any Route exists, so it was never covered
  // by the handleFragment fix — an AJAX request to an unknown URL used to swap
  // a whole <!DOCTYPE> document into #content.
  const res = await request.get('/en/definitely-not-a-route', {
    headers: { 'x-alpine-request': 'true' },
  });
  expect(res.status()).toBe(404);
  const body = await res.text();
  expect(body).not.toContain('<!DOCTYPE');
  expect(body).not.toContain('<html');
  expect(body).toContain('id="content"');
});

test('a normal request for an unknown route still gets a full document', async ({ request }) => {
  // The fragment fix must not degrade the ordinary 404.
  const res = await request.get('/en/definitely-not-a-route');
  const body = await res.text();
  expect(body).toContain('<!DOCTYPE');
  expect(body).toContain('<html');
});

test('the click is served from cache, not the network', async ({ page, context }) => {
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

  // Capture response bodies off the wire — page.on('response') gives the raw
  // body before the browser parses or swaps it.
  //
  // The handler is registered HERE, immediately before the click, so anything
  // it records belongs to the click phase. Status and URL are captured with the
  // body so the assertions can tie what was checked to what was measured,
  // rather than validating whatever happened to be caught.
  const clickBodies = [];
  page.on('response', async (res) => {
    if (res.url().includes(TARGET) && res.request().method() === 'GET') {
      try {
        clickBodies.push({ url: res.url(), status: res.status(), body: await res.text() });
      } catch {
        /* body already consumed or unavailable */
      }
    }
  });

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

  const clickResponses = seen.slice(afterHover);

  // W6 outcome, asserted on the CLICK specifically.
  //
  // An earlier version checked `cached.length > 0` across every observed
  // response, which a cached *hover* would have satisfied while the click still
  // hit the network — a weaker check than the claim written beside it.
  //
  // Three measurements were needed to get here, because reasoning from the
  // response headers alone predicted the wrong answer twice:
  //
  //   no Cache-Control      hover reused from prefetch cache, click hit network
  //   private (no max-age)  nothing reused — explicit but never fresh, and no
  //                         validator to revalidate against
  //   private, max-age=10   click served from disk cache  <- current
  //
  // `private` is required regardless: every HTML response embeds a per-request
  // CSP nonce, and a shared cache would replay one visitor's nonce to everyone.
  // The max-age is what makes the response reusable by the visitor's own
  // browser within the hover-to-click window.
  const clickFromCache = clickResponses.filter(
    (r) => r.fromDiskCache || r.fromPrefetchCache
  );
  expect(
    clickFromCache.length,
    'Every click response must come from cache — not merely some response in ' +
      'the trace. If this fails the cache policy changed and hover prefetch is ' +
      'doing nothing; see App.Server.htmlCacheControl and RECONCILIATION.md W6.'
  ).toBe(clickResponses.length);

  // The post-swap re-fire is FIXED. It used to cost a third request: after the
  // AJAX swap re-rendered the header, the new link for the current route landed
  // under the stationary cursor, mouseenter fired again, and it prefetched the
  // page already on screen. `navLink` now omits hover prefetch when the target
  // is the current route.
  //
  // What remains is the click itself — and per the assertion above it is now
  // served from cache rather than the network.
  expect(
    clickResponses.length,
    'A click should cost exactly one response — the navigation. More than that ' +
      'means a link is prefetching the route it already points at; see the ' +
      'navLink self-target guard in App.Alpine.'
  ).toBe(1);

  // Cache provenance alone does not prove the body was the right SHAPE.
  //
  // An earlier version read #content.innerHTML AFTER the swap. That cannot
  // fail for the reason it claimed: HTML fragment parsing discards <!DOCTYPE>
  // and <html>, so assigning a whole document as innerHTML reads back without
  // them. Measured — the assertion was structurally incapable of detecting the
  // defect it was written for.
  //
  // The response body is captured off the wire instead, before any parsing.
  // Correlated to the click, not merely "some body we caught": one body per
  // click response, each a 200 for the target URL. An earlier version asserted
  // only `length > 0` and validated whatever it captured, which could not
  // distinguish the click response from any other.
  expect(
    clickBodies.length,
    'expected exactly one captured body per click response'
  ).toBe(clickResponses.length);

  for (const r of clickBodies) {
    expect(r.status, 'the click response should be a 200').toBe(200);
    expect(r.url, 'the captured body must be the target URL').toContain(TARGET);
    expect(r.body, 'a fragment response must not be a whole document').not.toContain('<!DOCTYPE');
    expect(r.body, 'a fragment response must not be a whole document').not.toContain('<html');
    expect(r.body, 'a fragment response must carry the swap target').toContain('id="content"');
  }
  expect(await page.locator('#content').count(), 'exactly one swap target').toBe(1);
});
