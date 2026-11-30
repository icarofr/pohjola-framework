# ADR-015: Migrate from Alpine + Alpine AJAX to Datastar

**Status:** Superseded by **ADR-017** (2026-11-30) — the transport is gone from
the tree. Kept in full because its measurements are the evidence ADR-017 argues
from: 12,374 B gzip against Alpine AJAX's 20,430 B, and the three costs that
survived the win (an evaluator in the CSP, a second rendering model, and a
hand-written router the gate could not see).
**Date:** 2026-09-09
**Supersedes:** ADR-011 (Alpine AJAX frozen transport)
**Amends:** ADR-000 (client seam tiers, CSP threat model)

## Context

ADR-011 froze Alpine + Alpine AJAX as the bedrock transport (2026-08-30) after
evaluating Alpine, HTMX 4, and Datastar, and explicitly rejected Datastar for
shell navigation — its own docs recommend plain `<a>` links over
`pushState`-based navigation, and it has no history API at all.

That rejection was correct on the facts available at the time, but rested on
estimated bundle sizes and an untested hypothesis about how much custom glue
Datastar's missing history support would actually cost. Branch
`spike/datastar-shell-nav-port` (`.scratch/datastar-streaming-transport/`)
replaced that estimate with a real, measured spike: a side-by-side toggle
(`?ds=1`) porting Home + About's full shell-nav, theme/language dropdowns, and
mobile drawer to Datastar, gated behind a mechanical "no raw Datastar strings
outside `App.Datastar`" rule mirroring Alpine's own constructor-seam gate.

### What the spike measured, not estimated

| Metric | Alpine + Alpine AJAX (ADR-011) | Datastar |
|---|---:|---|
| Client bundle (gzip) | 20,437 B (`alpinejs.min.js` 16,704 B + `alpine-ajax.min.js` 3,733 B) | 12,374 B (single file) — confirmed via network trace: zero Alpine scripts loaded on the Datastar path |
| Reduction | — | 8,063 B / 39.5% |
| Shell-nav parity | baseline | Forward nav, back/forward, theme dropdown, language dropdown, mobile drawer, scroll-to-top — all verified via live `playwright-core`, not just unit assertions |
| CSP | `script-src 'nonce-…' 'self' 'unsafe-eval' 'strict-dynamic'` | Same policy, zero violations (verified via `securitypolicyviolation` event listener through the full interaction sequence) — no widening needed |
| Custom JS required | `pageSyncScript` (title/lang sync + `popstate` restore), 993 B raw / 536 B gzip | `dsShellRouterScript` (same job, since Datastar has no history support either), ~1.3 KB raw — comparable cost, not a new category of cost ADR-011 didn't already pay |

The spike found and fixed three real bugs invisible to `spago build`/`make
gate`/`make test` (an ES-module script loaded as a classic `<script>`, a
PureScript string-escaping bug that broke the shell-router's SSE-terminator
parsing, and a missing `Vary` header that let the browser's own HTTP cache
serve a stale full document to a patch request) — see `findings.md` for the
full account. All three are the class of bug a spike is supposed to surface,
and none are fundamental to Datastar itself.

### Why the ADR-011 rejection doesn't hold up

ADR-011's stated reasons for keeping Alpine, checked against the spike:

1. *"HTMX convention familiarity does not justify +12 KB"* — not about
   Datastar, unaffected.
2. *"Datastar rejected — no history API, SSE-first server contract,
   philosophy opposes shell partial navigation."* The no-history-API fact is
   true and unavoidable — the spike didn't get around it, it paid for it with
   `dsShellRouterScript`. But ADR-011 treated that gap as disqualifying
   without pricing it: Alpine's own transport pays the *identical* cost
   (`pageSyncScript` already exists for the same reason — Alpine AJAX's own
   `x-target.push` doesn't sync title/lang or handle scroll restoration
   either). Once priced, the gap is a wash, not a blocker.
3. The SSE-first server contract is real but was never a cost — Datastar's
   `datastar-patch-elements` framing is a thin wrapper (`event: …\ndata:
   elements <html>\n\n`) around the exact same rendered HTML Alpine's fragment
   path already produced.

## Decision

### Adopt Datastar as the bedrock transport layer; delete Alpine entirely

| Layer | Owner | Convention |
|---|---|---|
| Shell navigation | `App.Datastar.dsNavGet` / `dsNavLinkRecord` / `dsSpaLink` | Internal links → `dsSpaLink`/`dsNavLinkRecord`; language switch → `dsLangLink` (chrome only) |
| Local UI | `App.Datastar` (`DsFlag`, theme, menus) | All chrome through typed builders |
| Glue (owned) | `dsShellRouterScript` (`App.Layout.Scripts`), `datastar-request` detection | Documented in `docs/conventions/datastar-contracts.md` (both retired with this ADR by 017); tested in ContractSpec + e2e |
| Server response | `isDatastarRequest` / `Server.sseEventResponse` | `datastar-request: true` header only (no query-param fallback — see below); `Vary: datastar-request` |

Unlike ADR-011's decision to keep both stacks side by side pending a spike
criterion, this decision **removes Alpine entirely** rather than running two
transports: `App.Alpine.purs` and `App.Ui.Templates.SiteShell.purs` are
deleted, not deprecated, and every consumer (chrome, `App.Ui.Button`,
`App.Ui.Templates.ActionLink`, `App.Ui.Breadcrumbs`) is ported. Running both
stacks indefinitely would mean two client bundles, two attribute-name gates,
and two things to keep in sync for every future chrome change — a real and
growing tax with no page left that needs the old one.

### Client runtime (pinned, self-hosted)

| Script | Role |
|---|---|
| `datastar.js` (pinned to commit SHA, not a moving `@main` ref — see below) | Reactive attributes + shell-nav SSE actions |

**Pinning by commit SHA, not a branch ref:** during the spike, two fetches of
the "same" `v1.0.0-RC.7`-labeled build from jsdelivr's `@main` provider
produced different byte content and checksums. `Makefile`'s `assets`/
`assets-check` targets fetch `cdn.jsdelivr.net/gh/starfederation/datastar@<commit-sha>/…`
and verify against `static/assets/SHA256SUMS` — a floating ref is not safe to
redeploy from.

### Interactivity tiers (amended)

| Tier | Tool |
|---|---|
| 0 | CSS-native (`<details>`, `:focus-within`) in `App.Ui` |
| 1 | `App.Datastar` — menus, theme, modals, dismiss |
| 2 | `App.Datastar.dsSpaLink`/`dsNavLinkRecord` — shell navigation |
| 3 | `HeadScript` ADT — `DarkModeInit`, `DevLiveReload`, `DsShellRouter` |
| 4 | Server — forms, mutations (POST → redirect or full/patch page) |
| 5 | island runtime — ADR-010 (proposed, do not implement) |

### A protocol constraint this migration inherits, not chooses

Every Datastar patch response — including error content (a 404/500 page
rendered into `#content`) — is HTTP status **200**, never the real status
code. Confirmed against the vendored `datastar.js` source: the client only
applies an SSE patch when `status === 200`; 300-399 is treated as a redirect
branch and 400-599 as an error branch, neither of which parses or applies the
patch body at all. Returning the real 404/500 status would mean Datastar
*refuses to render* the styled error content into `#content` — the opposite
of what `routeMiss404`/`failureDatastarPatch` are for. This is a genuine,
deliberate difference from Alpine AJAX's fragment path, which carried the
real status code on every response, including errors. Operational
consequence: an access-log or uptime-monitor analysis keyed on HTTP status
will not see a 404/500 for a failed Datastar-driven navigation — only the
rendered content shows it. `e2e/error-fragment.spec.js` pins this exact
behavior so a future "fix" doesn't reintroduce the real status code and
silently break error rendering instead.

### A capability this migration does not preserve

ADR-007 valued `?_frag=1` as "a header-free way to request a fragment (curl,
integration tests, non-header clients)". Datastar's own protocol has no
query-param convention for this, and inventing one would be adding behavior
Datastar itself doesn't have. A header-free patch request is no longer
supported — see `docs/conventions/server.md`. Nothing in this codebase's own
test suite or tooling needed it (confirmed: no test relied on a header-free
fragment fetch), but it is a real, disclosed capability loss for an external
consumer that might have depended on it.

## ADR-000 amendment: the CSP threat-model story for Datastar

ADR-000's addendum argued Alpine's `Expr` (abstract, constructor not
exported) and `Flag` (closed sum type) close the injection vector
`unsafe-eval` would otherwise amplify — **by construction, not convention** —
because every expression-producing function funneled through one opaque
type.

Datastar's port does **not** carry an equivalent single unifying type. What
it does have:

- `dsSetTheme`, `dsShowTheme`, `dsClassWhenTheme` take `App.Theme.ThemeMode`
  (closed sum type) — an invalid theme is a compile error, matching Alpine's
  closure for this case exactly.
- `dsShowFlag`, `dsShowNotFlag`, `dsToggleFlag`, `dsSetFlag`, `dsClassWhenFlag`
  take `App.Datastar.DsFlag` (closed sum type) — same property, for flags.
- `dsNavGet`, `dsSpaLink`, `dsNavLinkRecord`, `dsLangLink`, `dsPrefetch`,
  `dsOnClickOutside`, `dsOnKeydownEscape` build their expression strings from
  typed `Route`/`Lang` values and fixed literals. No call site anywhere in
  `src/` passes a caller-supplied free-form `String` into one of these — but
  the *type signatures* don't forbid it the way an abstract `Expr` would.

**This is a real, narrower guarantee than Alpine's**, and `docs/GUARANTEES.md`
clause 12a is worded to reflect exactly that (closed for `ThemeMode`/`DsFlag`
builders; closed by absence-of-user-data for the rest, not by an equivalent
type-level wrapper). Closing the gap fully would mean introducing a Datastar
equivalent of `Expr` — deferred rather than done here, because every current
call site is already closed in practice and no user-influenced data reaches
any of these constructors; see ADR-014 for the standing pattern of deferring
speculative hardening until a concrete need exists.

`unsafe-eval` remains required for the same underlying reason ADR-000 named
for Alpine: Datastar evaluates attribute expressions via `new Function()`.

## Consequences

### Gains

- 12,374 B gzip client bundle — a measured 39.5% reduction from Alpine +
  Alpine AJAX's 20,437 B, not a projection
- Zero CSP changes — same nonce-based policy, verified violation-free
- Full behavioral parity on the two ported pages (Home, About), verified live
- One client bundle and one attribute-name gate instead of two, going forward
- `App.Ui.Button`/`ActionLink`/`Breadcrumbs` — content-level, not just
  chrome-level, primitives — now share the same seam as shell nav

### Accepted costs

- `dsShellRouterScript` — the same category of owned popstate/title-sync glue
  ADR-011 already accepted for Alpine (`pageSyncScript`), now Datastar's
  responsibility instead
- No header-free patch-request fallback (see above) — a real, disclosed
  capability loss with no current consumer
- **Hover-prefetch cache-hit — initially lost, then resolved twice.** Alpine AJAX's
  `prefetchHover`/`spaLink` fetched the identical plain URL on hover and
  click. The first Datastar port lost this because `@get()` appends
  `?datastar=`. Mirroring `JSON.stringify($)` onto the hover URL restored the
  click hit but made the cache key the live chrome store (open menus, theme).
  **Current contract (2026-09-14):** chrome signals are `_`-prefixed (Datastar
  omits them from GET by default); `@get(url, {payload: {}})` and
  `dsPrefetch` both send `?datastar={}`; popstate does the same. `dsPrefetch`
  fires on both `mouseenter` and `touchstart` — the latter is the only
  prefetch signal a touch-only visitor sends, and it replaced the separate
  `<link rel="prefetch">` mechanism (`Data.Route`'s removed `prefetchFor`),
  which fetched a different, cache-incompatible full-page URL for the same
  destination whenever a hover-capable visitor landed on a page that had
  already link-prefetched it. See ADR-007's amendment and
  `App.Datastar.dsPrefetch`'s doc comment.
  Successful patches are `private, max-age=180` with a strong ETag
  (`wyhash` of the SSE bytes — RFC 9110 strong means byte-identity, not
  cryptographic; `sha256Hex` stays reserved for security-sensitive hashing).
  `e2e/prefetch-cache.spec.js` pins the click-from-cache and If-None-Match 304.
- `App.Datastar`'s security closure is narrower than Alpine's `Expr`
  abstraction was (see ADR-000 amendment above) — accepted because every
  current call site is already closed in practice, revisited if a future
  constructor needs to accept caller-influenced string data

### Rejected alternatives

| Alternative | Why rejected |
|---|---|
| Keep Alpine, run Datastar only where a future feature needs its differentiator | Two client bundles and two attribute-name gates indefinitely, for a differentiator (live/streamed multi-target updates) no current page uses — same objection ADR-011 raised against premature HTMX adoption, now pointed at premature Alpine retention instead |
| Introduce a Datastar `Expr`-equivalent abstract type now | No current call site needs it (no user-influenced data reaches any constructor) — speculative hardening ADR-014's standing pattern defers until a concrete need exists |
| Replicate `?_frag=1`'s header-free fragment request for Datastar | Datastar's own protocol has no such convention; inventing one adds behavior the library doesn't have for a capability nothing in this codebase currently exercises |

## Addendum (2026-10-19): `dsShellRouterScript`'s parsing logic is compiled, not hand-typed

This ADR accepted `dsShellRouterScript` as owned custom JS (see Consequences,
above) without specifying how that JS should be authored. It was hand-typed —
a PureScript `String` literal with zero compiler checking of its own content.
That gap caused two real bugs in the same development session: a naive
`indexOf` search for the SSE marker (`"data: elements "`) matching that exact
literal sitting in the script's own inlined source on a static-export page,
and — after fixing that by branching on Content-Type instead — no compiler
link between the marker literal as constructed server-side
(`App.Server.datastarPatchElementsEvent`) and the same literal as hand-typed
client-side, which could silently drift apart.

Both are now the same problem, solved once: `App.Datastar.Protocol` is a
pure PureScript module (no FFI) exporting `frameSsePatch` (used server-side)
and `parseNavResponse` (compiled to a small browser bundle via
`scripts/embed-client-protocol.js`, mirroring how `embed-css.js` already
embeds compiled Tailwind output into `App.Layout.Styles`). One source,
compiled twice — a changed framing format is now a compile error on both
sides instead of a runtime mismatch only a browser round-trip would catch.

This does **not** reopen ADR-000's no-custom-browser-JS decision: the
compiled bundle is inlined into the same already-allowlisted `DsShellRouter`
`<script>` (nonce-protected, no `<script src>`, no CSP change), and
`App.Datastar.Protocol` has zero `foreign import` — no fifth `ffiAllowlist`
module, no ADR-003 extension needed. The DOM/fetch/history orchestration
around it (`restore()`'s scroll physics, `#content` replacement, image
eager-loading) stays hand-typed JS, same as before; only the marker/
Content-Type decision logic that actually caused both bugs moved into the
compiler's view.

**Measured cost, not estimated:** the compiled bundle (minified) is 2,369
bytes raw / 1,006 bytes gzip, added once, inline, to every page (not the
`datastar.js` asset itself, which is unaffected and still 12,374 B gzip). A
first attempt using `Data.String`/`Data.Array`'s unicode-safe, codepoint-aware
string and array machinery produced an 8,580-byte / 2,843-byte-gzip bundle —
a real regression against this ADR's own bundle-size metric. Rewriting the
same logic against `Data.String.CodeUnits` (UTF-16 code-unit based, matching
JS's native string operations — appropriate here since the content being
matched is server-controlled ASCII, not user text needing codepoint safety)
and avoiding `Data.Array`/`Data.Maybe` combinators entirely cut this to the
measured figure above, verified by compiling both versions and gzip-measuring
the actual output rather than assuming either number.

Verified with real browser automation (raw `playwright-core`, Chromium), not
just compilation — the same regression sequence the original Content-Type
fix used: 2 forward clicks + 2 backs + 1 forward, against both a real static
export (served by Python's `http.server`, a genuinely dumb host with no
Cache-Control/ETag) and the live server. Zero full reloads in either case
(`load` event count stayed at 1), `window`-level state survived every step,
content was correct after each transition, and zero `securitypolicyviolation`
events fired across the same sequence on the live server.

## Related

- `.scratch/datastar-streaming-transport/spec.md`, `findings.md`,
  `code-review.md` — the spike's spec, measured results, and review history
- ~~`docs/conventions/datastar-contracts.md`~~ — the typed constructor seam this ADR introduced. **Retired** with the transport in ADR-017; the file is gone, and the rules that survived (no raw HTML string seam, closed over typed values) live in ADR-017 and `docs/conventions/chrome-checklist.md`.
- [`docs/adr/ADR-000-no-custom-browser-js.md`](ADR-000-no-custom-browser-js.md) — amended above
- [`docs/adr/ADR-007-bun-serve.md`](ADR-007-bun-serve.md) — fragment/patch protocol origin
- [`docs/adr/ADR-010-browser-island-integration.md`](ADR-010-browser-island-integration.md) — proposed island runtime (do not implement); still not what this migration is
