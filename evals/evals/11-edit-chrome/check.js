#!/usr/bin/env bun
/**
 * Eval 11: Edit the site chrome.
 *
 * Site chrome is `App.Layout.Shell`: the header nav, the DaisyUI drawer, and the
 * footer, all as typed nodes in the one tree. Adding a nav item is a three-place
 * edit plus a dictionary entry, and the mistake worth catching is wiring one of
 * the three — a link that works with a mouse on desktop and is absent from the
 * mobile drawer, or absent from the footer, which is the only nav a no-JS
 * visitor sees when the drawer is closed.
 *
 * This tree's chrome collects those three surfaces into one list (`navEntries`)
 * that all three map over, which is the shape being asserted here: a single
 * insertion proves all three surfaces, and a route added behind the list's back
 * is what this eval exists to catch.
 *
 * The old version asserted `navLinkClasses NavDesktop` and a `SiteShell` module.
 * Neither exists after ADR-017, so the old assertions could not pass on the
 * current tree while still "meaning" something.
 */
import { readText } from "../../../scripts/lib/repo.js";
import { createEval } from "../../lib/assert.js";
import { dispatchHas, i18nHas, policyGreen, routeWired } from "../../lib/repo-facts.js";

const t = createEval("11 — edit the site chrome");

const shell = "src/App/Layout/Shell.purs";

await t.file(shell, "the chrome lives in App.Layout.Shell");

// The page the link points at must exist and be routed, or the item is a 404
// with a nice label.
await t.cmd("route constructor is in the Route type", () => routeWired("Team"));
await t.cmd("route dispatch has an arm for Team", () => dispatchHas("Team"));
await t.cmd("dictionary names the link", () => i18nHas("team"));

// The definition body, found by `name` followed by a lowercase argument or a
// paren, which skips the type signature directly above it (`name :: …`).
const body = async (fn) => {
  const source = await readText(shell);
  const start = source.search(new RegExp(`\\n${fn} [a-z(]`));
  if (start < 0) return "";
  const rest = source.slice(start + fn.length + 1);
  const next = rest.search(/\n[a-zA-Z][A-Za-z0-9_]* ::\s/);
  return next < 0 ? rest : rest.slice(0, next);
};

// The entry itself: `navEntries` is the one list the header, the drawer and
// the footer each map over, so this is the assertion that all three surfaces
// get the link.
await t.cmd("the entry is in navEntries", async () => {
  const entries = await body("navEntries");
  return /\{\s*route:\s*Team\b/.test(entries);
});

// ...and each surface still reads that list rather than a hand-written block.
// The body is checked for the call to `navEntries`/`navTextLink`, which is what
// makes the single insertion reach all three.
await t.cmd("the desktop nav maps navEntries", async () => {
  const header = await body("renderHeader");
  return /navTextLink[^\n]*navEntries/.test(header);
});
await t.cmd("the mobile drawer maps navEntries", async () => {
  const drawer = await body("renderDrawerSide");
  return /navTextLink[^\n]*navEntries/.test(drawer);
});
await t.cmd("the footer maps navEntries", async () => {
  const footer = await body("renderFooter");
  return /footerLink[^\n]*navEntries/.test(footer);
});

// A label exists on `Labels` and in `labelsFor`, or the entry cannot compile
// with copy of its own.
await t.cmd("the label is on Labels and labelsFor", async () => {
  const source = await readText(shell);
  return /teamLabel\s*::\s*String/.test(source) && /teamLabel\s*:\s*d\.nav\.team/.test(source);
});

// Chrome behaviour is described once, in the reactive graph. The module header
// *names* the retired vocabulary when explaining why it is gone, so the scan
// matches an attribute in a string literal rather than the word a comment.
await t.absent(shell, /["']data-(on|show|signals|bind)/, "chrome uses no attribute protocol");
await t.absent(shell, /innerHTML/, "chrome never emits unescaped markup");

// The active link is marked, and every nav item is a plain anchor. Both are
// what make the header work without the bundle: `aria-current` is the visual
// hairline's source of truth, and a plain `href` navigates before hydration.
await t.matches(shell, /aria-current/, "the active link is marked for assistive tech");
await t.cmd("nav items are plain anchors", async () => {
  const header = await body("navTextLink");
  return /H\.a\b/.test(header) && !/onClick/.test(header);
});

await t.cmd("gate + unit suite are green", policyGreen);

t.finish();
