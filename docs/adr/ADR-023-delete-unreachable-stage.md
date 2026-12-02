# ADR-023: Delete the unreachable photo stage, its invoker, and the ui-sdk seam

**Status:** Accepted, except its ui-sdk half, which ADR-024 supersedes. The stage and its invoker are still deleted; the seam returns because the chrome needs it.
**Date:** 2026-12-01 (accepted) / 2026-12-02 (ui-sdk half superseded by 024)

## Context

The `purs-solid` port (ADR-017) imported two artefacts that were proven in a
photography site: a photo stage (`App.Browser.PlateStage` — a scroll-snap
carousel inside a native `<dialog>` lightbox), a document-level delegation that
landed the lightbox on the clicked tile (`App.Browser.PlateInvoker`), and the
`App.Ui.Sdk` seam the stage rendered through (ADR-019).

None of them had a caller here. `App.Ui.Templates` has no photo stage
template, no route renders `plateStage`, and nothing emits a
`command="show-modal"` tile except `App.Layout.Attrs.openDialogButton`, which
nothing calls. The stage was a primitive in a framework whose pages are a
landing page, an editorial page, a card hub and a docs page.

The cost was not zero, and it was paid on every response:

| artefact | cost |
|---|---|
| `plateStageCss` + `lightboxCss` | ~10 KB of the ~81 KB inline `<style>` in every document |
| `componentCss` | an inline `<style>` beside the stylesheet `<link>` in dev and static export |
| `scripts/build-ui-sdk.js` | a Solid-compiler pass before every client build |
| `@ui-sdk/core`, `@ui-sdk/solid`, `@solidjs/compiler` | three dependencies, one disabled by prefix |
| `PlateInvoker` FFI | an allowlist entry, so the FFI floor was "five modules" for nothing |
| `App.Ui.Sdk` in `uiPrimitiveModules` | an import ban protecting a module no view may use |

Measured on this tree before the deletion (production build, inlined sheet):
96,821 bytes of document, 81,033 of them CSS, of which ~10 KB painted markup
that did not exist. After: 86,752 bytes of document with a 70,966-byte sheet —
a 10,069-byte document and a 10,067-byte sheet, every byte of it styles for
markup no route renders.

A dead seam is worse than a missing one. It is the thing a reader copies: a
`PhotoSlot.Stage` in `App.Ui.Picture`, a `stageCap` rung in the generated
ladder, and a `data-slot="carousel-viewport"` contract in two files all say
"this app has a gallery" to every agent that greps for one.

## Decision

Delete all of it. A framework ships the closed set of primitives its templates
actually render; the gallery belongs in the application that has the photos.

Concretely:

- Delete `src/App/Browser/PlateStage.purs`, `src/App/Browser/PlateInvoker.purs`,
  `src/App/Browser/PlateInvoker.js`, `src/App/Ui/Sdk.purs`, `src/App/Ui/Sdk.js`
  and `scripts/build-ui-sdk.js`.
- Delete `App.Layout.Head.componentCss` and `lightboxCss`. `stylesheetSolid` now
  emits `<link>` in dev and the compiled sheet in production, nothing else, so
  the two paths are the same CSS (ADR-018).
- Delete `PhotoSlot.Stage` and the generated `stageCap` rung. `Picture` keeps
  `Bleed`, `Card`, `Mosaic` and `Thumb` — the slots the templates name.
- Drop `@ui-sdk/core`, `@ui-sdk/solid` and `@solidjs/compiler` from
  `package.json`, and the `build-ui-sdk` step from `make client`.
- Drop `PlateInvoker` from the FFI allowlist and `App.Ui.Sdk` from
  `uiPrimitiveModules`, and update the exact-list assertions that pin both.

What stays, because it was never ui-sdk's:

- `App.Layout.Attrs.openDialogButton` / `openDialogButtonWith` — the typed
  emitter for Invoker Commands. A native `<dialog>` opened from markup is a
  platform capability, not a library behavior, and the pair is what makes a
  dialog need no JavaScript. It is exported, tested by the FFI-shape tests, and
  documented as the seam an application adopts when it adds one.
- The Escape guard in `App.Layout.Shell` that only consumes the key while one of
  its own surfaces is open, so a native `<dialog>` keeps its cancel path.
- The `display`-preserved closed-layer rule from ADR-019, as a measurement: any
  behaviour that measures on mount inside a closed dialog reads zero unless the
  closed state keeps layout.

## Consequences

- Every document loses ~10 KB of CSS, the inline `<style>` that duplicated the
  linked sheet disappears, and `make client` loses a compile pass.
- The FFI floor is three modules plus the Bun/SQL adapters: `Shell`'s task
  queue, `Attrs`' disclosure reader and untyped attribute shapes, and the
  server adapters. That is the number the gate asserts.
- `make gate` still has a real probe for the untyped surface: `Attrs`, `Head`
  and `BodyFace` are the only modules allowed to reach `Solid.DOM.element`, and
  `Head` is the only one allowed to emit a `<script>`. The suite gained a 28th
  check from this ADR: an FFI allowlist entry whose module is gone, or which no
  longer imports JS, is reported — the failure mode this ADR was written to fix
  cannot come back quietly.
- An application that wants the gallery restores it *with its markup*: a stage
  template, a `Stage` slot, a `stageCap` rung, and a behavior adapter. The ADRs
  keep the measurements (ADR-019) so that work starts from evidence instead of
  from a dead module that half-describes it.
