# ui-sdk adoption: the interactive-surface audit

**Date:** 2026-12-02
**Supersedes the scope claim in:** ADR-024, ADR-025 (`vog`), ADR-026 (`enora`)
**Companion:** each repo's ADR-0xx "ui-sdk primitives for all chrome behaviors"

A bare statement like "every interactive surface uses ui-sdk" is either true or
it is a slogan. This document makes the claim checkable: it lists every
interactive surface the three sites have, says which primitive owns it, and for
the ones that are *not* a primitive, gives the measured reason.

The claim this document supports is narrower and true:

> **Every interactive behavior that can be a `@ui-sdk/solid` primitive is one.**
> The exceptions are surfaces where the primitive cannot exist in a
> server-rendered document, and each is asserted by a test rather than trusted.

## The table

| Surface | Owner | Why |
|---|---|---|
| Mobile drawer | ui-sdk `Drawer` + `createDrawerController` | Behavior only; content is server markup. |
| Theme menu | ui-sdk `Menu` + `MenuRadioGroup` | Same. |
| Language menu | ui-sdk `Menu` + `MenuRadioGroup`, items rendered as real `<a>` | Same; `render` prop keeps the anchor. |
| Theme preference | ui-sdk `createPreference` | Owns the value, `localStorage`, the pre-paint script. |
| Contact form fields | `App.Ui.Form` (DaisyUI `fieldset`) | Seam only; no route renders it here. |

This repo has no carousel, no lightbox, and no form route: it is the framework
and docs site. Those surfaces live in `enora-chartier` and `vog`, and this
document travels with them. `App.Ui.Form` exists here because the framework is
the upstream source of the seam; the argument below is why every copy of it
stays hand-rolled markup.

## The exceptions, with their measurements

### The lightbox is a native `<dialog>`

The first version of this audit justified the lightbox by saying
`@ui-sdk/solid/dialog` "cannot be imported on the server". **That was wrong**,
and it is worth recording how it was wrong, because the true reason is better.

The measurement behind it was real but aimed at the wrong thing:

```
$ bun -e "await import('@ui-sdk/solid/dialog')"
error: Client-only API called on the server side. …
  at notSup (…/@solidjs/web/dist/server.js:4851)
```

That is the **package specifier**, which ships raw `.jsx` under the `solid`
export condition and is not what the app imports. The app imports the tree
`scripts/build-ui-sdk.js` compiled, and `ssr/dialog.js` imports and renders
fine. Reproduced against the compiled tree:

```js
// closed, the state every server document is in
renderToString(closedDialog)  // <button data-slot="dialog-trigger" …>Open</button>
// open
renderToString(openDialog)    // <div data-slot="dialog-content" role="dialog" …>BODY</div>
```

So dialog *can* server-render. The real reason it is not used:

**A closed dialog emits only its trigger.** `DialogContent` is not in the
document at all (`contains BODY? false` above). That is a fine trade for a
dialog whose content is decoration, and the wrong trade for a photo lightbox:
the plates are the page's content, they carry `width`/`height` and reasonable
`alt` text, and a reader with no JavaScript would get a trigger that opens
nothing. A native `<dialog>` keeps every plate in the document and opens through
`command="show-modal"` / `commandfor` with no script at all — which is why
`e2e/nojs.spec.js` used to assert "the lightbox opens from markup alone".

**Superseded:** ui-sdk's `Dialog` renders a `<div role="dialog">`, which no
Invoker Command can show, so a ui-sdk lightbox is script-opened; its no-JS
guarantee is `keepMounted` on `DialogContent`. This scaffolder ships no
lightbox, so the conclusion above affected nothing here in practice.

There is a second reason, and it is the one that matters most here: the plates
already live inside a ui-sdk `Carousel`. Putting that carousel in a
`DialogContent` would give one page index two owners — the carousel controller
and the dialog's mount lifecycle — which is exactly the desync class this whole
effort exists to delete.

Note what this correction does *not* change: `drawer`, `menu` and `popover` do
reach `popup.js`, and they *are* compiled into `ssr`/`dom` trees by
`scripts/build-ui-sdk.js` — that split is still not optional.

One owner of carousel state, not two. Wrapping that in a modal primitive would
have put the same page index behind two controllers, which is the class of bug
this whole effort exists to delete.

### Form fields stay `App.Ui.Form`

The same wrong measurement produced the same wrong claim here: the package
specifier throws, the compiled tree does not. What is genuinely true is
narrower and still decides the question.

`Field` and `Input` compile to `ssr` and import, but an `Input` is not
self-sufficient in a server document: rendered outside a `Field` it throws

```
Cannot get child id from owner without an id
```

because its ids come from Solid's owner scope (`n()` in `use-primitive.js`),
which the component boundary supplies. So adopting it means adopting the whole
`Field` composition on the server, not dropping an `<input>` in. That is
possible — `createComponent(Input, …)` inside a `Field` root is what a real
adoption looks like — which is what makes the decision below a real cost rather
than a shrug.

**What adopting `Field` + `Input` would actually buy**, measured against what
these forms do today:

- **Wiring `id`/`for`/`aria-describedby`.** Real, but the current markup already
  pairs every `<legend>`/`<label>` with its control by an explicit `id`, and
  there is no description node to point at.
- **Inline errors after a submit attempt, with the first invalid control
  focused.** This is the valuable one, and it only pays when the error is
  computed *client-side*.
- **Server-supplied `invalid`.** `Field` renders this, and now that the
  server-render question is settled this one is genuinely available.

**The reason it does not pay here:** these forms are server-rendered documents.
A `POST` runs, and the answer is a whole new document carrying
`pageRenderer … { status }` (`App/Main.purs`) — the status banner and any field
errors arrive in the response's HTML. There is no client-side submit handler for
a field primitive to improve, so its error machinery would replace a mechanism
that works with no JavaScript, using one that needs a hydration pass and a
client-owned submit.

So the form keeps `App.Ui.Form`: native `required` / `type="email"`, a real
`<form action method>`, and a server-rendered `role="status"` banner. That works
with scripting off, which a `Field`-driven inline error would not.

This repo has no contact route, so the form template is a seam exercised by the
site repos rather than by anything here. `App.Ui.Form` exists because the
framework is the upstream source of that seam, and a downstream repo copying it
is the point.

## How this stays true

"Use ui-sdk where it applies" as prose decays. All three repos now run:

```
make gate   # → "no hand-rolled interactive behavior (ui-sdk owns it)"
```

`Policy.Contract.handRolledBehaviorPatterns` names the shapes the trees used to
contain — `drawer-toggle`, the DaisyUI ` drawer-button` class,
`closeDropdownElement`, `elementOpen`, `detailsOpen` — and the gate rejects them
anywhere in the chrome. Verified by injecting each regression: all three gates
fail, and pass again once removed.

The scanner is `findForbiddenInCode`, not `findForbiddenInFiles`, because a
docstring explaining *why* a shape was removed must stay free to name it.
Without that distinction the gate punishes the one place a future reader learns
what bringing the shape back costs.


## The catalog sweep, not just the guessed rows

The table above was written from the ticket's list of likely areas, not from
the package's actual contents. Closing that ticket meant checking **every**
documented component — 55 of them — against all three trees, then answering per
row instead of per ticket.

Nine of the rows had no surface to convert at all. There is no FAQ content in
any of the three sites (`H.details` count is 0; the word "details" appears three
times and always in prose), no filter or facet control on the work index — it is
a flat link list grouped by programme — no tooltip or popover on any affordance,
and no long-page scroll pane. `navigation-menu` exists to group links into
*panels behind triggers*; these nav bars are four flat destinations, so hiding
them behind a trigger would be a lateral move that costs the reader a click.

The remaining rows were answered with measurements rather than preference:

| Candidate | Answer |
| --- | --- |
| `dialog` for the lightbox | **Adopted where a lightbox exists.** `keepMounted` belongs on `DialogContent`, not `Dialog`, and there it server-renders the closed layer in full. Opening is script-only, so the no-JS guarantee is the content. This repo renders no lightbox. |
| `field`/`input` for the form | **Rejected, and unsafe.** A bare `input` throws `Cannot get child id from owner without an id` in SSR; a full `Field` composition would make validation messages script-only and regress a form that currently works with none. |
| `toast` for the form result | **Rejected.** A toast is transient by definition; the form result is durable server-rendered page state that must survive a reload, and `role="status"` already announces it. |
| `segmented-control`, `toggle-group`, `tooltip`, `popover`, `collapsible`, `accordion`, `scroll-area`, `navigation-menu` | **Rejected — no surface.** Listed to make clear they were checked, not overlooked. |

### What the sweep did find

Auditing the compiled tree, rather than the ticket's guesses, surfaced a real
defect: `tree.js` here was already exact — four exports, four readers — so this repo's bundle was unaffected. The same check now guards it.

Pruning it exposed the reason nothing had caught it — no check read the tree's
contents. `Scan.findTreeExportsWithoutReader` now fails the gate when a tree
export has no `tree.<name>` reader in `App.Ui.Sdk`, or when `tree.js` and
`tree.dom.js` disagree about what they export. It is a regression test with
teeth: re-adding `dialog` to the tree fails the gate with `["dialog"] ≠ []`,
and removing it passes again.

That is the same lesson as the map's third case — a list believed instead of
measured. The guessed rows were fiction; the tree was where the drift actually
was.


### The carousel adapter, compared across the three

Comparing the adapters rather than reading them found the framework carrying the
least correct composition of the three, in the repo every fork copies.

The framework shipped the worst of the three: `CarouselContent` with `children: slides.map(realize)` and no item part, so every slide was announced as one block. It had no page that renders a carousel, so nothing could have caught it by looking — and both forks inherited the shape.

Three things now hold in all three adapters, each ported from whichever site had
proved it:

| Invariant | Why |
| --- | --- |
| Every slide is a `CarouselItem` | The item is what emits `role="group"` and `aria-roledescription="slide"`. Raw children paint the same pixels and announce the set as one block. |
| Both `onPageChange` and `onPageChangeComplete` are wired | The live write keeps a caption in step with the tab; the settle write corrects it when a gesture resolves backwards, since an aborted swipe ends on a page the live callback never reported. |
| `tabindex: 0` on both step buttons | ui-sdk's step attributes emit none, and Safari's limited Tab skips both arrows without one. |

`Scan.findCarouselWithoutItems` enforces the first, because it is the one that
fails silently — the others are visible to a keyboard user. Verified by
reverting the framework's adapter to the raw-children form: the gate fails with
`App.Ui.Sdk renders CarouselContent children without CarouselItem`, and passes
restored.

Why a source check and not a render test: a bare primitive cannot be
server-rendered outside a page root (`Cannot get child id from owner without an
id`), and the framework has no page that renders a carousel at all. The
composition invariant is what can be asserted from the tree; enora's e2e suite
covers the rendered result where a carousel actually exists.


## The two invariants a manifest scan cannot reach

Three of the drifts this map exists to stop are settled by source-level checks.
Two are not, and they are now measured rather than deferred:

### Focus state after load

The "auto-selected hamburger" was the drawer's focus effect running its closed
branch on the first pass, landing focus on the trigger and making it match
`:focus-visible` the instant the page appeared. A file scan cannot see it — the
code was correct-looking and every suite was green — so it is asserted by a
browser probe that loads the page at a mobile viewport and requires
`document.activeElement` to be neither the trigger nor anything with
`:focus-visible`. Present in `e2e/navigation.spec.js` in all three sites.

### Contrast against the palette that ships

`TextTone` used to prove its floor by asserting an **alpha** (`>= 67`) and
claiming `4.5:1` in a comment. Those are different claims: the ratio is fixed by
the palette, so retuning `base-100` or `base-content` would leave the alpha test
green while the page rendered under AA. `Test.Support.Contrast` now parses the
stylesheet's own tokens, composites each tone over the surface at its alpha, and
computes the WCAG 2.1 ratio. A regression fails with the measurement, not a
boolean:

```
text-base-content reads 2.30:1 over base-100, under the 4.50:1 AA floor
```

Verified by darkening `base-content` toward the surface in each repo and
confirming the failure above, then restoring. The floor is asserted against the
light theme; the dark block restates the same variable names and was checked by
hand (every tone clears 7:1 there).

That is the honest boundary: one property needs a browser, one needs arithmetic
over the tokens. Neither is covered by the manifest scan, and neither is left
as an assertion in a comment any more.
## What this document does not claim

- It does not claim a primitive for every widget. u-sdk has 66 components and
  these sites are mostly prose; a rating widget on a portfolio would be a
  dependency, not an improvement.
- It does not claim the form is as good as it could be. It claims that swapping
  in `Field` today would trade a no-JS mechanism for a client-only one, and that
  the cost is recorded rather than hidden.
- It does not claim the lightbox is a compromise. It is the documented way to
  open a modal without JavaScript, and it is the only element of the two that
  the browser itself implements.
