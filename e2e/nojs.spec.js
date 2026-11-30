import { test, expect } from "@playwright/test";

// Tests that verify behaviour when JavaScript is disabled (no-js project)

test.describe("No-JS degradation", () => {
  test("home page renders hero headline", async ({ page }) => {
    await page.goto("/en");
    // hero headline is server rendered
    await expect(page.locator("main")).toContainText(
      "A framework built on guarantees, not conventions",
    );
  });

  test("navigation link performs full page load", async ({ page }) => {
    await page.goto("/en");
    const href = await page.getAttribute('a[href="/en/about"]', "href");
    // ensure link exists
    expect(href).toBe("/en/about");
    await page.goto(href);
    await expect(page).toHaveURL(/\/en\/about/);
    await expect(page.locator("main")).toContainText("About Pohjola");
  });

  test("every internal link is a real anchor with a real href", async ({
    page,
    request,
  }) => {
    // ADR-021: navigation is a document request, so the markup has to carry the
    // whole mechanism. A link produced by a router would still look like this,
    // which is why the *other* half of the claim — the navigation destroys the
    // window — is asserted in navigation.spec.js with JavaScript on.
    const markup = await (await request.get("/en")).text();
    for (const route of ["/en/about", "/en/guarantees", "/en/docs", "/fr"]) {
      expect(markup, `${route} must be a real anchor`).toContain(
        `href="${route}"`,
      );
    }
    // And there is no per-link prefetch attribute: prefetch lives in the head
    // (ADR-021), so a template never learns that it exists.
    expect(markup).not.toContain('rel="prefetch"');
    expect(markup).not.toContain("data-prefetch");
    expect(markup).not.toContain("prerender");
    await page.goto("/en");
  });

  test("about page renders correctly without JS", async ({ page }) => {
    await page.goto("/en/about");
    await expect(page.locator("main")).toContainText(
      "Songs from the North",
    );
  });

  test("language toggle links are present in markup", async ({ page }) => {
    await page.goto("/en");
    const frLink = await page.getAttribute('a[href="/fr"]', "href");
    expect(frLink).toBe("/fr");
    // navigate manually to French home
    await page.goto(frLink);
    await expect(page).toHaveURL(/\/fr$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
    await expect(page.locator("main")).toContainText(
      "Un framework construit sur des garanties, pas des conventions",
    );
  });
});
