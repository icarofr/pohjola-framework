# ADR-018: One stylesheet

**Status:** Accepted
**Date:** 2026-11-30

## Context

The pre-Solid build shipped a CSS split: a critical Daisy subset inlined in the
document, the rest loaded with a `media=print` link and flipped to `all` by a
small script. Two problems, both structural rather than cosmetic:

1. **The flip could not live on the element that owned it.** The CSP forbids an
   inline `onload` handler, so the `<link>` that needed flipping could not flip
   itself. The work had to be done by a page-level script reading state the
   link did not have — a second owner for one stylesheet.
2. **A class outside the critical scan painted, then jumped.** Whether a
   template looked right depended on a hand-picked membership list that nothing
   checked against the templates actually in the tree. A new page template was a
   silent regression until someone noticed the layout shift.

Wholesale `@plugin "daisyui"` made it worse in the other direction: the plugin
emits **every** Daisy component whether a template uses it or not, so the sheet
carried recipes nothing in the tree could render.

With Datastar retired (ADR-017) the split also lost its last mechanism: there is
no patch path that swaps CSS at runtime anymore.

## Decision

- One entry, `css/input.css`, compiled to one sheet (`dist/css/styles.css`).
- Tailwind scans with `source(none)` plus an explicit `@source "../src/**/*.purs"`,
  and deliberately excludes `src/App/Layout/Styles.purs`, because that module
  *is* the compiled sheet as a PureScript string; scanning it would re-emit
  every class stored there.
- `scripts/lib/daisy-include.js` exports one list, `daisyInclude`. Daisy does
  not tree-shake its components, so that list is the shake: it is the
  difference between `@plugin "daisyui"` and the recipes the templates emit.
  Edit it when an `App.Ui` primitive starts using a new Daisy component;
  `make daisy-includes` (`scripts/write-daisy-includes.js`) regenerates
  `css/daisy.css` from it and deletes the two superseded split sheets
  (`css/daisy-critical.css`, `css/daisy-full.css`).
- The generated sheet is **not committed**: `css/daisy.css` is gitignored, and
  every target that compiles CSS (`css`, `css-watch`, `design-policy`, `dev`)
  depends on `daisy-includes`. Committing it would make the include list and
  the file two sources of truth, and a clean checkout would compile a sheet
  whose `@import` resolves to whatever was last committed rather than to the
  list as it stands.
- Production inlines the sheet in `<style>`, so there is no render-blocking
  `<link>` on the critical path. `make dev` links `/css/styles.css` instead, so
  live-reload can replace the file without re-rendering the document.
  `App.Layout.Head.stylesheetSolid` is the one place that decides.
- `scripts/embed-css.js` fails the build on an empty or truncated sheet, and on
  a sheet that lost `.hero` or `.drawer` — the same bug one step later, caught
  where it is cheap.
- No hashed second sheet, no `media=print`, no `applyFullCss`, no page-level
  flip script. No new `HeadScript` (ADR-000). Daisy class strings stay inside
  `App.Ui` and `App.Ui.Templates` (ADR-012).

## Consequences

- A page change is a template edit plus `make css`. The server sends HTML that
  is already styled; there is no state in which a document is correctly
  structured and wrongly painted.
- There is no second, component-owned sheet. ADR-023 deleted
  `App.Layout.Head.componentCss`, the inline `<style>` that shipped beside the
  link, and the `.plate-stage*` / `.atelier-lightbox*` rules it carried: those
  rules painted markup no route renders, and they were ~8 KB of a document that
  already inlines ~81 KB of CSS. A component that ships its own styles is now a
  `css/input.css` edit like any other, so the linked and inlined paths are the
  same bytes and cannot diverge.
- The sheet is one budget-checked artifact, so "did the CSS regress" is a build
  question rather than a visual one. It is not free: the inlined sheet is on
  every response, which is the trade the CSP-safe build asks for.
- Adding a primitive that uses a Daisy component nothing else used yet is a
  two-file change (the primitive, and `daisyInclude`). Forgetting the second
  half renders an unstyled component, which is what `make design-policy` and
  the `make dev` screenshot pass exist to catch.
