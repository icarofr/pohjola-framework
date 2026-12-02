import { test, expect } from "@playwright/test";
import AxeBuilder from "@axe-core/playwright";

/** Canonical routes and the template markers each must expose. */
const canonicalRoutes = [
  { path: "/en", marker: "landing-hero" },
  { path: "/en/about", marker: "page-header-breadcrumbs" },
  { path: "/en/guarantees", marker: "hub-page" },
  { path: "/en/docs", marker: "notice-page" },
  { path: "/fr", marker: "landing-hero" },
  { path: "/fr/about", marker: "page-header-breadcrumbs" },
];

test.describe("Design regression", () => {
  for (const { path, marker } of canonicalRoutes) {
    test(`template marker ${path}`, async ({ page }) => {
      await page.goto(path);
      await expect(page.locator("main")).toBeVisible();
      await expect(page.locator(`[data-template="${marker}"]`)).toBeVisible();
    });

    test(`a11y ${path}`, async ({ page }) => {
      await page.goto(path);
      const results = await new AxeBuilder({ page })
        .include("main")
        .withTags(["wcag2a", "wcag2aa"])
        .analyze();
      expect(results.violations).toEqual([]);
    });
  }

  test("footer column titles are not headings", async ({ page }) => {
    await page.goto("/en");
    await expect(page.locator("footer :is(h1, h2, h3, h4, h5, h6)")).toHaveCount(0);
    await expect(page.locator("footer .footer-title")).toHaveCount(2);
  });

  test("mobile drawer opens with distinct close control", async ({ page }) => {
    await page.setViewportSize({ width: 375, height: 667 });
    await page.goto("/en");

    await page.getByRole("button", { name: "Open menu" }).click();
    const sheet = page.locator("[data-slot='drawer-content']");
    await expect(sheet).toBeVisible();
    await expect(sheet.locator("nav").first()).toBeVisible();
    // The trigger and the close control must be distinguishable controls, not
    // two labels for one checkbox. That is what `DrawerTrigger` and
    // `DrawerClose` are: two buttons with their own names.
    await expect(
      page.getByRole("button", { name: "Open menu" }),
    ).toHaveAttribute("aria-expanded", "true");
    await expect(sheet.getByRole("button", { name: /close/i })).toBeVisible();
  });
});
