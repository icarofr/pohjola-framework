# ADR-019: ui-sdk behavior behind a PureScript seam

**Status:** Accepted
**Date:** 2026-11-30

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
- `App.Browser.PlateStage` computed slide offsets from `scrollWidth`,
  `clientWidth` and `scrollLeft`, clamped an index, and re-derived focus on every
  resize. That is where its bugs were, and every one was invisible to
  `make gate`.

Each is a small module with a large, hand-copied implementation repeating at
every call site. They fail the deletion test: deleting one moves the complexity
to the caller rather than concentrating it.

## Decision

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
because minification renames constructors (see the consequences).

Adding a behavior adds an arm to `Layer` and an adapter in `src/App/Ui/Sdk.js`; it
does not change the interface.

State stays with the caller. `open` is a `Boolean` read at render time plus an
`onOpenChange` to write back, which is what keeps one signal authoritative
instead of the DOM and a signal disagreeing after hydration.

### The adapter

`src/App/Ui/Sdk.js` is plumbing: props in, ui-sdk parts out, no app logic. It
composes parts with `createComponent`, the call `purs-solid` uses internally
(`Solid.Internal.View.componentElement`). Calling a part function directly loses
the context provider and throws `"The content part must be used inside its
primitive's root."`

### Build: ui-sdk's JSX needs Solid's compiler, not esbuild

ui-sdk ships its Solid build as **raw `.jsx`** under the `solid` export condition.
esbuild cannot compile it: Solid 2 moved the JSX runtime to `@solidjs/web`, whose
`jsx-runtime` entry does not export `jsx` for a generic esbuild pass.
`scripts/build-ui-sdk.js` runs `@solidjs/compiler` (the Oxc pipeline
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

The seam exists for four layers. One is adopted on measured grounds; three are
refuted on measured grounds. The reasons are recorded because "adopt the library
everywhere" is the wrong default in an architecture whose HTML *is* the app.

### Carousel: adopted

`App.Browser.PlateStage` now renders through `Sdk.renderBehavior` and holds no
scroll math, no index arithmetic, and no key handling. It is the only caller, and
it is why the module has an `isAvailable` probe.

Two defects surfaced while migrating, both worth keeping in the record because
they are properties of the seam rather than of one call site:

- **A closed `<dialog>` measures as zero.** The lightbox's carousel lives inside
  the dialog, and a closed native dialog is `display: none`, so every child
  measures `clientWidth: 0`. ui-sdk therefore measured `pageCount = 1` at
  hydration and clamped every page change to page 1 until a `ResizeObserver`
  fired after the first open — which meant arrow keys pressed early were silently
  ignored. The fix is in the stylesheet, not the adapter: the closed layer keeps
  layout (`display: block`, `visibility: hidden`), so behaviours that measure on
  mount see the real size.
- **A page prop freezes the primitive.** Passing `page` as a number makes the
  carousel controlled, and it then refuses to advance on its own. The seam models
  the page as `Maybe Int`, defaults to `Nothing`, and reports movement through
  `onPageChange`. PureScript compiles `Nothing` to an object, so the adapter must
  unpack it rather than rely on `?? undefined`; the same is true of `Effect Unit`
  thunks, which need `()` to run. Both are recorded in the adapter's comments
  because both are silent failures otherwise.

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

The consequence is blunt. Every page here is produced by `renderToString`
(ADR-017), and the browser bundle imports the same tree, so a server-importing
module is not a trade between behaviour and progressive enhancement — it cannot
be in the document at all.

That matters more here than it would in a client-rendered app, because the whole
architecture is "the HTML is the app" (ADR-017): the drawer's links, the menu's
links, and the lightbox's photos are in the first byte, and hydration only refines
them. Swapping in a portal would move all of it behind a mount.

What survives from the original friction, and why each piece is right:

- The hamburger keeps DaisyUI's checkbox. The trigger is a `<label for>`,
  `:checked` reveals the panel, and the links are plain anchors in the server
  HTML. It opens, closes, and navigates with no script at all.

What the drawer *did* get was the a11y work the friction had exposed, all of it in
`App.Layout.Shell`:

- The `<label for>` trigger was not focusable and had no keyboard activation, so
  the drawer could not be opened by keyboard. It is now `tabIndex 0`,
  `role="button"`, with an Enter/Space handler that clicks the element's own
  activation — one path, not a parallel one.
- The page behind an open drawer stayed in the tab order, so Tab walked off the
  panel onto links the user could not see. `.drawer-content` is now `inert`,
  which removes it from hit-testing, the tab order, and the accessibility tree
  together. That needed the module's one foreign import, because `inert` is not
  in `dom-indexed`'s row.
- Opening moved no focus, and closing restored none. The panel is now the landing
  spot on open (`tabIndex -1`) and the hamburger the landing spot on close. The
  move is deferred one task because it races the `inert` write: the trigger is
  inside `.drawer-content`, so making that subtree inert blurs it.
- DaisyUI keeps `.drawer-side` at `visibility: hidden` for 100ms after open, so a
  `focus()` in that window is a no-op and focus fell to `<body>`. The open state
  now drops the transition delay; closing keeps it.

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
  `preventDefault` on Escape silently breaks the native `<dialog>`, whose own
  cancel path is what closes the lightbox. The handler acts only while one of its
  own surfaces is open.

- The lightbox keeps the native `<dialog>` opened by Invoker Commands
  (`command="show-modal"`), which is why it opens from markup alone. Measured in
  Chrome: it traps Tab itself, sets `:modal`, and returns focus to the invoking
  tile on Escape — the behaviour a portal would be adopted to provide.

### The rule this leaves

An adapter is worth writing when the behaviour is **not already in the platform**.
The carousel's scroll/index/keyboard math is not; the dialog's focus trap and the
drawer's checkbox mechanism are. "Adopt the library everywhere it could be
applied" is satisfied by applying it where it replaces hand-written behaviour, and
by writing down, with measurements, where it would remove behaviour the platform
already provides.

## Consequences

- The gate stays meaningful: no new browser JavaScript is written by hand.
  ui-sdk is compiled from a pinned dependency into a generated tree, and the only
  hand-written file touching it is the adapter.
- `App.Ui.Sdk` is the test surface. Behavior tests cross one seam instead of
  reaching into `Shell`'s listeners.
- DaisyUI keeps styling; ui-sdk supplies semantics. The two agree on `data-*`
  attributes, so a migrated component renders the same markup shape.
- The generated tree must be rebuilt when `@ui-sdk/*` changes. `make client` and
  `make bundle` both run it, so a stale tree cannot ship silently.
- **`layerName` is `show`, not a constructor read.** The adapter used to read
  `layer.constructor.name`. That is correct in development and silently wrong in
  the bundle: minification renames the constructor, `Carousel` arrived as `n`, the
  adapter threw `no adapter for n`, hydration aborted, and the page rendered its
  server markup as a still image — slides present, no pager, no scroll. One
  `show` instance fixes the whole class.

## Alternatives considered

- **Hand-rolled behavior FFI per component.** Rejected: that is the status quo the
  gate cannot test, and it repeats per call site.
- **A generic esbuild JSX loader.** Rejected: it does not produce Solid 2's server
  output, so hydration keys would never match.
- **Adopting every ui-sdk component.** Rejected: unused behavior is shipped weight
  and an open surface to keep tested. The seam opens on demand.
