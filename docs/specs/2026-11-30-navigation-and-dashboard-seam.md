# Navigation and the dashboard seam (decision spec)

**Status:** Active
**Date:** 2026-11-30
**ADRs:** [020](../adr/ADR-020-prefetch-is-request-shaped.md),
[021](../adr/ADR-021-navigation-is-a-document-request.md),
[022](../adr/ADR-022-dashboard-data-seam.md)

Implementation-facing summary of the navigation-model decisions. Each rule below
maps to an invariant that is already enforced by a test or a compiler error; the
ADRs hold the reasoning and the measurements.

## 1. A click is a document request

Every internal link is a plain `<a href>` produced by `Route`'s codec. There is no
link interception, no client route table, and no transition machinery. The server
is the only router.

- `Route` is the single enumeration. `routeUrl` is the single encoder,
  `routeFacts` the single source of title/description/staticness/sitemap.
- `allRoutes` is derived from `Generic` + `BoundedEnum`, so adding a constructor
  expands it automatically; the cardinality tests fail if a route can be orphaned
  from the sitemap or the static export.
- A new route is added with `make new-feature NAME=X WIRE=1`; the generator wires
  both halves of `App.Page` and the dictionary.

## 2. The SPA feel is prefetch, not routing

One `<script nonce="…" type="speculationrules">` block in the head:

```json
{"prefetch":[{"source":"document","where":{"href_matches":"/*"},"eagerness":"moderate"}]}
```

- Emitted by `App.Layout.Prefetch.speculationRulesScript` with the request's CSP
  nonce. Omitting or misplacing the nonce makes the browser drop the block
  silently, so `e2e/prefetch.spec.js` asserts the nonce on the raw server
  response.
- `prefetch` (not `prerender`): a prefetched document is still a real navigation,
  which keeps `DOMContentLoaded`, script execution, and CSP semantics identical to
  an unprefetched one.
- Navigation responses carry `Cache-Control: private, max-age=10`, so Back serves
  from cache.
- No JavaScript: the links work; there is simply no early request.

## 3. A rich dashboard is still a document

Per [ADR-022](../adr/ADR-022-dashboard-data-seam.md), a dashboard is a `Route`
rendered by the same total `renderRoute`. Its data seam is the form contract in
`App.Form`: named fields → total `decodeX` → `Submission` ADT → 303/document reply.
There is no JSON sibling route and no client-owned fetch as a data path.

If a wire-only seam becomes necessary, the allowed shape is fixed:

- `Serializable` types only: records, `Nullable`, primitives, arrays. The `Fail`
  instances on `Maybe`/`Either` are the enforcement; do not evade them.
- Every ADT gets a total, round-trip-tested `encode`/`decode` pair.
- The endpoint is a `Route` variant with `inSitemap: false`, so route
  completeness still covers it.
- Prefer a record with an explicit `kind :: String` discriminator over a `hint`.

## 4. Document chrome owns document-level state

`FormStatus` (and anything like it) is a property of the shell, not a parameter
threaded through `pageRenderer`'s feature signatures. The server renders it into
`siteShell`; `App.Browser.Entry` parses `?status=` on load so the hydrating tree
matches the server tree. Any new document-level flag takes the same route: render
it in the shell, parse it in the entry, never as a positional argument to the page
renderer.

## 5. Two matches in `App.Page`, and why both exist

`App.Page` is the route → view seam, and it has exactly two halves:

```purescript
renderRoute :: Route -> Lang -> JSX
pageRenderer :: Config -> RenderCtx -> Route -> Lang -> Aff (Either AppError JSX)
```

- `renderRoute` is total and pure, and it is what `App.Browser.Entry` hydrates.
  It must stay pure: a signal or an `Aff` here would make the client tree depend
  on something the server cannot reproduce.
- `pageRenderer` is the effectful half `App.Main` (and `App.Cli.ExportStatic`) call
  to produce a response. A static route's arm is `pure (Right (view lang))`; a
  data-backed route fetches through its service and returns `Left AppError` on
  failure.
- Adding a route without both arms is a compile error, so "the server renders it
  but the client cannot hydrate it" is not a representable state.

## 6. Images go through one emitter

All responsive images are emitted by `App.Ui.Picture.photo` with a slot:

| Slot | Cap | Use |
|---|---|---|
| `Bleed` | uncapped (up to 1600) | full-bleed hero |
| `Card` | 720 | cards, teasers |
| `Mosaic` | 720 | gallery grid |
| `Thumb` | 400 | thumbnails, strip |

There is no `Stage` slot: ADR-023 deleted it with the photo stage that was its
only caller. An application that renders a modal viewer adds the slot and its
cap back *with* the template that needs them.

Caps live in `scripts/lib/photo-ladder.js` (`widths: [400, 540, 720, 800, 1600]`),
written to `Data.PhotoLadder` so `Picture` does not keep a second copy.

Reaching for a raw `<img src="….jpg">` is a defect: it bypasses the ladder and
ships hero-sized bytes into a small box.

## Verification

| Claim | Evidence |
|---|---|
| Prefetch block is nonced and shipped | `e2e/prefetch.spec.js` (5 tests) |
| Hover prefetch precedes the click | `e2e/prefetch.spec.js`, CDP network trace |
| Prefetched clicks are real navigations | `e2e/prefetch.spec.js` |
| Works with no JS | `e2e/nojs.spec.js`, `e2e/prefetch.spec.js` |
| Route completeness | `Data.Route.allRoutes` derivation + `test/Route/RouteSpec.purs` |
| Server/client tree agreement | `e2e/navigation.spec.js` (no `hydration failed` console entry) |
| Both `App.Page` halves stay wired | `test/ContractSpec.purs`, `scripts/verify-generator-fixture.js` |
| One HTML representation per route | `test/ContractSpec.purs` (`private, max-age=10`) |
