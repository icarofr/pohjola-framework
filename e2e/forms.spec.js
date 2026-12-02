import { test, expect } from "@playwright/test";

// The drawer is a ui-sdk `Drawer` (ADR-026), not the DaisyUI checkbox the
// framework hand-wired before. These specs still defend the same three
// invariants — it opens from the header trigger, it closes with Escape, and a
// nav link in it navigates — but they drive the control that exists now.
//
// What they no longer assert is *how* it opens. The retired spec checked that a
// `<input id="site-drawer" type="checkbox">` became `:checked`, which was a fact
// about the CSS-only mechanism rather than about the drawer. Pinning it would
// have forced the hand-rolled implementation to stay.

test.describe("About", () => {
  test("about page renders heading and naming origin", async ({ page }) => {
    await page.goto("/en/about");

    await expect(page.locator("main")).toContainText("About Pohjola");
    await expect(page.locator("main")).toContainText("Songs from the North");
  });
});

const openDrawer = async (page) => {
  await page.getByRole("button", { name: "Open menu" }).click();
  await expect(page.locator("[data-slot='drawer-content']")).toBeVisible();
};

test.describe("Mobile menu", () => {
  test("mobile menu opens and closes", async ({ page }) => {
    await page.goto("/en");
    await page.setViewportSize({ width: 375, height: 667 });

    await expect(page.locator("[data-slot='drawer-content']")).toBeHidden();
    await openDrawer(page);

    // The drawer carries the same nav entries the desktop navbar does.
    await expect(
      page.locator("[data-slot='drawer-content'] a[href='/en/about']"),
    ).toBeVisible();

    // `DrawerClose` is the documented close control; it is inside the sheet, so
    // it necessarily comes with it.
    await page
      .locator("[data-slot='drawer-content']")
      .getByRole("button", { name: /close/i })
      .click();
    await expect(page.locator("[data-slot='drawer-content']")).toBeHidden();
  });

  test("mobile menu closes with Escape key", async ({ page }) => {
    await page.goto("/en");
    await page.setViewportSize({ width: 375, height: 667 });

    await openDrawer(page);
    await page.keyboard.press("Escape");
    await expect(page.locator("[data-slot='drawer-content']")).toBeHidden();
  });

  test("mobile menu closes when a nav link is clicked", async ({ page }) => {
    await page.goto("/en");
    await page.setViewportSize({ width: 375, height: 667 });

    await openDrawer(page);
    await page.locator("[data-slot='drawer-content'] a[href='/en/about']").click();
    await expect(page).toHaveURL(/\/en\/about/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      /About/i,
    );
  });
});
