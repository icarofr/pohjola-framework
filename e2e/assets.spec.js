import { test, expect } from "@playwright/test";

// ADR-017: the document ships exactly one script — `client.js` — and it is
// this repo's own bundle. Everything that used to live here (Datastar, Splide,
// the `atelier-plates` mounter) is retired, so a 200 for those paths would now
// be a regression rather than a requirement.
test.describe("Static Assets", () => {
  test("css/styles.css returns 200 with correct content-type", async ({
    page,
  }) => {
    const response = await page.goto("/css/styles.css");
    expect(response?.status()).toBe(200);
    const contentType = response?.headers()["content-type"];
    expect(contentType).toContain("text/css");
  });

  test("the client bundle is a same-origin deferred script", async ({
    page,
  }) => {
    await page.goto("/en");
    const scripts = page.locator("script[src]");
    await expect(scripts).toHaveCount(1);
    const src = await scripts.getAttribute("src");
    expect(src).toMatch(/^\/assets\/js\/client(-[0-9a-f]+)?\.js$/);

    const response = await page.goto(src);
    expect(response?.status()).toBe(200);
    expect(response?.headers()["content-type"]).toContain("javascript");
  });

  test("no retired runtime is served", async ({ request }) => {
    for (const path of [
      "/assets/js/datastar.js",
      "/assets/js/splide.min.js",
      "/assets/js/atelier-plates.js",
    ]) {
      const response = await request.get(path);
      expect(response.status(), `${path} must be gone`).toBe(404);
    }
  });

  test("favicon.svg returns 200", async ({ page }) => {
    const response = await page.goto("/favicon.svg");
    expect(response?.status()).toBe(200);
  });

  test("server.js returns 404", async ({ page }) => {
    const response = await page.goto("/server.js");
    expect(response?.status()).toBe(404);
  });
});
