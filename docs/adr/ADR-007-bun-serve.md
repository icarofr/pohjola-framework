# ADR-007: Bun.serve migration

**Status:** Accepted
**Date:** 2026-08

## ADR-017 amendment (2026-11-30) — what of this ADR still binds

`Bun.serve` is unchanged; two mechanisms described below are not:

| Below | Now |
|---|---|
| Buffered SSR with an optional streaming path | **Buffered only.** `Response.body` is a `String`, `streamResponseImpl` is deleted, and there is no fragment to interleave (see ADR-017, ADR-021) |
| `?_frag=1`, `x-alpine-request`, and the fragment `Vary` | **Gone.** Every response is a whole document, so there is no partial-vs-full branch to detect |
| `spaLink`'s `@mouseenter="fetch(…)"` hover prefetch | **One nonced Speculation Rules block** in the head (`App.Layout.Prefetch`, ADR-021); no link carries prefetch state |
| Experimental streaming as "opt-in" | Removed rather than disabled: the type no longer has the variant |

What still binds: the tamed `App.ServerBun` boundary, `routes: { dir }` static
serving, `Bun.file`/`ETag`, the `App.FetchBun` decision (native `fetch`, not
`Affjax.Node`), and `renderJsonLd` for JSON-LD. The prefetch-related history
below is kept because it is the record of why link-level prefetch failed; the
replacement is not another link-level mechanism, it is ADR-021's document-level
one.

## Context

The project originally decided to use the `node:http` API surface (implemented by Bun) to maintain portability and avoid the drift of maintaining two backend implementations. This decision was correct at the time: it provided a stable, well-understood interface while allowing us to run on Bun.

However, several factors changed:
1. **Bun 100% Commitment**: The project has committed fully to the Bun runtime, removing the need for Node.js portability.
2. **SSR response modes**: Buffered SSR is the response contract. *(Amended by ADR-017: `Bun.serve` still provides native `ReadableStream` support, but this tree no longer has a streaming response path — the variant was deleted, not left disabled.)*
3. **Prefetching & Caching**: The `Vary` header approach for fragments proved
   fragile; `?_frag=1` later replaced it. *(Amended by ADR-017: both are
   historical — there are no fragment responses any more.)*

   *Amended:* this originally also claimed `?_frag=1` "enables reliable browser-native prefetching". It does not, and cannot with the current `spaLink` design — see "Fragment prefetching (amended)" under Consequences.
4. **Elysia Patterns**: Study of Elysia.js revealed idiomatic Bun patterns (e.g., `server.reload()`, zero-copy static serving) that are inaccessible via `node:http`.

## Decision

Migrate the server boundary from `node:http` to `Bun.serve` via a single, tamed FFI module (`App.ServerBun.js` / `App.ServerBun.purs`).

### Key Implementation Details:
- **Tamed FFI**: All `Bun.serve` interactions are isolated in `App.ServerBun`. The FFI is thin (~100 lines), allowlisted in the Makefile, and documented.
- **SSR**: Every response is buffered — one complete document string, no streaming variant (ADR-017). The data layer uses Bun's native `fetch` (`App.FetchBun`) instead of `Affjax.Node` — `Affjax.Node`'s `node:http` compat layer hangs in forked fibers on Bun.
- **Fragment Detection**: A request is a fragment request when **either** `?_frag=1` is present **or** the `x-alpine-request` header is — `App.Main.isFragmentRequest` is a boolean OR. (Amended: this originally read "avoiding the `Vary` header bug". W6 added `Vary: x-alpine-request` to every HTML response including the streamed one, so fragment detection no longer avoids `Vary` — it complements it. `?_frag=1` still earns its place as a header-free way to request a fragment.)
- **Type-Safe Prefetching** (Amended 2026-09-14: `prefetchFor`/`renderPrefetch`
  removed. They fired a `<link rel="prefetch">` unconditionally at page load,
  fetching the full-page URL — a different, cache-incompatible shape from the
  hover-prefetch fetch below, which sends a transport header no `<link>` hint
  can carry. A visitor who hovered a link the current page had already
  link-prefetched paid for it twice. `App.Datastar.dsPrefetch` (mouseenter +
  touchstart, `src/App/Datastar.purs`) replaced both: it covers touch devices
  (touchstart fires before a tap's own navigation, the same lead-time role
  hover plays for a mouse) without a second, redundant mechanism.):
    - ~~`prefetchFor :: Route -> Array Route` provides a compile-time exhaustive list of routes to prefetch for any given page.~~
    - ~~`renderPrefetch` emits `<link rel="prefetch">` tags for these routes.~~
    - `spaLink` includes an `@mouseenter="fetch($el.href, …)"` attribute for aggressive hover-prefetching, sending the `x-alpine-request` header so the response is a fragment. (Amended: this originally documented `fetch(this.href)`. `$el` is Alpine's element reference and is correct inside attribute expressions; `this` is not reliable there. `test/ContractSpec.purs` asserts `$el.href` and explicitly asserts the absence of `this.href`, so the ADR as originally written described something the test suite forbids. Further amended 2026-09-09: Alpine itself was replaced by Datastar, see ADR-015 — `spaLink`/`$el`/`x-alpine-request` are all historical at this point, kept here as the original record.)
- **Structured Data**: `renderJsonLd` provides XSS-safe JSON-LD for data-backed routes to improve SEO and social sharing.
- **Zero-Copy Statics**: Use `Bun.file()` and the `routes: { dir }` configuration for kernel-level static file serving.
- **View Transitions**: ~~Enabled via a single CSS rule: `@view-transition { navigation: auto; }`.~~ (Corrected 2026-12-04: this was **never true**. The rule appears nowhere in `css/`, `static/` or `src/` at any point, in either the Datastar or the Solid era — the statement described an intention, and the Consequences section then reported it as a shipped gain. A working, flag-gated implementation now exists in `src/App/Layout/ViewTransition.purs`, off by default and enabled per deployment with `VIEW_TRANSITIONS=true`; see ADR-025.)

## Consequences

### Gains:
- **Performance**: Buffered SSR is the only mode. Speed comes from small documents, `Cache-Control`, and Speculation Rules prefetch (ADR-021) rather than incremental flushing. Static serving uses Bun's `routes: { dir }`.
- **UX**: Perceived instant page loads via hover-prefetching and View Transitions.
- **SEO**: Better structured data via JSON-LD.
- **Simplicity**: A cleaner boundary between PureScript and the Bun runtime.

### Losses:
- **Node Portability**: The app can no longer run on standard Node.js (already an accepted trade-off).

### Fragment prefetching (amended)

The Context section originally claimed `?_frag=1` "enables reliable
browser-native prefetching". That is not achievable with the current design.

`spaLink` navigation fetches the anchor's `href` **with the
`x-alpine-request` header** — never the `?_frag=1` URL. A prefetched
`?_frag=1` entry can therefore never be hit by a click. Making the click fetch
`?_frag=1` would push that query string into the history entry, because
`x-target.push` uses the href for both the fetch and the pushed state.

`renderPrefetch` correctly emits the full `routeUrl`, and the comment above it
identified this before the ADR was amended.

`?_frag=1` keeps its place for the reasons that do hold: header-free fragment
requests for `curl`, integration tests, non-header clients, and a fragment cache
key that does not depend on `Vary`.

**Measured, and it is not what the headers suggest.** No HTML response carries
a freshness directive or a validator, yet `<link rel="prefetch">` still
populates Chromium's prefetch cache, and the *hover* fetch is served from it.
The hover is therefore nearly free.

*(Amended 2026-09-14: `<link rel="prefetch">` itself is gone — see the
Type-Safe Prefetching amendment above. This whole section is Alpine-era
history at this point, kept as the original record rather than rewritten;
ADR-015 covers the Datastar-era cache identity that replaced `x-target`/
`?_frag=1`, and `App.Datastar.dsPrefetch`'s own doc comment covers what
replaced the `<link>` tag specifically.)*

What is not free is the click. Measured against a programmatic click that never
moves the pointer: a bare navigation is 1 request, hovering first makes it 2,
and a real hover-then-click makes it 3. The third is redundant — after the swap
re-renders the header, the new link sits under the stationary cursor,
`mouseenter` fires again, and it prefetches the route just navigated to.

The redundant third request is **fixed**: `App.Alpine.navLink` omits hover
prefetch when the link's target is the route already shown, and every nav-shaped
link (header nav, footer nav, logo) now uses it. Re-measured, a click costs one
request. The hover prefetch remains, and is served from the prefetch cache.

**Resolved (W6).** Successful full-page HTML responses carry
`Cache-Control: private, max-age=10`; AJAX fragments use the same conservative
browser-cache policy without carrying a nonce; error responses carry `no-store`.
`private` is required for full pages because each embeds a per-request CSP nonce
and a shared cache would replay one visitor's nonce to everyone else. The
`max-age` makes successful responses reusable by that visitor's browser, so the
click is served from cache rather than the network. Errors are excluded because
a transient 5xx must never be answered from cache on retry.

That policy was arrived at by measurement, not reasoning: `private` alone made
things worse (explicit but never fresh, nothing to revalidate against, so
nothing reused). `e2e/prefetch-cache.spec.js` pins the behaviour so it cannot
change silently.

### Risks:
- **FFI Surface**: New security-critical code in the FFI layer. Mitigated by keeping the FFI minimal and subject to the `make gate` allowlist.
- **Streaming Errors**: Once the shell is streamed (200 OK), the status code cannot be changed if a downstream data fetch fails. Mitigated by rendering a fragment-shaped error into the stream body: `App.Features.Posts.Page.renderListContent` returns the feature's error view (`renderPostsError`) for non-2xx, decode failure, and network error alike, injected between the shell halves.

  *Amended:* this originally named a function `renderErrorFragment`, which has never existed in the repository. The behaviour it describes is real and works; only the name was wrong. Anyone reading the original text would reasonably conclude the mitigation was missing and build a duplicate.

  **Now applied on every path.** `App.Main.handleFragment` answers a failed Alpine AJAX fragment request with `renderErrorFragment` (W1, `df7c1040`), and the route-miss 404 does the same when a fragment is requested — that path runs before any `Route` exists, so W1 did not originally reach it. A fragment request is never answered with a full document.
- **API Stability**: `Bun.serve` is more volatile than `node:http`. Mitigated by the thin FFI wrapper.

## Elysia Lessons Adopted
- **No `error` option**: Avoided the `error` callback in `Bun.serve` to keep error handling within the PureScript `Either` flow.
- **`idleTimeout`**: Adopted from Elysia defaults for connection safety.
- **Stream Handling**: Avoided `server.timeout(req, 0)` for streams. The `ReadableStream` is streamed via `ReadableStream` with an `async start(controller)` callback; `controller.close()` is guaranteed via `try/finally` even on enqueue failure. The data layer uses Bun's native `fetch` (`App.FetchBun`) — `Affjax.Node`'s `node:http` compat layer hangs in forked fibers on Bun.
