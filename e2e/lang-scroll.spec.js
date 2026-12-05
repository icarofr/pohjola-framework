import { test, expect } from "@playwright/test";

// The `data-keep-scroll` contract, restored from the Datastar router (ADR-027).
//
// A locale switch is the *same view in another language*, so it must not throw
// the visitor back to the top of a page they were half-way down. An ordinary
// navigation is a new page and must still land at the top. Both used to be
// identical cross-document loads, which is why the distinction is pinned here
// rather than assumed: the browser cannot tell them apart, so the shell does.

const SCROLL_TO = 900;

async function scrollAndRecord(page) {
  await page.evaluate((y) => window.scrollTo(0, y), SCROLL_TO);
  await page.waitForTimeout(300);
  return page.evaluate(() => Math.round(window.scrollY));
}

test.describe("language switch keeps the scroll position", () => {
  test.use({ viewport: { width: 1280, height: 800 } });

  test("switching language from a scrolled page stays put", async ({ page }) => {
    await page.goto("/en", { waitUntil: "load" });
    const before = await scrollAndRecord(page);
    expect(before).toBe(SCROLL_TO);

    await page.getByRole("button", { name: /language/i }).click();
    await page.locator("a[href='/pt']").first().click();
    await page.waitForLoadState("load");
    await page.waitForTimeout(800);

    expect(new URL(page.url()).pathname).toBe("/pt");
    // Generous bound: the two locales' copy differs, so a few pixels of clamp
    // are legitimate. A lost position is 0, which is nowhere near this.
    expect(Math.abs((await page.evaluate(() => Math.round(window.scrollY))) - SCROLL_TO)).toBeLessThan(80);
  });

  test("the language anchors are the only ones carrying the marker", async ({ page }) => {
    await page.goto("/en", { waitUntil: "load" });
    await page.getByRole("button", { name: /language/i }).click();
    await expect(page.locator("a[href='/pt']").first()).toHaveAttribute("data-keep-scroll", "");
    // The control: an ordinary nav link must not carry it, or every click would
    // inherit the language behaviour.
    await expect(page.locator('header a[href="/en/about"]').first()).not.toHaveAttribute("data-keep-scroll", "");
  });

  test("an ordinary navigation still lands at the top", async ({ page }) => {
    await page.goto("/en", { waitUntil: "load" });
    await scrollAndRecord(page);
    await page.click('a[href="/en/about"]');
    await page.waitForLoadState("load");
    await page.waitForTimeout(800);
    expect(await page.evaluate(() => Math.round(window.scrollY))).toBe(0);
  });

  test("back navigation still restores (the browser keeps that job)", async ({ page }) => {
    await page.goto("/en", { waitUntil: "load" });
    const y = await scrollAndRecord(page);
    await page.click('a[href="/en/about"]');
    await page.waitForLoadState("load");
    await page.waitForTimeout(500);
    await page.goBack({ waitUntil: "load" });
    await page.waitForTimeout(900);
    expect(Math.abs((await page.evaluate(() => Math.round(window.scrollY))) - y)).toBeLessThan(80);
  });

  test("a direct visit to a language root is not affected", async ({ page }) => {
    await page.goto("/pt", { waitUntil: "load" });
    await page.waitForTimeout(600);
    expect(await page.evaluate(() => Math.round(window.scrollY))).toBe(0);
  });
});
