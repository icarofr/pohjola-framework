import { test, expect } from "@playwright/test";

// ADR-017: there is no client router. Every link is a real anchor with a real
// `href`, so "navigation" means what the browser means by it — a document
// request, a history entry, a scroll restoration. What the client bundle does
// is *hydration*: it adopts the server's nodes and attaches the handlers the
// markup cannot carry.
//
// The assertions below are therefore split the way the architecture is:
//   - document shape and chrome,
//   - hydration (the `_hk` keys get adopted, not re-created),
//   - navigation as plain browser behaviour.
test.describe("Document navigation", () => {
  test("a served page is one complete document with the shell", async ({
    page,
  }) => {
    await page.goto("/en");

    // One `<html>`, one shell, one script. Anything more is a second
    // document-sharing mechanism sneaking back in.
    expect(await page.locator("html").count()).toBe(1);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "Pohjola",
    );
    await expect(
      page.locator('header[data-template="site-header"]'),
    ).toBeVisible();
    await expect(page.locator("#content main.flex-1")).toBeVisible();

    // There is no DaisyUI `drawer` wrapper any more: the drawer is a ui-sdk
    // sheet that only exists while it is open (ADR-026), so the document's
    // structure is the page itself, with the header and footer as siblings.
    // Asserting the *absence* of the wrapper is the point — a `.drawer`
    // container would mean the retired checkbox mechanism was back.
    expect(
      await page.locator("#content").evaluate((root) => ({
        hasDrawerWrapper: root.classList.contains("drawer"),
        drawerWrappers: root.querySelectorAll(".drawer-content").length,
        headerCount: root.querySelectorAll(
          'header[data-template="site-header"]',
        ).length,
        mainCount: root.querySelectorAll("main.flex-1").length,
        footerCount: root.querySelectorAll("footer").length,
      })),
    ).toEqual({
      hasDrawerWrapper: false,
      drawerWrappers: 0,
      headerCount: 1,
      mainCount: 1,
      footerCount: 1,
    });
  });

  test("the server-rendered tree is hydrated, not rebuilt", async ({ page }) => {
    // The highest-signal hydration check available from outside: Solid keys
    // server nodes with `_hk`. If the client rebuilt the tree, those nodes —
    // and the keys on them — would be replaced. If it adopted them, the same
    // nodes are still in the document, and the client has logged
    // `hydration-ok`.
    const messages = [];
    page.on("console", (message) => messages.push(message.text()));

    await page.goto("/en");
    await page.waitForFunction(() => document.readyState === "complete");
    await expect
      .poll(() => messages.some((text) => text.includes("hydration-ok")))
      .toBe(true);

    expect(await page.locator("[_hk]").count()).toBeGreaterThan(0);
    // A hydration failure is logged distinctly, so its absence is checkable.
    expect(messages.filter((text) => text.includes("hydration failed"))).toEqual(
      [],
    );
  });

  test("clicking a nav link performs a real document navigation", async ({
    page,
  }) => {
    await page.goto("/en");

    await page.evaluate(() => {
      window.__marker = 1;
    });

    await page
      .locator('header nav.navbar-center a[href="/en/about"]')
      .click();

    await expect(page).toHaveURL(/\/en\/about/);
    await expect(page).toHaveTitle(/About/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "About - Pohjola",
    );

    // A full document load is the contract: the marker does not survive it.
    // This is the assertion that would fail if a client router came back.
    expect(await page.evaluate(() => window.__marker)).toBeUndefined();
  });

  test("clicking the wordmark returns to home", async ({ page }) => {
    await page.goto("/en/about");
    await page.click('header a[href="/en"]');
    await expect(page).toHaveURL(/\/en$/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "Pohjola",
    );
  });

  test("language switch navigates to the other language", async ({ page }) => {
    await page.goto("/en/about");

    // The entry is labelled in the *current* language ("French" in English,
    // "Français" in French), so selecting it by copy would break whenever the
    // visitor's language differs from the one the test was written in. The
    // href is the stable identifier, and it is what ADR-021 makes real.
    await page.getByLabel("Switch language").click();
    await page.locator('header a[href="/fr/about"]').click();

    await expect(page).toHaveURL(/\/fr\/about$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
    await expect(page.locator("main")).toContainText("À propos de Pohjola");
  });

  test("hero CTA navigates to the Guarantees page", async ({ page }) => {
    await page.goto("/en");
    await page.locator('main a[href="/en/guarantees"]').first().click();

    await expect(page).toHaveURL(/\/en\/guarantees/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "Guarantees - Pohjola",
    );
  });

  test("back and forward restore the document", async ({ page }) => {
    await page.goto("/en");
    await page
      .locator('header nav.navbar-center a[href="/en/about"]')
      .click();
    await expect(page).toHaveURL(/\/en\/about/);

    // A page long enough that the scroll is a real position, not a no-op.
    await page.locator("footer").scrollIntoViewIfNeeded();
    await page.evaluate(() => window.scrollTo(0, 800));
    const scrolled = await page.evaluate(() => window.scrollY);
    expect(scrolled).toBeGreaterThan(0);

    await page.goBack();
    await expect(page).toHaveURL(/\/en$/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "Pohjola",
    );

    await page.goForward();
    await expect(page).toHaveURL(/\/en\/about/);
    await expect(page.locator("#content")).toHaveAttribute(
      "data-page-title",
      "About - Pohjola",
    );
  });

  test("an unknown but well-formed route is a 404 document", async ({
    page,
  }) => {
    const response = await page.goto("/en/no-such-page");
    expect(response?.status()).toBe(404);
    // Still a document, still the shell: the error is a page, not a fragment.
    await expect(
      page.locator('header[data-template="site-header"]'),
    ).toBeVisible();
  });

  test("the drawer opens from the header trigger", async ({ page }) => {
    // The header's drawer button is `xl:hidden`: at desktop width the drawer has
    // no trigger at all, so the viewport is part of the precondition.
    //
    // This used to assert "opens with CSS alone" by checking a hidden checkbox
    // became `:checked`. That was a fact about the mechanism, not the product:
    // the drawer is a ui-sdk `Drawer` now, so what is worth pinning is that the
    // trigger opens it and focus moves inside. The remaining no-JS contract is
    // asserted in `nojs.spec.js` (pages render, links are anchors).
    await page.setViewportSize({ width: 375, height: 667 });
    await page.goto("/en");
    const sheet = page.locator("[data-slot='drawer-content']");
    await expect(sheet).toBeHidden();
    await page.getByRole("button", { name: "Open menu" }).click();
    await expect(sheet).toBeVisible();
    // Focus is trapped inside the sheet, not left on the trigger behind it.
    const inside = await page.evaluate(() => {
      const sheet = document.querySelector("[data-slot='drawer-content']");
      return !!sheet && sheet.contains(document.activeElement);
    });
    expect(inside).toBe(true);
  });
  test("the page does not arrive with the drawer button selected", async ({
    page,
  }) => {
    // The focus effect that hands focus to the panel on open used to run its
    // "closed" branch on the very first pass, because the drawer signal is
    // seeded `false` and that reads as "just closed". Focus landed on the
    // hamburger label on every load, and the browser reports that as
    // `:focus-visible` — so the trigger looked tab-selected the instant the
    // page appeared. `body` is the only correct resting place.
    await page.setViewportSize({ width: 375, height: 667 });
    await page.goto("/en");
    await page.waitForFunction(() =>
      document.querySelector("#site-drawer-button"),
    );
    const state = await page.evaluate(() => {
      const active = document.activeElement;
      return {
        id: active?.id ?? null,
        focusVisible: active?.matches(":focus-visible") ?? false,
      };
    });
    expect(state.id).not.toBe("site-drawer-button");
    expect(state.focusVisible).toBe(false);
  });
  test("the drawer closes by an icon, matching the control that opened it", async ({
    page,
  }) => {
    // The close control once shipped as a `px-3` text button whose child was
    // the literal string "Close menu", so the drawer header read as the
    // wordmark plus a second piece of prose — while the trigger it mirrors was
    // a square glyph. Two affordances for one drawer must be the same
    // affordance: `DrawerClose` draws an `aria-hidden` graphic, carries its
    // name as `aria-label`, and must measure the same as the hamburger.
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto("/en");
    await page.waitForFunction(() =>
      document.querySelector("#site-drawer-button"),
    );

    const box = async (sel) =>
      page.evaluate((s) => {
        const el = document.querySelector(s);
        const r = el.getBoundingClientRect();
        return { w: Math.round(r.width), h: Math.round(r.height) };
      }, sel);

    const hamburger = await box("#site-drawer-button");
    await page.getByRole("button", { name: "Open menu" }).click();

    const close = page.locator(
      "[data-slot='drawer-content'] [data-slot='drawer-close']",
    );
    await expect(close).toBeVisible();
    await expect(close.locator("svg")).toBeVisible();
    // The name is for assistive tech only: the button holds a graphic and an
    // `aria-label`, never the painted words.
    await expect(close).toHaveAttribute("aria-label", /close/i);
    expect((await close.textContent())?.trim()).toBe("");
    // DaisyUI's `btn-square` is what makes the two ends one affordance, so the
    // padding must be the square's own value, not a text button's inline pad.
    expect(
      await close.evaluate((el) => getComputedStyle(el).paddingInline),
    ).toBe("0px");

    const closeBox = await close.evaluate((el) => {
      const r = el.getBoundingClientRect();
      return { w: Math.round(r.width), h: Math.round(r.height) };
    });
    expect(closeBox).toEqual(hamburger);
  });
});
