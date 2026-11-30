# ADR-021: Navigation is a document request; the "SPA feel" is prefetch

**Status:** Accepted
**Date:** 2026-11-30
**Supersedes:** ADR-020 (which stays as the measurement record it was written to be)
**Resolves:** navigation-model #01, prefetch-mechanism #02, spa-feel-without-router #04

## Context

Every link here is a real `<a href>`, and a click is a full document request
followed by the browser replacing the document. ADR-017 settled that
deliberately: `@solidjs/router`'s path grammar would be a second route table
beside `Data.Route`, and its click interception is what turns documents into a
single-page application.

The requirement was not "use a router" — it was the *feel*: instant forward
navigation, prefetch on hover, no visible reload, and no view transitions. Those
requirements are compatible with document navigation, and one of them (`no
visible reload`) turns out to be a property of *when the request starts*, not of
who handles it.

This ADR decides the navigation model, the one prefetch mechanism, and what "SPA
feel" means without a router. It leaves nothing to decide.

### Vocabulary: this is an MPA, and that word is the honest one

Call it what it is. Pohjola is a **multi-page application**: every click requests
a new document, the browser tears down the old one, and the server owns state.
Nothing here is a single page.

"SPA feel" below is shorthand for a set of *perceptual* properties (instant
forward navigation, no visible blank, fast back) that people associate with SPAs.
It is not a claim about the architecture. Reusing the acronym invites exactly the
wrong inference — that some client runtime owns the page — so tickets and later
ADRs should say "MPA with prefetch warmth", and use "SPA feel" only when naming
the property being satisfied.

The distinguishing test is not speed; it is what a click destroys. Here, the
document and its entire `window` state are gone after navigation, which is the
definition of an MPA.

The one place the architecture could drift toward a real SPA is a hydrated island
that intercepts a link or swaps page content. That is rejected outright, not
deferred: an island may own its own presentation state (ADR-022), and it may not
own navigation.

## Decision

### 1. The navigation model is cross-document, same-origin

A click is a real navigation. There is no client router, no click interception, no
client-side route table, and no client-rendered fallback. The route table is
`Data.Route` and only `Data.Route`; the browser resolves the URL, the server
answers with a complete document, and `Web.hydrate` adopts it.

This is not a compromise forced by the missing package. It is the architecture:
the server owns state, every response is complete, and the client is handed a tree
to adopt. A router would reverse all three.

`App.Browser.Entry` is the whole client: it parses `location.pathname` through
`Data.Route.parseRoute` — the *same* total function the server uses, so the two
sides cannot disagree about what a URL means — and hydrates `<body>`. An unknown
path hydrates nothing, which is visible immediately instead of being a silent
client-side fallback.

### 2. The one prefetch mechanism is Speculation Rules, in the head

A single nonced `<script type="speculationrules">` in the document head:

```json
{"prefetch":[{"source":"document","where":{"href_matches":"/*"},"eagerness":"moderate"}]}
```

- `prefetch`, **not** `prerender`. Prerendering executes the page's script in a
  hidden tab. This app hydrates `<body>`; a prerender is a second hydration, a
  second signal graph, and a visible cost, for a page that is cheap to render.
  Prefetch fetches and caches the response without executing it: all of the
  benefit, none of the second runtime.
- `eagerness: "moderate"` — hover or pointer-down. `"eager"` fires on mere
  visibility, which for an always-visible nav is `rel=prefetch` with extra steps;
  `"conservative"` waits for pointer-down and keeps most of the latency.
- `where.href_matches: "/*"`, **not** an enumeration of `allRoutes × allLangs`.
  The sitemap's list is every route; the page's list is the links on the page. A
  pattern keeps the head O(1) as routes grow, and cross-document prefetch of the
  page being viewed is wasted bytes. `href_matches` can narrow later.

Owned by `App.Layout.Prefetch`, which exposes one interface —
`speculationRulesScript :: String -> JSX` — and one constant body. `App.Layout.Seo`
calls it once while assembling the head. **The link markup does not change**:
there is no `rel=prefetch`, no `data-prefetch`, and no per-link attribute. A
template never learns that prefetch exists.

### 3. "SPA feel" is prefetch warmth, and nothing replaces the transition

An MPA's weakness is the blank between click and paint. Prefetch removes the wait
without changing who owns the page:

- **The transition is not replaced.** The browser swaps the document. There is no
  fade, no `starting-style`, no view transition — the last was explicitly
  unwanted, and the first two are motion for its own sake.
- **The feel is the request already being in flight.** Measured on the running
  server under simulated 4G (150 ms RTT, 1.6 Mbps): click-to-load **goes from a
  full round trip to a prefetch-cache hit**. The click itself is unchanged; it
  just finds the response waiting. `fromPrefetchCache: true`.
- **Back navigation is a cache hit**, from `Cache-Control: private, max-age=10`.
  `private` is load-bearing and stays: see §4.

### 4. The nonce-replay boundary this must not cross

`htmlCacheControl` is `private, max-age=10`, because a prefetched response is only
reusable if it is still fresh when the click happens. `private` keeps a shared
cache from ever storing a nonce-bearing document.

If prefetch pressure ever pushes HTML to `public`, every visitor receives one
visitor's per-request CSP nonce and the nonce defence is structurally intact but
hollow. That is the line: prefetch may widen *one visitor's* reuse window; it must
never make a document shareable.

## Consequences

- **Forward navigation is fast on intent, and unchanged on impulse.** A click with
  no hover pays the full round trip. That is the honest cost of a document model,
  and `eagerness: "moderate"` already covers the common case — a visitor moves the
  pointer to a link before clicking it.
- **Prefetch is an optimisation, never a requirement.** With JavaScript off the
  rules are inert and links navigate exactly as before. `e2e/nojs.spec.js` and
  `e2e/prefetch.spec.js` both pin this.
- **Nothing in the shell fights the browser.** Focus, scroll, and `<title>` are
  the browser's on a document swap; `history.scrollRestoration` stays the
  browser's default, which is correct now that there is no client-rendered tree to
  restore into.
- **A dashboard's own interactivity is not precluded.** It navigates by the same
  model, and its client-side richness is a *data* concern (see ADR-022), not a
  routing one.
- **The prefetch block is pinned by a contract.** `ContractSpec` asserts
  `type="speculationrules"` is present and that no page carries `rel="prefetch"`
  or `data-prefetch`; `e2e/prefetch.spec.js` asserts the exact JSON and that the
  click reuses the response.

## Alternatives rejected

| Alternative | Why not |
| --- | --- |
| `@solidjs/router` | Not installed; intercepts clicks (reverses ADR-017); a second route grammar; its `preload` has no body here because documents arrive complete |
| `link[rel=prefetch]` per link | No trigger — fires on head parse, i.e. one fetch per route per visit; and it changes link markup, teaching every template a new concept |
| Hand-rolled `mouseenter` + `fetch()` | ADR-000: no custom browser JavaScript |
| Prerender (`prerender` speculation rule) | Executes the page's script in a hidden tab: a second hydration of a `Web.hydrate(<body>)` tree |
| View transitions | Explicitly unwanted |
| Ad-hoc dashboard-only client routing | Moot: the seam the dashboard needs is data, and it is decided separately |

## Evidence

- `e2e/prefetch.spec.js` — five tests: the nonced block exists in the shipped
  markup with the intended JSON; hover issues the request before any click; the
  click is served `fromPrefetchCache`; the navigation is a real document swap (a
  `window` property is destroyed); with JS off, links still navigate.
- `ContractSpec` — *prefetch lives in the head, never on a link*: no
  `rel="prefetch"`, no `data-prefetch`, no `prerender` in any static page.
- `e2e/navigation.spec.js` — every navigation logs `hydration-ok` and no
  `hydration failed` console entry, which is the server/client tree agreement this
  model depends on.
