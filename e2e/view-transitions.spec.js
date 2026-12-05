import { test, expect } from "@playwright/test";

// Cross-document View Transitions, measured in a real browser.
//
// The flag is a deployment lever: `VIEW_TRANSITIONS=true` (ADR-025). The e2e
// harness runs `make run` with the flag unset, so under the normal suite every
// test here skips — the served markup genuinely has no `@view-transition`.
// That absence is pinned in `ContractSpec` ("flag-gated, and off means
// absent") and in `ViewTransitionsSpec` (config reachability, fail-closed
// parsing). What is left, and what these tests exist for, is the half no
// string assertion can reach: that the reduced-motion override is a real
// revert rather than a shorter animation, that motion-allowed navigation
// really does start a transition, and that the header is a named transition
// group instead of part of the cross-fade.
//
// To run them for real, no source edit required:
//
//   make build bundle
//   VIEW_TRANSITIONS=true PORT=4131 bun dist-server/server.js &
//   E2E_USE_RUNNING=1 BASE_URL=http://127.0.0.1:4131 PORT=4131 \
//     npx playwright test e2e/view-transitions.spec.js
//
// Each assertion was proven to fail by removing the behaviour it names; a spec
// for a dormant flag that cannot fail is worse than no spec.

const CSS_HAS = "@view-transition { navigation: auto; }";

test.describe("cross-document View Transitions", () => {
  test("the ruleset and the shell group are emitted, and reduced motion is a real revert", async ({
    page,
  }) => {
    await page.goto("/en", { waitUntil: "load" });

    const css = await page.evaluate(() =>
      Array.from(document.querySelectorAll("style"))
        .map((s) => s.textContent || "")
        .join("\n"),
    );

    // If the flag is off, this is the whole story and there is nothing to
    // assert about behaviour — say so instead of passing vacuously.
    if (!css.includes(CSS_HAS)) {
      test.skip(true, "Chrome.viewTransitions is off; see ContractSpec for the flag-off case");
      return;
    }

    expect(css).toContain("view-transition-name: site-shell");
    expect(css).toContain("view-transition-name: root");
    // At least one duration, so the transition is not browser-default slow.
    expect(css).toMatch(/::view-transition-(group|old|new)\(root\)[^}]*animation-duration:\s*180ms/);
    // The reduced-motion block must be present and must say `none`, not merely
    // shorten the duration — a shorter animation is still an animation.
    expect(css).toMatch(/prefers-reduced-motion:\s*reduce\)\s*{\s*@view-transition\s*{\s*navigation:\s*none/);

    // The header must be its own transition group, or the "morphs in place"
    // claim is false and the whole thing is a plain cross-fade.
    await expect(page.locator("header[data-site-shell]")).toHaveCount(1);
  });

  test("reduced motion yields no transition at all", async ({ browser }) => {
    const context = await browser.newContext({
      reducedMotion: "reduce",
      viewport: { width: 1280, height: 800 },
    });
    const page = await context.newPage();
    await page.addInitScript(() => {
      window.addEventListener("pagereveal", (e) => {
        window.__vt = e.viewTransition ? "live" : "null";
      });
    });
    await page.goto("/en", { waitUntil: "load" });

    const css = await page.evaluate(() =>
      Array.from(document.querySelectorAll("style"))
        .map((s) => s.textContent || "")
        .join("\n"),
    );
    if (!css.includes(CSS_HAS)) {
      await context.close();
      test.skip(true, "Chrome.viewTransitions is off");
      return;
    }

    const link = page.locator('header a[href="/en/about"]').first();
    await link.click();
    await page.waitForLoadState("load");
    await page.waitForTimeout(400);

    // `pagereveal.viewTransition` is the browser's own answer to "did a
    // transition start", which is stronger than counting animations.
    expect(await page.evaluate(() => window.__vt ?? "unset")).toBe("null");
    await context.close();
  });

  test("the same navigation does start a transition when motion is allowed", async ({
    page,
  }) => {
    // The pair to the reduced-motion test: same click, same browser, only the
    // motion preference differs. Without this half, "reduced motion yields no
    // transition" would pass just as happily if transitions never worked.
    await page.addInitScript(() => {
      window.addEventListener("pagereveal", (e) => {
        window.__vt = e.viewTransition ? "live" : "null";
      });
    });
    await page.goto("/en", { waitUntil: "load" });

    const css = await page.evaluate(() =>
      Array.from(document.querySelectorAll("style"))
        .map((s) => s.textContent || "")
        .join("\n"),
    );
    if (!css.includes(CSS_HAS)) {
      test.skip(true, "Chrome.viewTransitions is off");
      return;
    }

    await page.locator('header a[href="/en/about"]').first().click();
    await page.waitForLoadState("load");
    await page.waitForTimeout(400);

    expect(await page.evaluate(() => window.__vt ?? "unset")).toBe("live");
  });
});
