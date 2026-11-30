# ADR-022: A rich dashboard is a document, and its data seam is the form contract

**Status:** Accepted
**Date:** 2026-11-30

## Context

`renderRoute :: Route -> Lang -> JSX` is total and pure, which is exactly why the
server and the hydrating client agree on the tree. A `JSX` tree is built by the
server and re-run by the same code in the browser; it is not a payload a client
can fetch, so a dashboard that needs *live* data cannot reuse `renderRoute` for a
client-side fetch. The tooling facts were spiked and are settled:

- `Solid.Router.Query` is unusable here. Its `foreign.js` imports
  `@solidjs/router`, which is not installed and, per
  [ADR-021](ADR-021-navigation-is-a-document-request.md), will not be.
- `ServerFunction` bundles and degrades as documented, but only under a transform
  plugin this repo does not run, so a browser call rejects against its stub.
- `Serializable` admits primitives, `Unit`, `Nullable`, `Json`, arrays, `Object`,
  `Record`, and `Reply` — and *rejects* `Maybe`, `Either`, and functions at compile
  time with a `Fail` message. ADTs lose their constructors on the wire.

So the only question left is architectural: when a dashboard needs data, what is
the seam?

## Decision

**Documents only.** A dashboard is a route rendered by the same total
`renderRoute`, and every interaction that changes what the dashboard shows is a
request that returns a document. The typed data seam already exists and is the
form contract in [`App.Form`](../../src/App/Form.purs):

```
request  (form POST, named fields)  ->  decodeX   ->  Submission ADT
response (303 + Set-Cookie/flash)   ->  next document request renders the result
```

There is **no JSON endpoint, no client-owned fetch, and no second route table** for
dashboards. A dashboard's "live" behaviour is the same mechanism as the guest
forms: submit, redirect, render, hydrate. Interactive client state that does not
change the *data* — an open tab, a filter dropdown that hides rows already in the
document, a chart hover — lives in a hydrated region and mutates signals only. It
fetches nothing until the user acts, and when the user acts the answer is a
document.

The seam already has a second alignment: the shell, not the page renderer, owns
document-level state (`RenderCtx`'s `status`, ADR-021 §4 of the spec). A dashboard
that needs to render "your submission failed" does so through the same
`FormStatus` the shell already renders, re-derived in `App.Browser.Entry` from
`?status=` so the hydrating tree matches the server's.

### Why not a `Serializable` JSON sibling

A data sibling of `Route` returning `Serializable` records was rejected because it
buys nothing this architecture does not already have, and costs a second truth:

- The document seam already carries typed payloads: `decodeContact` and
  `decodeNewsletter` are total decoders into ADTs. A JSON sibling would be a
  second, parallel codec for the *same* data, with its own drift risk.
- It re-opens the dual-route-table problem ADR-021 closed: `Route` is the one
  enumeration, and a sibling `RouteData` would need its own completeness
  enforcement to avoid the same orphan class.
- Charts and tables are the dashboard's bulk payload, and they render to HTML
  better than to JSON — the server already knows how to serialise them as markup
  with correct semantics and zero client code.

### Why not client-owned fetch as the *primary* seam

A hydrated region that fetches on mount is a second renderer that must agree with
the server tree across a network round-trip, and it is mutually exclusive with the
"server and client hydrate the same tree" invariant that makes this repo's
SSR/hydration agreement testable. It is allowed only for state that does not change
*what data is shown* (see above), never as the data path.

## The ADT rule at any future seam

If a future requirement genuinely needs data that must cross the wire without a
document — for example a live count polled while a page is open — the shape is
fixed in advance:

1. **Records and `Nullable`, never `Maybe`/`Either`.** The `Serializable` `Fail`
   instances are the compiler enforcing this; do not work around them with
   `unsafeCoerce`.
2. **Every ADT gets a hand-written, total codec pair** (`encode`/`decode` into the
   record shape), and the codec is tested round-trip against every constructor —
   the same discipline `allRoutes` gets in [`Data.Route`](../../src/Data/Route.purs).
3. **The seam is served from the same `Route` codec.** A data endpoint is a
   `Route` variant with `inSitemap: false`, not a string literal path, so route
   completeness invariants still cover it.
4. **`hint` vs record:** prefer the record with an explicit `kind :: String`
   discriminator. It is `Serializable`, reviewable, and the discriminator is what
   the codec switches on. A `hint`-typed handler that smuggles a constructor past
   the type checker is exactly the failure mode the `Fail` instances exist to
   prevent.

## Consequences

- Dashboards are ordinary routes; nothing new is added to `App.Page`,
  `Data.I18n`, or the client build to support them.
- The completeness invariants and the document seam (ADR-021) both continue to
  hold with no exceptions.
- A dashboard that wants "live" behaviour must express it as a document request.
  If that is ever insufficient, the ADT rule above is the only sanctioned escape,
  and it requires a superseding ADR first.
- `Solid.Router.Query`, `ServerFunction`, and `Serializable` remain
  unreachable-by-default: they are not part of the dashboard story and no module
  imports them. That is a gate question the day one does.
