import { test, expect } from "@playwright/test";

// The entry is labelled in the *current* language ("French" in English,
// "Français" in French), so the href is the stable identifier.
async function chooseFrench(page) {
  await page.getByLabel("Switch language").click();
  await page.locator('header a[href^="/fr/"], header a[href="/fr"]').first().click();
}

test.describe("Internationalization", () => {
  test("French language detection works", async ({ browser }) => {
    const context = await browser.newContext({ locale: "fr-FR" });
    const page = await context.newPage();
    await page.goto("/");

    await expect(page).toHaveURL(/\/fr$/);
    await expect(page.locator("main")).toContainText(
      "Un framework construit sur des garanties, pas des conventions",
    );
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
    await context.close();
  });

  test("language link flips HTML lang attribute", async ({ page }) => {
    await page.goto("/en");
    await expect(page.locator("html")).toHaveAttribute("lang", "en");

    await chooseFrench(page);
    await expect(page).toHaveURL(/\/fr$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
  });

  test("language switch is a document navigation, and the new one is fully translated", async ({
    page,
  }) => {
    await page.goto("/en/about");
    await page.evaluate(() => {
      window.__marker = true;
    });

    await chooseFrench(page);

    await expect(page).toHaveURL(/\/fr\/about$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
    await expect(page.locator("main")).toContainText("À propos de Pohjola");

    // ADR-021: the switch is a document request, so `window` state is gone.
    // That is the property a router would break, and it is why the whole
    // <head> — description, OG, hreflang — is correct for the new language
    // without a client-side observer: the server rendered it.
    expect(await page.evaluate(() => window.__marker)).toBeUndefined();
  });

  test("the switched document is translated in the head, not just the body", async ({
    page,
  }) => {
    await page.goto("/en/about");
    await expect(page).toHaveTitle(/About/);

    await chooseFrench(page);

    await expect(page).toHaveURL(/\/fr\/about$/);
    await expect(page).toHaveTitle(/À propos/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
    // hreflang alternates point at the served language, and the canonical URL
    // is the one that was requested — both from the server's head.
    await expect(
      page.locator('link[rel="alternate"][hreflang="fr"]'),
    ).toHaveAttribute("href", /\/fr\/about$/);
  });

  test("mobile drawer menu opens and closes", async ({ page }) => {
    await page.goto("/en");
    await page.setViewportSize({ width: 375, height: 667 });

    const drawerToggle = page.locator("#site-drawer");
    const menuButton = page.locator("label.drawer-button");
    await expect(drawerToggle).not.toBeChecked();

    await menuButton.click();
    await expect(drawerToggle).toBeChecked();
    await expect(page.locator(".drawer-side nav.menu").first()).toBeVisible();

    await page.getByLabel("Close menu").click();
    await expect(drawerToggle).not.toBeChecked();
  });
});
