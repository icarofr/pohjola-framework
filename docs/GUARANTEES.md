# Guarantees

**The claim: if it compiles and CI is green, production doesn't crash.**

Not "no runtime errors" in the absolute — this stack contains effects, FFI
boundaries, and a JavaScript runtime. The claim is scoped, and every clause is
enforced by a check you can run. If a guarantee below ever breaks, a named
check fails loudly — on every push, in CI.

## The guarantee table

| # | Guarantee | Enforced by | Verify with |
|---|-----------|-------------|-------------|
| 1 | No partial functions — `fromJust`, `Data.Maybe.Unsafe`, `Data.Array.Unsafe`, `Data.String.CodePoint.Unsafe` cannot appear in `src/` | `Policy.Contract` → `make gate` | `make gate` |
| 2 | No `unsafeCoerce` / `unsafePerformEffect` / `unsafePartial` | `Policy.Contract` → `make gate` | `make gate` |
| 3 | No unapproved FFI — `foreign import` in `src/` fails the build unless the module is allowlisted (default: none) | `Policy.Contract` (`ffiAllowlist`) → `make gate` | `make gate` |
| 4 | No general-purpose unescaped HTML constructor — escaping happens once, at Solid's value boundary, and `innerHTML` is banned in `src/` so that boundary cannot be punctured from a template. Script and JSON-LD contexts are explicit, in `App.Layout.Head` only | `Policy.Contract` (`bannedSubstrings`) + `scriptAllowlist` → `make gate` | `make gate` |
| 5 | Every handler failure is a typed value — `Aff (Either AppError a)` at every boundary | Compiler (types) + convention | `spago build` |
| 6 | Exhaustive pattern matching — adding a route, i18n key, or error variant breaks the build until every site is updated | Compiler | `spago build` |
| 7 | Dictionary completeness — every language in `allLangs` shares one record type; a missing key in any language is a compile error | Compiler | `spago build` |
| 8 | Runtime exceptions (socket errors, JS failures) are contained at one boundary, logged, and answered with a 500 — never a process crash | `attempt` in `App.Server` + `makeFetch` try/catch in `App.ServerBun` | `make test` |
| 9 | No hung requests — `idleTimeout: 30` closes connections with unresolved handler Promises, and `makeFetch` catches synchronous throws in the callback bridge so a broken handler answers instead of stalling | `idleTimeout` + `makeFetch` guard in `App.ServerBun` | runtime-verified at introduction; exercised under Venom/Playwright |
| 10 | Security headers on every response, including errors and redirects | ContractSpec security-header suite (every `Response` constructor, including `forbidden`) | `make test` |
| 11 | CSP is the pinned nonce-based policy — `default-src 'self'; script-src 'nonce-<random>' 'self'`, with no `unsafe-eval`, no `strict-dynamic`, and no `unsafe-inline`. Widening it fails a test that demands a justification | ContractSpec (`cspWithNonce` exact-string assertion + `securityHeaders` carries no CSP) | `make test` |
| 12 | The document shape hydration depends on can't silently break — every rendered page carries `id="content"`, `data-page-title`, the template markers, exactly one `<body>` child, and the bootstrap script in the `<head>`. Prefetch lives in the `<head>` as one nonced Speculation Rules block and never on a link: no page may contain `rel="prefetch"` or `data-prefetch` | ContractSpec (rendered document assertions + prefetch shape) | `make test` |
| 12a | No unescaped-HTML constructor — `innerHTML` is banned in `src/`, so `purs-solid`'s one unescaped prop cannot be reached from a template. This is what re-anchors ADR-001's property now that every template renders a typed `JSX` tree (ADR-017) | `Policy.Contract` (`bannedSubstrings`) → `make gate` | `make gate` |
| 12b | The untyped surface is a short, named list — `Solid.DOM.element` takes any tag and any attribute record, so it is the only way to reach props no typed element exposes. It is allowlisted to three modules (`App.Layout.Attrs`, `App.Layout.Head`, `App.Browser.BodyFace`); a fourth module using it fails the gate | `Policy.Contract` (`untypedElementAllowlist`) → `make gate` | `make gate` |
| 13 | Honeypot semantics — a filled honeypot ALWAYS means silent success (303 `status=success`) **after passing the rate gate** (429 if rate‑limited), for every possible input | Property tests (quickcheck) | `make test` |
| 14 | Form decoding is total — every possible input decodes to a value, never throws | Property tests (quickcheck) | `make test` |
| 15 | Route round-trips — `parseRoute (routeUrl r) == r` for every route × language | Test suite (all pairs) | `make test` |
| 15b | Every route is in `allRoutes` — the list is derived from `BoundedEnum Route` via `Generic`, not hand-written, so a sitemap or static export cannot silently omit a constructor | `Data.Route.allRoutes` + cardinality test | `spago build` (an unenumerable sum fails to derive) + `make test` |
| 16 | Rendered HTML never contains unescaped `<`/`>` from `text` | Property tests (quickcheck) | `make test` |
| 16b | Server and browser render the same tree — `App.Page.renderRoute` is shared by both, and every navigation hydrates without a `hydration failed` console entry | `e2e/navigation.spec.js` (`hydration-ok`) + ContractSpec document shape | `make test/e2e`, `make test` |
| 17 | No external scripts — rendered pages never reference `src="http…"` | ContractSpec (static routes) | `make test` |
| 18 | Every page flows through the layout shell — no hand-rolled HTML documents | ContractSpec | `make test` |
| 19 | All of the above runs on every push | GitHub Actions (build+gate, unit, Venom, Playwright) | `.github/workflows/ci.yml` |
| 20 | Mutating POST is origin-gated — `Sec-Fetch-Site: same-origin` primary, `Origin` matching `BASE_URL` secondary (`App.Server.sameOriginOk`). A body-reading `Main` without `sameOriginOk` fails `make gate`. This tree's POST handler is currently `notFound` | Compiler (call site) + `Policy.Contract` gate + ServerSpec | `make gate`, `make test` |

## Named exemptions and scan limits

Honesty about what the checks actually catch:

- **Tag names are `String`** — `Solid.DOM.element :: String -> …`. The typed
  elements (`H.div`, `H.script`, …) spell the tag in the kernel, so a feature
  view cannot choose one; `element` is the untyped hole, and the gate scans for
  the literal `element "script"` plus any `element "…"` outside the three
  allowlisted modules. Feature views are additionally scanned for `el (` — the
  retired builder's non-literal call shape — which costs nothing now and fails
  loudly if a concatenated-tag path is reintroduced. Closing `Tag` as a sum
  type is deferred (YAGNI): a kernel module can still evade with
  `element ("scr" <> "ipt")`.
- **`Solid.DOM.element` is untyped** — it accepts any tag name and any attribute
  name unchecked, so `innerHTML`-shaped props would be reachable through it
  except that the *substring* is banned in `src/`, which covers it. The ban is
  textual: a name built at runtime would evade it, and `untypedElementAllowlist`
  is a list of modules rather than a proof about their contents. The mitigation
  is scope, not syntax — three modules, each with a stated reason.
- **Hydration keys are positional** — Solid allocates them from a per-owner
  counter, so the server's string and the client's tree must be the *same*
  subtree from the same root. `App.Layout.Document`'s header explains the
  mechanism; the failure mode is a mismatch that renders rather than throws,
  which is why `e2e/navigation.spec.js` asserts the console.
- **`App.Bun` API growth** — adding a new Bun primitive to the existing
  `App.Bun` module does **not** need a new `ffiAllowlist` entry (the module is
  already listed). It still needs a decode-at-boundary story and an ADR. A *new*
  runtime boundary module would need a new allowlist path and ADR.
- **FFI entries are added with a caller, removed with one** — the list is
  `App.Ui.Sdk` (the ui-sdk seam), `App.Layout.Shell` (the one-task scheduler),
  and the four Bun adapters. `App.Layout.Attrs` is **no longer** an FFI module:
  ADR-024 deleted the `<details>` reader along with the disclosure it served, so
  `Attrs` is pure and its `untypedElementAllowlist` entry stands on the
  SVG/attribute shapes alone. An entry without a caller is a claim the tree does
  not support.

- **Interactive behavior comes from `App.Ui.Sdk`, never from hand-written DOM.**
  This reverses ADR-023, and `make gate` enforces it: the scanner rejects
  `drawer-toggle`, ` drawer-button`, `closeDropdownElement`, `elementOpen` and
  `detailsOpen` anywhere in the chrome. Each of those is a shape this tree used
  to contain, and each was wrong in a way review does not catch — a `toggle`
  event queued a task behind the signal it mirrors, an `sr-only` node absorbing
  focus after a label activation.

  The no-JS objection that ADR-023 raised is real and is answered rather than
  ignored: a ui-sdk `Menu` omits its panel from the server's markup while
  closed, so the language destinations are **also** rendered as plain anchors
  inside a `<noscript>` list, from the same `languageEntries`. `e2e/nojs.spec.js`
  asserts they are in the served markup. That `<noscript>` is a sibling of the
  `hidden md:flex` wrapper — as a child it inherited `hidden` and disappeared on
  every phone without JavaScript, which is the reader it exists for.

## FFI marshalling: a named exemption to clause 3

Clause 3 requires decoding at the boundary. `toPsRequest` in
`App/ServerBun.js` does not decode request headers or cookies — it marshals
them structurally:

```js
headers: Object.fromEntries(req.headers)
cookies: Object.fromEntries(new Bun.CookieMap(req))
```

This is a deliberate exemption, not an oversight. Both sources are specified to
yield string→string pairs (the `Headers` iterator by the Fetch standard,
`Bun.CookieMap` by Bun's cookie API), so a decoder would restate the runtime's
own guarantee and reject nothing. Missing keys are already handled: every read
goes through `Map.lookup`, which returns `Maybe`.

**Scope: the whole `JsRequest` record, not just those two fields.** `method`,
`url`, `path`, `query`, `ip` and `body` are marshalled on the same terms — every
one is a primitive produced by `Bun.serve` and none is decoded. Naming only
headers and cookies would understate the trust actually placed in the runtime,
in the direction that flatters the claim. The exemption is: *primitives and
primitive maps produced by `Bun.serve` itself are trusted; everything else
decodes.*

The exemption covers **primitive maps of known shape, nothing else.** Anything
carrying structure or coming from a third party still decodes: upstream JSON
through Argonaut in `App.Data.Fetch`, form bodies through `App.Form`, DB rows
through `App.Data.SQL`. A future FFI addition does not inherit this exemption by
resembling it — it either decodes, or it argues its own case here.

(This section was written once, removed by the revert of `8f411a4e`, and
re-landed. The gap it documents was never closed in the meantime.)

## What the claim does NOT cover

Honesty is what makes the claim worth anything:

- **Logic bugs** — the type system proves shape, not intent. A function can
  return the wrong value of the right type.
- **FFI boundary content** — JS returning *wrong data of the right shape*
  passes decoding and fails the business. Boundary decoders catch malformed
  data, not wrong data.
- **Infrastructure** — OOM, disk full, kernel. No application-level guarantee
  covers these.
- **The runtime itself** — we run on `Bun.serve` via a tamed FFI boundary
  (`App.ServerBun`). Its semantics are upstream's; the integration and e2e
  layers exercise the server under Bun on every push.

## Architectural boundaries

What the tree is, stated so it can be contradicted:

- **PureScript owns server-authoritative rendering.** The server renders the
  document from `App.Page.renderRoute`; the browser hydrates that same tree and
  owns presentation state only (drawer open, theme, disclosure). Pohjola does
  not promise a SPA, link interception, or a browser-island runtime — ADR-010 is
  withdrawn and ADR-021 fixes the navigation model as a document request.
- **SSR is buffered.** Every response is a complete document; there is no
  streaming shell and no fragment response to request.
- **Navigation is a document request, warmed eagerly.** The only navigation
  acceleration is one nonced `<script type="speculationrules">` in the head
  (ADR-021). Nothing intercepts a click, so a blocked or unsupported browser
  degrades to an ordinary link.
- **SQL pool lifecycle is still specified, not enforced.** `App.Data.SQL` and
  `App.Migration` are implemented; ADR-009 Phase 3B's single
  application-lifetime handle — created after synchronous migrations, closed on
  shutdown — is the remaining gap. Until that source work lands it must not be
  reported as a runtime-enforced guarantee.

## Sessions (App.Auth) — implemented; CSRF is origin-gated

`App.Auth` (2026-09-08) implements ADR-002's fixed interface using Lucia's
session pattern in full (ADR-002's Amendment; full reference at
`docs/conventions/auth-lucia-arctic.md`): `__Host-ps_session` carries an
`id.secret` token where only the secret's SHA-256 hash is stored, and a
**sliding 10-day renewal** window — not the originally-specified fixed
24-hour expiry, which the Amendment supersedes. This is server-side
validity only — the cookie's own `Max-Age` does not currently slide (see
the pattern doc's "Known limitation" section); nothing re-issues
`Set-Cookie` on renewal yet. `createSession`,
`requireAuth`, and `destroySession` are real, tested (the pure
cookie/token/decision logic — `checkSession`, cookie parsing/formatting —
has direct unit coverage in `test/AuthSpec.purs`; the SQL-backed integration
itself is not verified against a live database by CI or in this repo's own
development environment).

**This module owns session lifecycle only.** It does not define a users
table, registration, or login-form handling — a caller obtains a `UserId`
however the application does (password check, OAuth) and passes it to
`createSession`. No login UI exists yet.

**Who a user *is* — `App.Users`, also implemented 2026-09-08.** Password
registration/login (`createUser`, `verifyUserPassword` — Argon2id tuned to
Lucia's stated minimum: `memoryCost: 16384` KiB, `timeCost: 3`) and OAuth
account linking (`linkOAuthAccount`, `findUserByOAuthAccount` — Arctic's
callback seam). Same SQL-integration test limitation as `App.Auth`; the pure
row-decode logic is unit-tested. No HTTP route calls any of this yet — see
`docs/conventions/auth-lucia-arctic.md`.

**CSRF (ADR-005) is implemented as `App.Server.sameOriginOk`, not a formality.** ADR-005
was amended (2026-09-09) to Lucia's actual header-based hierarchy —
`Sec-Fetch-Site` primary, `Origin` secondary, an anti-CSRF token demoted
to an explicit legacy-browser fallback, not a requirement. The engine
function is in place. This tree answers every POST with `notFound` and
reads no body; the gate fails a future body-reading `Main` that omits
`sameOriginOk`. Do not wire `App.Auth.requireAuth` into a mutating route
without going through that function.

## Keeping it true

- Every future FFI module: decode at the boundary, allowlist entry, ADR.
  One undecoded boundary voids clause 3. Growing `App.Bun` itself needs decode
  + ADR, not a new allowlist path, unless it is a new runtime boundary.
- Every new convention: promoted to compiler, gate, or ContractSpec — or
  accepted as taste. Prose without enforcement gets deleted.
