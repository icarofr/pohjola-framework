# ADR-019: ui-sdk behavior behind a PureScript seam

**Status:** Accepted, and restored in scope by ADR-024. ADR-023 withdrew it when the photo stage — its only caller — was deleted; ADR-024 brings it back because the site's chrome (drawer, menus, theme preference) is now built on the same primitives. The measurements below are the original argument, and they are the argument again.
**Date:** 2026-11-30 (accepted) / 2026-12-01 (withdrawn by 023) / 2026-12-02 (restored by 024)

> ADR-023 retired `App.Ui.Sdk`, `App.Browser.PlateStage` and
> `App.Browser.PlateInvoker`: this framework rendered no carousel and no photo
> lightbox, so the seam had no caller and its CSS was emitted on every page
> instead. ADR-024 restored `App.Ui.Sdk` for a different and larger caller —
> every interactive chrome control — so the seam has a caller again. What is
> still true from ADR-023: the photo stage and its invoker are gone, and they
> stay gone; nothing here renders a gallery.
>
> What survives in code, because it was never ui-sdk's: the native `<dialog>`
> + Invoker Command path (`App.Layout.Attrs.openDialogButton`), the
> `display`-preserved closed layer, and `App.Layout.Shell`'s Escape guard that
> leaves the dialog's own cancel path alone.

## Context

ADR-000 bans custom browser JavaScript, and ADR-017 replaced Datastar with
`purs-solid` hydration. Both left a gap: *behavior* — focus traps, dismissal,
roving tabindex, `aria-*` state, drag and keyboard controls — was still
hand-rolled in PureScript FFI and DaisyUI classes.

The friction showed up in exactly the places the gate could not see:

- `App.Layout.Shell` mirrors the `drawer-toggle` checkbox into a `Signal` so the
  hamburger can animate, attaches a document-level `keydown` listener to close
  it on Escape, and removes it on teardown. Three listeners for one drawer, none
  testable without a browser.
- The photo stage computed slide offsets from `scrollWidth`, `clientWidth` and
  `scrollLeft`, clamped an index, and re-derived focus on every resize. That is
  where its bugs were, and every one was invisible to `make gate`.

Each is a small module with a large, hand-copied implementation repeating at
every call site. They fail the deletion test: deleting one moves the complexity
to the caller rather than concentrating it.

## Decision (as accepted)

Adopt `@ui-sdk/solid` and `@ui-sdk/core` for interactive behavior, behind one
PureScript module: `App.Ui.Sdk`.

### The interface

One record, one render function:

```
Behavior = { layer :: String, open :: Boolean, label :: String
           , side :: Side, prevLabel :: String, nextLabel :: String, ... }
renderBehavior :: Behavior -> Array JSX -> JSX
```

`Layer` is a closed type (`Dialog | Drawer | Menu | Carousel`). A caller cannot
name a layer that has no adapter, so there is no `Nothing` branch to handle and
no runtime "unknown layer" path to test. `layerName :: Layer -> String` converts
one to the adapter's key; it is a `show` and not a `layer.constructor.name` read,
because minification renames constructors.

Adding a behavior adds an arm to `Layer` and an adapter in `src/App/Ui/Sdk.js`; it
does not change the interface.

State stays with the caller. `open` is a `Boolean` read at render time plus an
`onOpenChange` to write back, which is what keeps one signal authoritative
instead of the DOM and a signal disagreeing after hydration.

### The adapter

`src/App/Ui/Sdk.js` was plumbing: props in, ui-sdk parts out, no app logic. It
composed parts with `createComponent`, the call `purs-solid` uses internally
(`Solid.Internal.View.componentElement`). Calling a part function directly loses
the context provider and throws `"The content part must be used inside its
primitive's root."`

### Build: ui-sdk's JSX needs Solid's compiler, not esbuild

ui-sdk ships its Solid build as **raw `.jsx`** under the `solid` export condition.
esbuild cannot compile it: Solid 2 moved the JSX runtime to `@solidjs/web`, whose
`jsx-runtime` entry does not export `jsx` for a generic esbuild pass.
`scripts/build-ui-sdk.js` ran `@solidjs/compiler` (the Oxc pipeline
`@solidjs/vite-plugin` uses) once with `generate: "universal"`, Solid 2's single
output for a tree that renders to a string on the server and hydrates in the
browser.

Compiling `ssr` and `dom` separately produced byte-identical **markup** and still
broke hydration: the two builds emit different instructions and ui-sdk branches on
`isServer`/`isHydrating` internally. The symptom was a page that logged
`hydration-ok` and then emptied `<body>`. One tree removes the class of bug
rather than the symptom.

Only the components the tree actually adopts are compiled, and only the files
their relative imports reach. Shipping behavior for pickers and waterfalls nobody
uses would be the same mistake as an open template set.

## Adopted surface, and what each one had to earn

The seam existed for four layers. One was adopted on measured grounds; three
were refuted on measured grounds. The reasons are recorded because "adopt the
library everywhere" is the wrong default in an architecture whose HTML *is* the
app.

### Carousel: adopted, then retired with its only caller

`App.Browser.PlateStage` rendered through `Sdk.renderBehavior` and held no scroll
math, no index arithmetic, and no key handling. It was the only caller, and it is
why the module had an `isAvailable` probe.

Two defects surfaced while migrating, both worth keeping in the record because
they are properties of the seam rather than of one call site:

- **A closed `<dialog>` measures as zero.** The lightbox's carousel lived inside
  the dialog, and a closed native dialog is `display: none`, so every child
  measured `clientWidth: 0`. ui-sdk therefore measured `pageCount = 1` at
  hydration and clamped every page change to page 1 until a `ResizeObserver`
  fired after the first open — which meant arrow keys pressed early were silently
  ignored. The fix is in the stylesheet, not the adapter: the closed layer keeps
  layout (`display: block`, `visibility: hidden`), so behaviours that measure on
  mount see the real size.
- **A page prop freezes the primitive.** Passing `page` as a number makes the
  carousel controlled, and it then refuses to advance on its own. The seam
  modelled the page as `Maybe Int`, defaulted to `Nothing`, and reported movement
  through `onPageChange`. PureScript compiles `Nothing` to an object, so the
  adapter must unpack it rather than rely on `?? undefined`; the same is true of
  `Effect Unit` thunks, which need `()` to run. Both are silent failures
  otherwise.

ADR-023 removed the caller, and the seam went with it: an adapter with no call
site is a build step, a dependency, and a policy allowlist entry that buy
nothing. Anything adopting a carousel again reinstates the seam in an
application, where the markup that needs it exists.

The template still **pins and patches** the package, because a generated app
inherits whatever the template ships. `@ui-sdk/core` is at `0.1.0-beta.23` with
`patches/@ui-sdk%2Fcore@0.1.0-beta.23.patch`, carrying the same two fixes as
`vog` and `enora-chartier`: a native scroll now settles after 240 ms of quiet
instead of on `scrollend` (`vercel-labs/ui#819` — Safari fires it mid-momentum,
iOS during a rubber band, and the carousel then springs against the native
scroll), and an in-flight slide keeps its accessibility exposure instead of being
`inert` because `inView` is momentarily empty mid-spring. Without the patch every
app scaffolded from this template would start with the defect and need its own
fix, so the pin is part of what the template means by "the carousel is ui-sdk's".

`scripts/carousel-settle.test.js` guards both: it drives the shipped
`carousel-motion.js` with a fake viewport and clock, and three of its five cases
fail against stock `beta.23`. It exists because browser-level tests cannot see
this — with a scripted `scrollLeft`, CSS snapping turns the page regardless of
`scrollend` — and because the first version of this patch was wrong in a way e2e
could not catch: it referenced `quietTimeout`, which is on the upstream branch
but not in `beta.23`, so every `onScroll` threw and the rest timer never armed.

### Drawer, Menu, Dialog: not adopted (they cannot even be imported server-side)

All three are popups. They do not merely fail to render on the server — they
throw while the module is being **imported**, before any props are read, because
`popup.js` calls Solid's `template()` at module top level:

```
Client-only API called on the server side.
    at notSup   (@solidjs/web/dist/server.js)
    at popup.js (@ui-sdk/solid/dist)
```

Measured per module, importing only (no rendering):

| module | server import |
| --- | --- |
| `@ui-sdk/solid/carousel` | ok |
| `@ui-sdk/solid/accordion` | ok |
| `@ui-sdk/solid/tabs` | ok |
| `@ui-sdk/solid/dialog` | throws |
| `@ui-sdk/solid/drawer` | throws |
| `@ui-sdk/solid/menu` | throws |

The failure is at import, so no prop reaches the code that would decide mounting.
`keepMounted` is a client-side answer to "does the closed dialog keep its DOM",
not a server-rendering one.

**Correction (2026-12-02).** The table above is accurate and the reasoning drawn
from it was not. Those measurements are against the **package specifier**,
`@ui-sdk/solid/dialog`, which ships raw `.jsx` under the `solid` export
condition. The app never imports that: it imports the tree
`scripts/build-ui-sdk.js` compiles, and `ssr/dialog.js` imports and renders
fine.

```js
renderToString(closedDialog) // <button data-slot="dialog-trigger" …>Open</button>
renderToString(openDialog)   // <div data-slot="dialog-content" role="dialog" …>BODY</div>
```

So "a server-importing module … cannot be in the document at all" was false for
`dialog`. It is also false for `drawer` and `menu` — which is precisely why this
repo compiles both into `ssr`/`dom` trees and renders them on every page.

The conclusion that survives was then narrowed *again*, and this time the
narrower claim is also wrong. `keepMounted` does server-render the closed
content, but the prop belongs to the **content slot**, not the root:

```
renderToString(closed <Dialog keepMounted>)          -> <button …>Open</button>
renderToString(closed <DialogContent keepMounted>)   -> <div role="dialog" hidden …>BODY</div>
```

The source agrees: `present: (state, { props }) => state.mounted ||
!!props.keepMounted` is evaluated for the `content` slot. The earlier probe
passed `keepMounted` to `<Dialog>` and concluded the prop "does not render its
markup on the server", which is true of that position only. Measured 2026-12-02
against the compiled `ssr/dialog.js` tree.

So the no-JavaScript objection is gone. Where a lightbox does exist (this
scaffolder ships none — the drawer and the menu are the surfaces it renders),
the shape is `keepMounted` on `DialogContent`, a thunk body because `rootScope`
wraps `Root` in a `createMemo` that needs an owner, and opening through
`createDialogController()` because a `<div role="dialog">` cannot be shown by an
Invoker Command. `docs/audits/2026-12-02-ui-sdk-surface-audit.md` records the
reasoning. Everything below about the *cost* of these primitives was measured
correctly and still stands.

That matters more here than it would in a client-rendered app, because the whole
architecture is "the HTML is the app" (ADR-017): the drawer's links and the
menu's links are in the first byte, and hydration only refines them. Swapping in
a portal would move all of it behind a mount.

**Superseded by ADR-026: the drawer is ui-sdk's `Drawer`.** The subsection that
followed described a DaisyUI checkbox drawer (`<label for>` + `:checked`), its
`inert` write, and a set of focus-timing fixes. That mechanism is gone. The
drawer is now `@ui-sdk/solid`'s `Drawer` driven by `createDrawerController`, the
hamburger is a real `<button>` that calls `controller.open()`, focus trapping and
`aria-expanded` are the primitive's job, and `App.Layout.Shell` carries none of
those workarounds. The note is kept out rather than rewritten in place because
the interesting fact is that hand-rolling this was ever considered adequate —
`docs/conventions/chrome-checklist.md` exists so it is not again.

The consequence for this ADR's argument is what survives: a drawer whose links
must be in the first byte is best served by a primitive that renders content
into the server HTML, not by one that portals a mount into it. ui-sdk's `Drawer`
does the former.

**Proving it.** The no-JS suite clicks the hamburger, asserts the panel's links
are in the server markup and become visible from `:checked`, and closes it again.
One Playwright artifact is worth recording: with JavaScript disabled the page's
`setTimeout` and `requestAnimationFrame` never fire, and `locator.click()` gets
its "stable" verdict by sampling once per frame, so the wait can only ever time
out — on a control a real pointer hits first time. The suite settles the box from
the driver side and clicks real coordinates instead, which exercises hit-testing
rather than skipping it with `force`.

- The dropdowns keep `<details>`, so they open with no script and the browser owns
  their expanded state (`<summary>` is a disclosure whose state it maintains). The
  signal adds outside-click and Escape dismissal. Three facts have to hold, and
  each is separate:

  1. **Both directions are bound.** `open` is written from the signal *and* the
     signal is written from the element's `toggle` event. Binding only the
     listener leaves the signal permanently `false`, and a dismissal that clears a
     signal nothing listens to is a no-op. This was the original bug: the header
     took the two signals and named them `_themeOpen` / `_setThemeOpen`, so the
     listeners ran and the panel stayed up.
  2. **The document listeners are attached once, not per open.** Attaching them
     from an effect keyed on "is a menu open" leaves a window, right after the
     click, in which the listener does not exist yet. A keyboard user pressing
     Escape on landing does notice.
  3. **Dismissal closes the element as well as the signal.** A `<details>`
     `toggle` is queued a task out, so for one task after the opening click the
     element is open and the signal still reads closed. Writing `false` to a
     signal that is already `false` changes nothing, and the panel survives the
     Escape. For the same reason the Escape handler has to consider the element,
     not only the signal, when deciding whether the key is its to consume.

  And the guard matters in the other direction: an unguarded document-level
  `preventDefault` on Escape silently breaks a native `<dialog>`, whose own
  cancel path is what closes it. The handler acts only while one of its own
  surfaces is open.

- A dialog stays a native `<dialog>` opened by Invoker Commands
  (`command="show-modal"`), which is why it opens from markup alone. Measured in
  Chrome: it traps Tab itself, sets `:modal`, and returns focus to the invoking
  element on Escape — the behaviour a portal would be adopted to provide.
  `App.Layout.Attrs.openDialogButton` is the typed emitter for that, and it is
  the reason a dialog needs no JavaScript at all.

### The rule this leaves

An adapter is worth writing when the behaviour is **not already in the platform**.
The carousel's scroll/index/keyboard math is not; the dialog's focus trap and the
drawer's checkbox mechanism are. "Adopt the library everywhere it could be
applied" is satisfied by applying it where it replaces hand-written behaviour, and
by writing down, with measurements, where it would remove behaviour the platform
already provides.

A framework does not get to keep such an adapter on the shelf. It carries a
dependency, a compiler pass, and an FFI allowlist entry, and it renders nothing.
The seam belongs in the application that has the markup for it.

## Consequences

- ADR-023 deleted `App.Ui.Sdk`, `App.Browser.PlateStage`,
  `App.Browser.PlateInvoker`, `scripts/build-ui-sdk.js`, the `@ui-sdk/*` and
  `@solidjs/compiler` dependencies, and both allowlist entries.
- The gate stays meaningful: no new browser JavaScript is written by hand.
