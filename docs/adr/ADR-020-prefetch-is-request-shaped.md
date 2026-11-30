# ADR-020: Prefetch is request-flavoured, not router-flavoured

**Status:** Superseded by ADR-021
**Date:** 2026-11-30

## Context

Every link in this app is a real anchor with a real `href`. ADR-017 settled that
deliberately: navigation is the browser's job, and `Solid.Router`'s path grammar
(a second one beside `Data.Route`) never enters the tree.

The consequence is that a click costs a full document. Measured against a running
server (Playwright + CDP, `Network.responseReceived`):

| Navigation | `fromDiskCache` | `fromPrefetchCache` |
|---|---|---|
| `/en` → `/en/about` | `false` | `false` |
| `back` to `/en` | **`true`** | `false` |
| after `link[rel=prefetch]` | `false` | **`true`** |

So the back button is fast (the browser's own cache) but *forward* navigation
always pays, which is the direction a visitor travels. The old Datastar transport
prefetched on hover and this was lost with it. `docs/conventions/server.md` at the
time still claimed "without a freshness lifetime … the hover prefetch becomes pure
overhead", i.e. the documentation asserted a capability the code no longer had.

*(Superseded the same day by ADR-021, which shipped the nonced Speculation Rules
mechanism this ADR lists as "preferred, pending one decision". The measurements
below are kept as the record they were written to be; the `max-age=10` rationale
they ask `server.md` to correct is corrected.)*

This ADR is the write-up requested before choosing a mechanism. It records what
each candidate actually buys, and — the part that is easy to get wrong — which one
is architecturally affordable.

### Why not `Solid.Router`

`purs-solid` *does* ship `Solid.Router`, and it has exactly the affordance asked
for: `routeWith { preload }` receives `intent: "initial" | "navigate" | "native" |
"preload"`, and `"preload"` fires on intent ahead of a click. `Solid.Router.Query.prefetch`
further warms a cached loader.

It is not usable here, for four independent reasons, only the first of which is
about packaging:

1. **It is not installed.** `Solid.Router`'s JS imports `@solidjs/router`.
   `node_modules` has `solid-js`, `@solidjs/signals`, `@solidjs/web`, and
   `@solidjs/compiler` — no router. Adopting it is a new dependency, not a flag on
   something already present.
2. **The hijack contradicts the architecture.** The module's own contract: "the
   router intercepts same-origin clicks". That converts every document into one
   SPA, which is what "S" in SPA means. It reverses ADR-017's central decision and
   makes the route table a client concern.
3. **There is nothing to preload.** `preload` exists to start *data* loading so
   the matched component can render. Its companion is `Query` — "from the cache
   when it's fresh, loading it otherwise". Every page here is rendered by
   `pageRenderer` on the server; the document arrives complete and there is no
   client fetch to start. A `preload` hook would have no body, and
   `Query.prefetch` would warm a cache nothing reads.
4. **Two route grammars.** `route @"/users/:id<int>"` is a compile-time path type.
   `Data.Route` is the single bidirectional codec, total in both directions,
   tested over `allLangs × allRoutes`, and shared by server and browser. Two
   grammars for one URL space is the exact drift ADR-013 exists to prevent, and
   the router's is not typechecked against the codec's.

The honest summary: Solid Router is the right tool for the architecture it was
built for — a client-rendered SPA that fetches its own data. This is a
server-rendered hypermedia app with typed views. The affordance is not "faster
navigation by intercepting links"; it is "make the next request already happen".
That is a request concern.

### Candidates for request-flavoured prefetch

| Mechanism | Trigger | CSP | Verdict |
|---|---|---|---|
| `link[rel=prefetch]` | page load | none needed | verified working: click served `fromPrefetchCache: true` |
| **Speculation Rules** (`prefetch`/`prerender`) | hover/mousedown (`eagerness`) | **inline script — needs the page nonce** | strongest; needs a CSP decision |
| hand-rolled `mouseenter` + `fetch()` | hover | none | rejected: ADR-000 (custom browser JS) |

Measured: `link[rel=prefetch]` appends a request for the document and the
following click is served from it. Speculation Rules was tried inline and
**blocked by our own CSP**:

```
Applying inline speculation rules violates … 'script-src 'nonce-…' 'self''.
Either the 'unsafe-inline' keyword, a hash, or a nonce is required.
```

A nonced `<script type="speculationrules">` is the sanctioned form. That is the
whole decision: one more nonce-bearing inline script in the head.

### The nonce-replay constraint

`htmlCacheControl` is `private, max-age=10`, and its comment explains why the
lifetime exists: so a prefetch is reusable by the click. That is sound for one
visitor, and it is the *document's* nonce.

Prefetch widens the window in which one response is reused, but not across
visitors: `private` means a shared cache never stores it, and this ADR keeps it
that way. If prefetch ever pushes us to `public`, the per-request nonce becomes a
shared secret and the nonce defence is hollow — that is the line not to cross, and
it is the reason a CDN-hosted document cache is not on the table.

## Decision

Record the four points above as the reason `Solid.Router` is rejected, and treat
prefetch as a head-level, server-generated concern:

- **Allowed now:** `link[rel=prefetch]` hints for static routes, emitted from
  `allRoutes` in `Head.purs`. No CSP change, verified to work. *(Not adopted:
  ADR-021 bans `rel="prefetch"` outright and `ContractSpec` asserts its absence,
  because a page-load hint for every route fights the hover-triggered mechanism
  that replaced it.)*
- **Preferred, pending one decision:** nonced Speculation Rules with
  `eagerness: "moderate"` (hover intent), scoped to same-language static routes.
  This needs the nonce plumbed into a second inline script and a ContractSpec
  assertion that the rules only ever name routes in `allRoutes`.
- **Rejected:** `Solid.Router` (reasons 1–4), and hand-rolled `fetch()` on
  `mouseenter` (ADR-000).

`docs/conventions/server.md` must drop the "hover prefetch" rationale for
`max-age=10` unless and until one of the two mechanisms above ships; as of this
ADR the code has the lifetime and not the prefetch, and the comment describes a
capability that does not exist. **Done in ADR-021**: the lifetime now exists to
let the Speculation Rules prefetch be reused by the click, and `server.md` says
that.

## Consequences

- Forward navigation stays a full round trip until either mechanism ships. That is
  a real cost — one document per click — and it is the correct trade for pages
  whose whole content is server-decided.
- Prefetching `allRoutes × allLangs` on every page would be twelve fetches for a
  four-route, three-language site. The mechanism must scope to the links actually
  on the page, or to `eagerness` intent, not enumerate the sitemap per visit.
- Adding an interactive route later does not change this: `renderToString` plus
  hydration produces a complete document either way. The moment a route needs
  client-fetched data, this ADR is the wrong one to cite and `Query`/`Start`
  becomes worth revisiting on its own merits — see ADR-022.
