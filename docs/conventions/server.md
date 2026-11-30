# Server — App.Server invariants

`src/App/Server.purs` — a thin, auditable wrapper over `Bun.serve`. Every
invariant here is enforced by gate, ContractSpec, or Venom.

## Request handling

- **Body cap** 64KB via Bun's `maxRequestBodySize` — requests exceeding the
  cap are rejected by the runtime before the handler sees them.
- **`attempt`+500 containment** — a handler exception is logged and answered
  with `internalError`. JS-side throws in the FFI are caught in `makeFetch`
  and answered with a 500 carrying security headers.
- **No hung requests** — `idleTimeout: 30` closes idle connections. The FFI's
  `makeFetch` guards against handler throws that would leave the Promise
  unresolved.
- **HEAD body-strip** — HEAD routes share GET handlers; the response body is
  not read (Bun handles HEAD semantics).

## Static files

Production and `make run`: Bun's `routes: { dir }` in `App.ServerBun.js` serves
`/assets/*`, `/css/*`, `/images/*`, and `/favicon.svg` from `staticRoot`.
`make dev` sets `POHJOLA_DEV=1` and serves those same paths from `fetch` with
`Cache-Control: no-store` (Bun directory routes do not currently emit Cache-Control,
so a long-cache header on the route object would not stop the browser keeping a
stale stylesheet). It also holds `GET /dev/live-reload` as an SSE stream so CSS
and enhancement-asset saves reload the browser without a PureScript rebuild. The
`STATIC_ROOT` env var flows from `Config` → `serve` → `serveImpl` → Bun routes.
Route path safety is verified via `isUnsafePath` (exact `..` / `\` segments
rejected).

## Security headers

All Response constructors carry security headers, asserted by ContractSpec.
`script-src` is **nonce-based and closed**: `'nonce-<random>' 'self'`. There is
no `'unsafe-eval'`, no `'strict-dynamic'`, and no `'unsafe-inline'` in
`script-src` — the inline head scripts (the pre-paint theme script, the `_$HY`
hydration bootstrap, the Speculation Rules block, `DevLiveReload` only under
`DocumentChrome`) each carry a per-request nonce instead. `style-src` does still
allow `'unsafe-inline'`; that is a separate, narrower decision.

`'unsafe-eval'` is gone because nothing evaluates a string as code anymore: the
client is a compiled PureScript bundle, not a data-attribute interpreter
(ADR-017). ContractSpec pins the exact CSP string, and `ServerBun.js`'s
500-fallback CSP is pinned too — widening either fails a test that demands
justification.

There are **two** HTML cache policies, not one. An earlier version of this
section claimed a single policy covering every nonce-bearing response, which
stopped being true once errors split off — and error pages are nonce-bearing
HTML, so the claim was false in exactly the case it was broadest about.

| Responses | Policy | Constructor |
|---|---|---|
| Successful full documents | `private, max-age=10` | `okWith`, `ok` (`htmlCacheControl`) |
| Errors (4xx/5xx) | `no-store` | `htmlErrorResponse`, `notFound`, `methodNotAllowed`, `internalError`, `tooManyRequests` (`errorCacheControl`) |
| Redirects | `RedirectKind` derives `public, max-age=3600` for 301/308 and `no-store` for 302/303/307 | `redirect`, `redirectVary` |
| robots.txt | `no-store` | `okTextRobots` in `App.Server`, routed by `App.Main` |
| sitemap.xml | `public, max-age=86400` | `okTextPublic` in `App.Server`, routed by `App.Main` |
| healthz | none — no nonce, genuinely public | `okText` |
| Static files (Bun.serve routes + `Bun.file`) | `public, max-age=31536000, immutable` plus `CDN-Cache-Control` and `Cloudflare-CDN-Cache-Control` with the same value | `App.ServerBun.js` |
| Static files (`fileResponse`, tests) | same three headers | `fileResponse` |

The `RedirectKind` type enforces the status/policy pairing. For 301/308,
callers must still supply a request-independent location; that semantic property
is not representable by an arbitrary `String`.

`private` on full documents because each embeds a per-request CSP nonce and a
shared cache would replay one visitor's nonce to everyone else; `max-age`
because without a freshness lifetime the response is never reusable, so a
revisited document — or the hover-prefetched one the click is about to ask for —
costs a full round trip every time. Both halves are pinned by the response
contracts and `e2e/prefetch-cache.spec.js`.

Ten seconds is a **reuse window**, not a staleness budget: it is long enough for
a pointer to travel from a link to a click (ADR-021's
`eagerness: "moderate"` prefetch) and short enough that a visitor who comes back
a minute later gets a fresh document. It is not hx-boost's
`historyCacheSize` — a count of sessionStorage snapshots with no TTL — and there
is no reason to retune one to match the other.

There is exactly **one** HTML representation per route now. The old split
(full documents with a nonce, `#content`-only fragments without one, and a
`Vary: datastar-request` header to keep caches from confusing them) went with
the transport in ADR-017. A fragment response is no longer representable, so a
cache cannot be handed one by mistake.

The policy header is emitted **last** in `okWith` too. It previously came first
and was overridable by a caller-supplied `Cache-Control`, which was the same
defect fixed for the error and redirect constructors and left behind on the
success path.

`no-store` on errors because a transient 5xx must never answer a retry from
cache. Redirects require an explicit choice at the call site, so a future
permanently-cacheable 301 cannot silently inherit the transient policy.

The policy header is emitted **last** in every constructor: the Bun bridge
applies headers with `Headers.set` in iteration order, so a caller-supplied
`Cache-Control` in `extraHeaders` cannot replace it.

## Responses: documents only

Every response body is a complete document: `Response.body` is a `String`, so
there is no stream variant to reach for and no fragment to ask a handler for.
A route that needs to be fast is fast because the document is small, and
`Cache-Control` plus prefetch (ADR-021) do the rest.

The one `ReadableStream` left in the tree is the dev-only live-reload channel
(`GET /dev/live-reload`, in `App.ServerBun.js`), which is a held connection by
nature rather than a progressive body. It is the reason `idleTimeout` and the
stream teardown in that file still exist; a page body never takes that path,
which is why the guarantee is about the dev channel and the handler bridge
rather than about "streamed responses".

A rendered **document** carries no validator: `Cache-Control` plus prefetch
already covers the reuse a visitor actually makes, and a strong `ETag` would
mean hashing bytes the server is about to stop holding. Static files are the
other case — `Bun.file` in `App.ServerBun.js` emits a weak `ETag` and
`Last-Modified` beside the year-long `immutable` policy, which is where a
`304` is worth having. `App.Server.notModified` exists for that path and is
tested for its security headers; no rendered page reaches it.

Navigation is a document request, so the request-side story is short:

- `GET` for a route renders through `App.Page.pageRenderer` and answers
  `okWith` with `htmlCacheControl`.
- `HEAD` shares the `GET` handler; Bun strips the body.
- An unknown path is `notFound` — a real 404 status with a real 404 document,
  never a client-side fallback.
- `POST` is `notFound` today. When a mutating route arrives it must be
  origin-gated (`sameOriginOk` from `App.Server`, ADR-005) before it reads a
  body; `make gate` fails a `Main` that reads a body and omits the gate.

There is no request header that changes a response's *shape* anymore. The one
remaining content-negotiation header is the language redirect's `Vary` (via
`redirectVary`); it is about which language a visitor is sent to, not about
swapping an HTML document for a patch.

The data layer uses Bun's native `fetch` (`App.FetchBun`) — `Affjax.Node`'s
`node:http` compat layer hangs in forked fibers on Bun.

## Error pages

`renderErrorPage` (in `App.Layout.Page`) — branded 404/500 with full layout,
not plain text. `htmlErrorResponse` — HTML error response with a bounded
4xx/5xx status and `no-store` policy.

## Logging

`App.Logger` provides `logErr`, `logWarn`, `logInfo` writing JSON lines to
stdout with fields `{ts, level, msg, ...}`. Errors use `error`, degradations
`warn`, startup `info`. Logs are best-effort on EPIPE — they never crash the
process.

## Runtime

Production and CI run **Bun** (committed 100%). The server is implemented
using `Bun.serve` via a tamed FFI boundary (`App.ServerBun`), as recorded in
ADR-007.

## Graceful shutdown

`SIGTERM` (docker stop) and `SIGINT` (Ctrl-C) trigger a graceful drain in
`App.ServerBun.js`:

1. `server.stop()` (graceful) closes the listener — no new connections.
2. In-flight requests finish; idle keep-alive connections close immediately.
3. The Promise from `server.stop()` resolves when `pendingRequests === 0`.
4. A 30s backstop calls `server.stop(true)` (force) if a request hangs.
5. A second signal force-exits immediately.

Verified from Bun source (`src/runtime/server/mod.rs:1674-1683`): a graceful
stop with work in flight keeps the event-loop ref until the drain completes.

**Docker**: the `Dockerfile` uses `ENTRYPOINT ["bun", "/app/server.js"]` — Bun
is PID 1 and receives signals directly. No `--init` wrapper needed.
