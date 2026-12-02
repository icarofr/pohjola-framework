# ADR-024 — ui-sdk primitives for all chrome behaviors

**Status:** Accepted — 2026-12-02. Supersedes the ui-sdk half of
[023](ADR-023-delete-unreachable-stage.md). Reverses the "keep the native
disclosure" reasoning recorded in [019](ADR-019-ui-sdk-behaviors.md).

## Context

ADR-023 deleted the ui-sdk seam and, with it, any use of the primitives. The
argument was that the framework rendered nothing that needed them, and the
remaining chrome — a drawer, two dropdowns, a theme preference — was already
written by hand against `<details>` and the DaisyUI `drawer-toggle` checkbox.
ADR-023 left one condition on that: ui-sdk's `Menu` omits its panel from server
markup while closed, so replacing the language `<details>` would leave a
no-script reader with no language switcher at all.

That last point is true, and it is not a reason to keep the hand-written
version. It is a reason to render the destinations twice: once as the primitive
for readers with script, once as real anchors in a `<noscript>` list for
readers without. The hand-written `<details>` bought a working no-JS menu by
paying for it with behavior nobody should be writing in 2026.

What the hand-written chrome actually cost, per control:

- **Drawer.** DaisyUI's checkbox `drawer-toggle` plus a document `click`
  listener, a document `keydown` listener, a `focusin` guard, a
  `tabIndex`/`role="button"`/`onKeyDown` `<label>` standing in for a button, a
  deferred focus dance, and a settle loop re-applying focus across twelve
  animation frames. All of it existed because a `<label>` is not focusable and
  a checkbox's activation behavior parks focus on an `sr-only` node.
- **Menus.** A `<details>` with a queued `toggle` event, which is inherently
  racy: for one task after a click the element is open while the signal still
  reads closed. Defending that needed element ids passed into JS, a document
  click listener, and an Escape listener consulting *both* the signal and the
  DOM — a two-writer bug kept alive by hand.
- **Theme.** `applyTheme` writing `data-theme`, `data-theme-pref`, and
  `localStorage`, plus a `themeInitScript` to replay the saved value before
  paint, plus a mapping from preference to palette that had to stay in three
  places at once.

None of that is the site's problem to solve. It is the definition of a ui-sdk
primitive.

## Decision

**Every interactive chrome behavior the site renders goes through a
`@ui-sdk/solid` primitive, behind `App.Ui.Sdk`.** Hand-written DOM behavior is
the exception that needs a written reason, not the default.

| Control | Primitive |
|---|---|
| Mobile drawer | `Drawer` + `createDrawerController`; header trigger is a `<button>` calling `controller.open()` (the documented "opening from anywhere" shape) |
| Theme menu | `Menu` wrapping `MenuRadioGroup` (`data-checked` is the selection) |
| Language menu | `Menu` + `MenuRadioGroup`, each item rendered as a native `<a>` through the primitive's `render` prop |
| Theme preference | `createPreference` (`data-theme-pref`, `localStorage`, pre-paint script) mapped onto the DaisyUI palette |

`Sdk.chromePreferences` is that last mapping and nothing else: preference
`light` → `data-theme="pohjola"`, `dark` → `"pohjola-dark"`, `system` → the
attribute removed so `prefers-color-scheme` decides.

The drawer's controller is created once, before either the trigger or the sheet
renders, so both are wired to the same handle from their first render.
`DrawerTrigger` only resolves a drawer it can see; a header button cannot be
one, so the documented outside-trigger shape applies. `aria-expanded` mirrors
`onOpenChange` — a trigger outside the root has no other way to hear the
drawer's answer.

### The no-JS contract, restated

- Every page renders, and every internal link is a real anchor with a real
  `href`.
- The drawer and both menus do not open. This is accepted: they are
  progressive enhancements over a page that already navigates.
- **The language destinations are still reachable**, because a reader who
  cannot reach another language cannot read the site at all. They are rendered
  as real anchors inside a `<noscript>` list from the same `languageEntries` the
  menu reads.
- That `<noscript>` is a **sibling** of the `hidden md:flex` wrapper, never a
  child of it. As a child it inherited `hidden` and vanished below `md` — a
  phone with no script had no language links anywhere, which is exactly the
  reader the fallback exists for.

This is asserted in `e2e/nojs.spec.js`.

### Why hand-written markup was not merely ugly

Each hand-written control was a second owner of a fact the primitive already
owns: the drawer's open state, the menu's open state, the theme preference.
Every one of those needed a listener to reconcile the two owners, and each
listener was a place for the two to disagree. The failures were not
hypothetical — they were the drawer focusing an invisible node, and Escape
passing through a panel that the signal still believed was closed.

## Consequences

- Chrome behavior is versioned upstream and fixes arrive with the package
  rather than with a patch to `Shell.purs`.
- The app-side code left is exactly what is the app's: DaisyUI classes, label
  copy, the preference-to-palette map, and the no-JS anchors.
- `untypedElementAllowlist` and `ffiAllowlist` shrink: the `<details>` FFI
  (`dropdown`, `detailsOpen`, `closeElement`, `elementOpen`) and the
  `App.Layout.Attrs` foreign module are deleted, and the policy gate now proves
  no FFI module can appear without an allowlist entry.
- The two-tree build (`ssr`/`dom`, selected by the package's `browser` field) is
  mandatory. A single universal compile evaluates DOM templates at module load
  on the server.
- A `MenuRadioGroup` rendered outside a `<Menu>` throws. That is why the mobile
  drawer renders the *same* `themeMenu`/"langMenu` primitives rather than a
  flattened copy of their items — the flattened copy is what crashed the closed
  drawer on the sibling site.
- Native `<details>` and the DaisyUI `drawer-toggle` checkbox remain correct in
  one place only: the `<noscript>` language list, where there is no script to
  run either way.

- The catalog was swept, not sampled. All 55 documented components were checked
  against all three trees, and nine of the plausible candidates had no surface
  here at all — no FAQ, no facets, no tooltips, no scroll pane, and nav bars
  that are flat links rather than panels behind triggers. The rejections are
  recorded in the surface audit so they are decisions, not omissions.
- An exported tree the adapter never reads is a cost, not a capability: the tree was already exact: four exports, four readers.
  `Scan.findTreeExportsWithoutReader` now fails the gate on an orphaned export
  or a disagreement between `tree.js` and `tree.dom.js`.
