# ADR-000: No custom browser JavaScript — Alpine.js only, pinned and self-hosted

**Status:** Accepted — amended by `ADR-015` (2026-09-09): the seam module is now `App.Datastar`, not `App.Alpine` (Alpine deleted from the tree), and the CSP threat-model closure below is narrower for Datastar's constructors than it was for Alpine's `Expr`/`Flag`. See ADR-015's "ADR-000 amendment" section before reading the vector analysis below as a description of the current codebase.
**Date:** 2026-08

## ADR-017 amendment (2026-11-30) — what this ADR says today

The decision below was written against Alpine, then re-pointed at Datastar by
ADR-015. ADR-017 retired that seam, so three of its five clauses now need
translating before they can be read as current:

| Clause | Then (2026-08) | Now (ADR-017) |
|---|---|---|
| Browser JS | two pinned Alpine assets checked against `static/assets/SHA256SUMS` | **one** first-party script, built from `scripts/client.js` + `src/App/Browser/*` by `make client`. It is emitted content-hashed (`client-<hash>.js`) with `client-manifest.json` naming it, because a hashed asset can be served `immutable`; built, not vendored, so it is gitignored and `make assets-check` asserts only the entry and its manifest exist |
| Inline `<script>` | three `HeadScript`s | `App.Layout.Head` is the **only** module allowed to construct a script element (`Policy.scriptAllowlist`); everything else fails `no script elements outside allowlist` |
| Interactivity | Alpine attributes in the `Html` ADT | typed `Solid.Signal` writes in the one component tree (`App.Layout.Shell`), or a platform mechanism (a checkbox, `<details>`, Invoker Commands); no attribute-embedded JavaScript, and no `onclick` strings |
| CSP | `'unsafe-eval'` + `'strict-dynamic'` accepted | `script-src 'nonce-<random>' 'self'` — neither directive appears in `src/` at all |

The invariant this ADR actually argues for is unchanged and is now stricter:
**there is no place in the tree where a template author or a feature module can
introduce JavaScript.** The asset is first-party and compiled from PureScript;
the script element is emitted in one allowlisted module; the policy leaves the
browser no evaluator to reach for.

## Context

The app is an SSR MPA. Interactivity (nav swaps, dark mode, mobile menu)
needs client-side behaviour, but a JS build pipeline and ad-hoc scripts erode
the "compiler is the contract" guarantee: anything written in raw JS is
invisible to the PureScript type system and to the gate.

## Decision

1. **Browser JS: banned.** No `<script src>` beyond the two pinned,
   self-hosted Alpine assets (integrity-verified via
   `static/assets/SHA256SUMS`). No inline `<script>` beyond the three
   `HeadScript`s (DarkModeInit, TitleSync, DevLiveReload). All interactivity is
   expressed as Alpine attributes in the Html ADT.
2. **Server JS app-logic: banned.** All server logic is PureScript.
3. **Server JS via FFI: allowed** — but only through the taming recipe
   (ADR-003 / `docs/ffi-taming-guide.md`): allowlisted, decoded at the
   boundary, ADR'd per library. The FFI is a thin binding to a library,
   never app logic.

## Consequences

- CSP `script-src 'nonce-<random>' 'self' 'unsafe-eval' 'strict-dynamic'` is
  pinned by ContractSpec; widening it fails a test that demands justification.
  (Originally `script-src 'self' 'unsafe-inline' 'unsafe-eval'` — `unsafe-inline`
  was dropped in favour of per-request nonces; see the addendum below for the
  reasoning.)
- ContractSpec asserts rendered pages never reference external `src="http…"`.
- The gate bans `foreign import` outside `ffiAllowlist` in `Policy.Contract`.
- If a behaviour can't be expressed in Alpine attributes, it moves to the
  server — it does not become a script tag.

## Addendum: CSP threat model and nonce-based tightening (2026-08)

### Threat model

The primary XSS defense is **upstream**, not CSP:

1. The `Html` ADT escapes all text via `Bun.escapeHTML` (SIMD, 5 metacharacters).
2. There is no unescaped-HTML constructor at all. The ADT's only unescaped
   output paths are `<script>`/`<style>` content (unescaped text elements per
   the HTML spec) and the argument-less `Doctype`; the gate rejects the word
   itself anywhere in `src/`.
3. ContractSpec property-tests that rendered text never contains unescaped
   `<`/`>` (guarantee #16).
4. No user-generated HTML content. No `x-html` usage.

CSP is **defense-in-depth** for future developer mistakes, not the load-bearing
wall. The residual vectors CSP mitigates:

- **Vector A — closed by construction.** This originally read "an unsafe-HTML
  call inside an allowlisted module passing user-influenced data (currently all
  static, but not structurally prevented)". That constructor was removed
  entirely in `ae78c5b8`, so the vector is no longer merely unexercised — it is
  unrepresentable. Recorded rather than deleted so the analysis is not lost, and
  because it is a stronger claim than the one this ADR originally made.
- **Vector B — closed by construction (amended).** This originally read "user
  data flowing into an Alpine constructor argument (currently doesn't happen,
  but `xData :: String -> Attr` accepts anything)" — i.e. closed by convention,
  which is what made it a residual vector at all.

  It is now closed by the type system, at both levels it needed to be:

  - `App.Alpine.Expr` is abstract — the type is exported, its constructor is
    not — so an expression can only come from a builder in that module. A
    string literal where an `Expr` is expected is a type error.
  - `App.Alpine.Flag` is a **closed sum type**, so the identifier inside a
    generated expression cannot carry expression syntax either. Leaving the
    flag name an open `String` would have reopened this vector through the one
    slot the `Expr` wrapper does not cover: `setFlag "x; evil()" true` would
    have rendered `x; evil() = true`.

  Both halves are load-bearing; neither alone closes the vector.

  **This does not change the `unsafe-eval` decision below.** Alpine's standard
  build evaluates every attribute expression through `new Function()`
  regardless of how that expression was constructed, and the CSP build still
  cannot call `fetch`. What changes is the basis of the argument: the residual
  risk `unsafe-eval` amplifies is now absent by construction rather than by
  the convention of nobody passing user data in.

### Why `unsafe-eval` remains

Alpine's standard build evaluates attribute expressions via `new Function()`,
which requires `unsafe-eval`. The Alpine CSP build (`@alpinejs/csp`) removes
this requirement but **cannot call global functions** — `fetch`, `console.log`,
`Math.max`, etc. are unsupported. Our `prefetchHover` constructor emits
`fetch($el.href, {headers: {...}})`, which the CSP build cannot evaluate
inline. Switching would require moving that logic to an `Alpine.data()`
component in a nonced `<script>` block — a permanent custom-JS seam that
violates this ADR's no-custom-browser-JS rule. The vector `unsafe-eval`
amplifies (Vector B) is already closed by the absence of user data in Alpine
constructor arguments. Switching to the CSP build is dogma-driven
over-engineering for this threat model.

### Why `unsafe-inline` was dropped

`unsafe-inline` was needed for exactly three static `HeadScript`s in
`<head>` (DarkModeInit, TitleSync, DevLiveReload) and the JSON-LD script. It is
**not** needed for Alpine's `@click`/`x-data` attributes — those are custom
attributes read via `MutationObserver`, not inline event handlers in the CSP
sense. Per-request nonces (18 random bytes → base64, generated via Web Crypto
in `App.ServerBun.js`) are injected into these script tags at serve time, and
the CSP uses `script-src 'nonce-<random>' 'self' 'unsafe-eval' 'strict-dynamic'`.
This closes the inline-script variant of Vector A (an injected `<script>`
without the nonce is blocked) without breaking Alpine or violating ADR-000.

### Implementation

*(Superseded 2026-11-30 by ADR-017: there is no placeholder substitution any
more. The nonce is generated before rendering and threaded into the tree as a
value, so no post-render string replacement exists to go wrong.)*

- `App.ServerBun.js`: `generateNonce()` FFI (Web Crypto, 18 bytes → base64).
- `App.Server`: `cspWithNonce` builds the per-request CSP; `withCsp` sets the
  header on the finished response.
- `App.Layout.Page` / `App.Layout.Document`: the nonce is a parameter of the
  document render, so every inline script is constructed with it.
- `App.Layout.Head`: `inlineScript` / `inlineScriptOfType` / `jsonLdScript` are
  the only constructors of a `<script>` element, and each takes the nonce.
- Nonces are threaded directly through each response render. HTML containing a
  nonce is private and must not be shared-cached; a browser may reuse its own
  private response, but a shared cache must never replay it to another client.
- The JS-side 500-fallback CSP (in `App.ServerBun.js`) drops `unsafe-inline`
  too — it's `text/plain` so no scripts execute regardless.
