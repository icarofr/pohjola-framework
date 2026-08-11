# Challenge ledger

## Scope

This ledger describes the code at HEAD `3b9f3714`. It records verified fixes and
remaining implementation or documentation work. It does not propose a runtime
migration or a change of language.

## Verified improvements / resolved findings

- **Alpine expression boundary:** `App.Alpine.Expr` is abstract and `Flag` is a
  closed sum; generated flag identifiers cannot be supplied as arbitrary
  strings (`src/App/Alpine.purs:92-150`). The corresponding Guarantee 12a path
  is now compiler-checked (`docs/GUARANTEES.md:25-27`).
- **Route-typed buttons:** `buttonLink` accepts `Route` and delegates to
  `spaLink`; external links have a separate constructor
  (`src/App/Ui/Button.purs:30-59`).
- **Fragment error shape:** fragment failures use `failureFragment` and
  `renderErrorFragment`, preserving the fragment contract and status
  (`src/App/Main.purs:144-152,184-190`).
- **Streaming cache variation:** streamed HTML now carries
  `Vary: x-alpine-request` (`src/App/Server.purs:222-237`).
- **Measured private cache policy:** nonce-bearing HTML responses use
  `Cache-Control: private, max-age=10`, including streamed and error responses
  (`src/App/Server.purs:125-146,151-168`; `e2e/prefetch-cache.spec.js:21-53`).
- **Self-prefetch fix:** `navLink` omits hover prefetch when its target is the
  current route (`src/App/Alpine.purs:256-274`; `e2e/prefetch-cache.spec.js:132-145`).
- **Request context and failure-path consolidation:** request-scoped data is
  carried by `RequestCtx`, and full-page/fragment failures share logging and
  typed status mapping without sharing the response shape
  (`src/App/Main.purs:102-152`).

## Open findings

### High

#### Status query bypasses PostList/PostDetail cache-hit semantics

`statusFor` is applied on a PostDetail render miss but not its cache hit
(`src/App/Main.purs:166-176`). PostList is streamed without consulting the
status query (`src/App/Main.purs:163-165,221-228`). A request carrying a form
status can therefore receive cached/streamed output without the per-request
status treatment used by the normal render path. Define and test status
precedence for both data-backed routes before treating their cache behavior as
equivalent to uncached rendering.

### Medium

#### Full error responses lack `Vary`

`failurePage` and route-miss errors pass no variation header
(`src/App/Main.purs:139-142`; `src/App/Main.purs:79-81`). The same URL can be
requested as a document or fragment, so an error response can be stored or
reused under the wrong response shape. `failureFragment` is corrected, but the
full-error paths remain inconsistent.

#### RoutePolicy/Navigation removal left serving policy non-exhaustive

There is no current `RoutePolicy` or `Navigation` module, while route serving
uses a special `PostList`/`PostDetail` branch and a wildcard fallback
(`src/App/Main.purs:159-177`). `staticRoutes` is separately enumerated
(`src/Data/Route.purs:129-130`). Adding a route can therefore compile while
silently inheriting the fallback serving behavior rather than forcing an
explicit policy decision.

#### W6 click-cache assertion is weak

The e2e test requires at least one cached response, but does not prove that the
click itself was served from cache or identify it by URL/request phase
(`e2e/prefetch-cache.spec.js:65-129`). A cached hover request could satisfy the
assertion while the click still hits the network. Tighten the assertion around
the post-click request and its cache source.

#### Documentation drift

The implementation supports both the `x-alpine-request` header and `?_frag=1`
as independent fragment signals (`src/App/Main.purs:230-234`), while comments
and ADR-007 describe the relationship and prefetch URL inconsistently
(`src/App/Alpine.purs:80-87`; `docs/adr/ADR-007-bun-serve.md:13,23`).
`RECONCILIATION.md:D5-D6` records the discrepancy but is explicitly
unimplemented (`RECONCILIATION.md:13-15`). Documentation must describe the
actual prefetch and cache contract.

#### Alpine guarantee is broader than enforcement

Guarantee 12a covers the closed `Expr`/`Flag` constructors, but the wider
Alpine guarantee still allows other generated expression strings such as the
fixed `prefetchExpr` vocabulary (`src/App/Alpine.purs:154-172`). The compiler
does not prove that every generated JavaScript expression is semantically safe;
the guarantee should be narrowed to the enforced constructor boundary or
expanded with concrete checks (`docs/GUARANTEES.md:25-27,39-43`).

### Low

#### FFI boundary decoding gap

The Bun callback receives an untyped `JsRequest` and its fields are copied into
the typed request after only local string parsing
(`src/App/ServerBun.js:13-34`; `src/App/Server.purs:275-300,325-355`). The
boundary does not decode/validate the complete foreign object before use. This
leaves wrong-but-shaped JavaScript data outside the claimed guarantee, as
acknowledged by `docs/GUARANTEES.md:39-43`; either add boundary validation or
state the narrower contract in the ADR-003 guidance.

## Working-tree artifact status

The current tracked branch has untracked generated paths under
`research/next.js` and `research/yesod` in the working tree. They are not part
of this documentation change and must not be cleaned, staged, or edited here.

## Validation evidence

- `git diff --check`: passed.
- `make gate`: passed.
- `make test`: passed; 182/182 tests passed.
- Build emitted one unused `spaLink` import warning.
- E2E was not run.

This file intentionally separates resolved findings from unresolved challenges;
the latter remain actionable despite the passing validation checks.
