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

## The exception, with its measurement

### Why the lightbox (in the two site repos) is a native `<dialog>`

`@ui-sdk/solid/dialog` **cannot be imported on the server**. Reproduced:

```
$ bun -e "await import('@ui-sdk/solid/dialog')"
error: Client-only API called on the server side. …
  at notSup (…/@solidjs/web/dist/server.js:4851)
  at …/@ui-sdk/solid/dist/popup.js:15
```

Every page here is produced by `renderToString` (ADR-017), so a module that
throws at import cannot be in the document at all. Correctly noted in
`vog`'s `docs/adr/ADR-019-ui-sdk-behaviors.md`, including the earlier reading it
corrects: this is an *import*-time failure, so `keepMounted` never gets a chance
to matter. (`@ui-sdk/solid/drawer` and `/menu` throw the same way, which is why
both are compiled into `ssr`/`dom` trees by `scripts/build-ui-sdk.js` — that
split is not optional.)

What the lightbox in those repos therefore uses is better for this job anyway: a
real `<dialog>` opened by `command="show-modal"` / `commandfor`, which the
browser handles with **no JavaScript**, plus a `form method="dialog"` close. The
carousel inside is still ui-sdk. Asserted in **both** repos by
`e2e/nojs.spec.js` → "the lightbox opens from markup alone", which runs in the
`no-js` project where `javaScriptEnabled: false`.

One owner of carousel state, not two. Wrapping that in a modal primitive would
have put the same page index behind two controllers, which is the class of bug
this whole effort exists to delete.

### Form fields stay `App.Ui.Form`

`@ui-sdk/solid/input` also cannot be imported on the server. Reproduced:

```
$ bun -e "await import('@ui-sdk/solid/input')"
error: Client-only API called on the server side. …
  at notSup (…/@solidjs/server…)
  at …/@ui-sdk/core/dist/foundation/forms/control.js:8
```

`@ui-sdk/solid/field` *does* import cleanly server-side, so this is a property of
the control, not of the whole form family. That distinction is what makes the
decision below a real cost rather than a shrug.

**What adopting `Field` + `Input` would actually buy**, measured against what
these forms do today:

- **Wiring `id`/`for`/`aria-describedby`.** Real, but the current markup already
  pairs every `<legend>`/`<label>` with its control by an explicit `id`, and
  there is no description node to point at.
- **Inline errors after a submit attempt, with the first invalid control
  focused.** This is the valuable one, and it only pays when the error is
  computed *client-side*.
- **Server-supplied `invalid`.** `Field` renders this, but the rendering would
  have to happen on the server — and `Input` cannot.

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
