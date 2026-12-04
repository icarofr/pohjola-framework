# ADR-017: Retire Datastar; render every document with `purs-solid`

**Status:** Accepted
**Date:** 2026-11-30
**Supersedes:** ADR-015 (Datastar transport), ADR-011 (Alpine AJAX frozen transport)
**Amends:** ADR-000 (no custom browser JS), ADR-001 (hand-rolled `Html` ADT),
ADR-010 (browser islands — withdrawn), ADR-014 (CSP `unsafe-eval`)

> **Reading this with the rest of `docs/adr/`.** ADR-000, ADR-001, and ADR-014
> carry status headers written *before* this one landed, so they still describe
> the Datastar seam as current and name `unsafe-eval` as accepted. Those headers
> are history. This ADR is the current state: no Datastar, no fragment protocol,
> and `script-src 'nonce-…' 'self'` with no `unsafe-eval` and no
> `strict-dynamic`. ADR-014's other two deferrals (the I18n split and the package
> split) are untouched by this ADR and remain in force.

## Context

ADR-015 migrated the shell to Datastar and measured it at 12,374 B gzip, down
39.5% from Alpine AJAX. That was the right call against Alpine. It is still a
client-transport seam with three structural costs that compound as the framework
grows:

1. **`script-src 'unsafe-eval'`** (ADR-014). Datastar compiles handler
   expressions with `new Function`. This is the one guarantee in the CSP that is
   not a guarantee — and a framework whose selling point is "the compiler is the
   contract" cannot ship a policy it cannot justify.
2. **A second rendering model.** The server rendered the `App.Html` ADT to a
   `String`; the client patched `#content` with SSE and trusted `data-*` markers
   to re-attach behaviour. The two halves could not share a type, so "does the
   client agree with the server" was a question only a browser could answer.
3. **Hand-written browser JavaScript for anything stateful.** The shell router
   (`dsShellRouterScript`, ~100 lines) owned `popstate`, SSE body parsing,
   `replaceChildren`, scroll restoration, and re-mounting anything the patch
   replaced. `make gate` cannot see inside it: it is a string of JavaScript in
   a PureScript module, outside every structural check the repo has.

### The island option, measured and rejected

The obvious move is islands: keep Datastar for the shell, add a Solid island for
whatever needs real state. That spike works — SSR'd, hydrated, gate-covered, and
smaller than Datastar plus a hand-written mounter.

It was rejected because of what it did to the seam it crossed. `App.Html` held
one guarantee above all others (ADR-001): there is **no** unescaped string
constructor, so a template author cannot introduce XSS. Embedding Solid-rendered
markup in that tree required splicing a `String` in raw:

```purescript
-- the Solid markup is escaped by Solid, correctly — but App.Html could not
-- express "here is markup I trust". So the seam was a raw splice.
Html.render (el "div" [] [ text "before" ]) <> solidHtml
```

That punctures the guarantee for every module that used `App.Html`, to buy one
component. It also leaves Datastar, `unsafe-eval`, and the patch protocol in
place — so the tree would carry *three* rendering models instead of two. Islands
were the worst of the three options, not the compromise.

## Decision

Delete the Datastar seam. Render the whole document — doctype, `<head>`,
`<body>` — with `purs-solid`, server and client, from one tree of types.

The substrate does not change. `App.Server`/`Bun.serve`, `App.Auth`,
`App.Users`, `App.Data.SQL`, `Data.Route`, `Data.I18n`, `makeFetch` and the error
boundary all stay. Only the view layer and the transport go.

The migration order is chosen so each step is independently shippable and the
gate runs at every step:

| Step | Change | Deletes |
|---|---|---|
| 1 | the first real component (a photo stage, since retired by ADR-023) | the hand-rolled scroll math, index arithmetic, and key handling |
| 2 | `App.Layout.Document` renders the shell in `purs-solid` | `App.Html`'s role in `Page`/`Head` |
| 2b | templates, primitives and feature views emit typed `JSX` directly | `App.Html` itself |
| 3 | `Solid.Web.hydrate` in `App.Browser.Entry` replaces the shell router | `dsShellRouterScript`, history glue, plate re-mounting |
| 4 | Forms post to `App.Server` with typed handlers | Datastar form bindings |
| 5 | Delete `App.Datastar`, `App.DatastarShell`, `datastar.js` | the seam |

`App.Html` was re-based onto `JSX` first: the same string-tag vocabulary the
templates already used (`el "div" [ class_ "x" ] [ text "hi" ]`), building `Prop`
values and handing them to `elementWith`. That let the ~37 modules importing it
compile while the shell and the transport moved, and it is why the port did not
need a rewrite of the template set to land the guarantee.

It is **deleted** now (step 2b, 2026-11-30). Keeping it was a stopping point, not
a destination: it had no interpreter and no escaping pass of its own, so all it
still gave anyone was a second vocabulary — an import that skips the typed
element index and re-opens the escaping question at review time for markup that
was already settled. Every module now emits `Solid.DOM.HTML` directly
(`H.div { class: … } [ text … ]`), `Policy.Contract` no longer allowlists the
shim, and `class:` is banned in feature views so styling stays in the primitives.

## Evidence

Measured in this tree, on `master`, with Bun 1.4.0.

**One tree, server to browser.** `App.Layout.Document` renders the shell as its
own root and splices it into a fixed skeleton; `App.Browser.Entry` hydrates
`<body>` with the same shell. Both roots allocate hydration keys from `""`, so
the nodes are adopted rather than re-created. The consequence is visible in the
console: `hydration-ok`, which `e2e/navigation.spec.js` asserts on every
navigation.

**The bundle, measured rather than estimated.** This figure has moved twice since
the port. The table replaces the single number that used to sit here, because a
bare number in a document nobody re-measures is how the first correction became
necessary.

`make client` emits a content-hashed file plus `static/assets/js/client-manifest.json`
(the hash lets the asset be served `immutable`; the manifest is what the document
reads to find it):

| state | raw | gzip | brotli |
|---|---|---|---|
| the original port | 212,330 B | 67,378 B | 59,823 B |
| after ADR-023 deleted the behavior seam (first time this was measured) | 227,099 B | 70,160 B | 62,281 B |
| **current `master`, after ui-sdk reached the shell** | **507,589 B** | **172,261 B** | **150,870 B** |

The retired `datastar.js` was 30,732 B raw / 12,156 B gzip / 11,020 B brotli, so
the client is now **16.5×** the transport it replaced by raw size, or **13.7×**
by brotli (the compression ratio differs because Solid minifies more
favourably). The 227,099 B figure above was re-verified by building `77264671e`
from a clean clone, so the old number was accurate when written and is simply out
of date now.

The growth is attributable and was measured with `esbuild --metafile` on the
current tree, which is the tool this ADR should have named the first time:

| category | bytes in output | share |
|---|---|---|
| `@ui-sdk/*` | 225,868 | 44.6% |
| PureScript app (`output/`) | 138,234 | 27.3% |
| Solid runtime (`solid-js`, `@solidjs/*`) | 112,565 | 22.2% |
| `Data.I18n` dictionary | 30,300 | 6.0% |

The single largest input file is `Data.I18n` at 30.3 kB: the whole dictionary,
every locale, ships to the browser on every page. That is the "dictionary slice"
this ADR already named as the obvious lever, and it is still not done. ui-sdk
reaching the shell (`304df51e0` → `c6e1d41d7`) is what took the total from
227 kB to 507 kB; those commits are the cause, not a later change.

- The bytes buy two properties this ADR is about: one rendering model instead of
  two, and a CSP with no `'unsafe-eval'`, and now also one component library on
  both sides of the seam.
- The browser graph is small (a handful of signals, two effects, two memos) but
  the hydration path pulls the shell, the page templates, the route table and the
  i18n dictionary. Pruning that — a per-route client graph, or a dictionary slice
  — is the obvious next lever and is not done here.
- **This app does not compress the bundle**: the static handler serves the file as
  written. The edge does, measured: production returns `content-encoding: br`, so
  a visitor transfers ~150 kB, not 507 kB. The raw figure is what matters to the
  parser and to anyone reading this table, which is why both are stated.
- Nothing here is a regression in *behaviour*. It is a cost that was not
  re-measured as the client grew, which is why it is now a table with dates in it
  rather than a single number that silently rots.

**The gate sees everything.** `make gate` is 28/28 — including the probe tests
that pin *both* ways a `<script>` element can be constructed, and (added with
ADR-023) the probe that reports an FFI allowlist entry whose module no longer
exists or no longer imports JS (`el "script"` and
`Solid.DOM.element "script"`) and the matcher that keeps the untyped surface a
countable list of three modules, so the allowlist is a statement about the tree
rather than about the retired builder. A probe adding `innerHTML` to
a view fails `no banned substrings in src/`; restored, the gate is 28/28 again.
The FFI modules are the shell's task queue, `Attrs`' disclosure reader, and the
pre-existing Bun/SQL seams — all allowlisted in `Policy.Contract` per ADR-003
rather than added silently. The ui-sdk seam and the plate invoker's delegation
were on that list until ADR-023 deleted their only callers.

**The suite covers the document the server actually sends.** 214/214 unit and
contract tests, 28/28 gates, and 66/66 end-to-end tests pass. `ContractSpec`
renders through the production assembly (`App.Layout.Shell` inside
`App.Layout.Document`), not a test-only shell.

Three regressions the port introduced were found by this pass and are now pinned:

- JSON-LD had been dropped from the head entirely (`structuredData` restored).
- The body serif was lost with the retired router (`App.Browser.BodyFace`).
- The client bundle had no build target (`make client` now owns it).

`datastar: "undefined"` is the load-bearing fact: no runtime, no global, and the
CSP no longer contains `'unsafe-eval'` or `'strict-dynamic'`.

## What Solid brings, and what it retires

**The hand-rolled router goes — but the decision moves, it does not vanish.**

`Data.Route` (with `routing-duplex`) is the single source of truth:
`parseRoute` on the server, `routeUrl` for every link, `routeFacts` for
`sitemap`/`canonical`/`og:*`. `Solid.Router` would replace only the *client*
half — its own path parsing compiles `"users/:id"` patterns and intercepts
same-origin anchor clicks.

`Solid.Router` is `@solidjs/router` underneath, and that is the cost: its path
patterns are a **second route grammar** beside `routing-duplex`. Two grammars
means SSR and hydration can disagree about what a URL means. The keepable part is
`Data.Route`; what goes is `dsShellRouterScript`. Retention instead of
replacement is how the route grammar stays single-source.

**Is this HATEOAS? Partly, and deliberately.**

`Data.Route.routeUrl` is a total function from a route value to an href, so every
link is derived from the route model rather than written as a literal. That is
the hypermedia property that survives: **links are real URLs**, so a crawler, a
`no-JS` client, and a middle-click all behave.

What does *not* survive is server-driven control: Datastar's SSE patch told the
client what to re-render. After this ADR the client owns rendering and the server
owns data. Calling that HATEOAS would be generous.

**`App.Html` stopped being the *place the guarantee lives*, and its guarantee had
to be re-anchored — that was the sharp edge of this decision.**

Solid ships its own `innerHTML` prop (documented as "**not** escaped: pass only
trusted or sanitized HTML"), plus `Solid.DOM.element`, which accepts any
attribute name unchecked. So the property ADR-001 bought — *there is no
unescaped-string constructor to reach for* — is **not** preserved by switching
renderers. It is preserved here, mechanically:

```
bannedSubstrings += "innerHTML"
```

Probe: adding `innerHTML: "<b>pwned</b>"` to a feature view fails `no banned
substrings in src/`; removed, the gate is 28/28. Without that line, this ADR
would trade a hand-rolled HTML ADT for a library whose escape hatch is one
autocomplete away — worse than what it replaces.

`Solid.DOM.element` is the residual gap and is deliberately narrow: it is the one
untyped surface, used at three closed call sites (`App.Layout.Head` for the
nonced scripts, `App.Browser.BodyFace` for the injected serif sheet,
`App.Layout.Attrs` for SVG and attribute shapes the typed layer cannot express),
each commented where it is used, and `Policy.untypedElementAllowlist` names
exactly those three files — so a fourth site fails the gate rather than joining
the surface quietly.

## Consequences

- **CSP drops `'unsafe-eval'`.** The client bundle needs `'self'` plus the
  per-request nonce for the theme and hydration bootstrap scripts. This is the
  point of the ADR: ADR-014 deferred it; this removes the reason.
- **One escaping model.** Solid escapes text at the value boundary, so there is
  no unescaped-string constructor to puncture — the property survives
  composition, which is exactly what the island splice could not do.
- **Solid is a hard dependency** (`solid-js` 2.0.4, `@solidjs/web`,
  `@solidjs/compiler`), replacing Datastar's single 30 kB file. The client grew;
  see Evidence.
- **Trade-off, stated plainly:** Datastar does no client-side rendering, so its
  cost is bounded. Solid runs the reactive graph in the browser. The
  compensation is that `purs-solid` makes the failure modes *mostly* compile
  errors rather than runtime ones — typed props, escaped text at the value
  boundary, and an owned-scope discipline the library enforces by construction.
  It does **not** encode every reactive law: a write inside an effect is
  well-typed, which is exactly the class `@solidjs/diagnostics` catches and why
  that package was weighed (see below).
- **The route table is the only route table.** `Data.Route` keeps `allRoutes`
  derived from `Generic` + `BoundedEnum`, so the sitemap and the static export
  cannot silently omit a constructor.
- **Hydration agreement is a test, not a hope.** `e2e/navigation.spec.js`
  asserts `hydration-ok` and no `hydration failed` console entry on each
  navigation; `ContractSpec` asserts the document shape hydration depends on
  (`id="content"`, `data-page-title`, the bootstrap script in the head).

## Alternatives rejected

- **Islands beside Datastar.** Measured, works, rejected above: punctures ADR-001
  for a component, and keeps two rendering models.
- **Keep `App.Html` and add a typed `TrustedHtml` constructor** so the splice is
  explicit rather than implicit. Honest, but it narrows ADR-001 to "only one
  module may bypass escaping" while keeping the second runtime — the guarantee is
  weakened to preserve a seam we were deleting anyway. (In the event the shim
  outlived the transport by a few steps and then went too; see step 2b.)
- **`purescript-deku`.** PureScript-native FRP with no JS runtime seam, but no
  hydration story as direct as Solid's `renderToString` + `hydrate`, and it
  replaces the view layer with a framework nothing else in the tree uses.
- **`@solidjs/router`.** See ADR-021: it intercepts clicks, which reverses this
  decision, and its path grammar is a second route table.

## `@solidjs/diagnostics`: weighed, measured, and not adopted

The question was whether to pull in `@solidjs/diagnostics` — or to expose a
diagnostic channel through a new FFI — so the reactive graph is checked at
runtime the way the type system checks the rest of the tree.

**What it does.** It opens the two dev-mode channels of `@solidjs/signals`:
*diagnostics* (coded anti-pattern events) and *attribution* (who re-ran, why,
what it cost, what the user waited on). Assertion helpers (`expectNoDiagnostics`,
`expectNoWaste`, `expectRerunBudget`, `expectNoSilentHolds`,
`expectHoldBudget`) sit on top, plus a Playwright bridge.

**It works.** Driven against Solid 2.0.4 under the `development` export
condition, it caught the canonical anti-pattern on the first try:

```
[REACTIVE_WRITE_IN_OWNED_SCOPE] Writing to reactive state inside an owned
scope (component, computation) is not allowed. …
diagnostics: [ 'REACTIVE_WRITE_IN_OWNED_SCOPE' ]
```

So the question is not "does it work" but "what does it add here".

**What it would add, honestly.** One class of defect that the type system cannot
see, and which is easy to write in `purs-solid`:

```purescript
createEffect count \n -> setOther (n + 1)   -- well typed, and a loop
```

`Setter` is `a -> Effect Unit` and `createEffect` takes `a -> Effect Unit`, so a
write inside an owned scope type-checks. That is *not* one of the claims this ADR
makes about `purs-solid` — the compiler does not encode that law.

**Why it is still not worth it here**, in order of weight:

1. **Surface area.** The whole reactive graph is two modules
   (`App.Layout.Shell` and the retired photo stage). The cost of the class is
   proportional to the number of effects; at this size, review covers it.
2. **Wrong side of the boundary.** `purs-solid` is the only importer of
   `solid-js`; nothing in `src/` names it. Diagnostics need a *second* dependency
   on `@solidjs/signals` from a JS module, and an FFI seam to `captureArtifact`.
   That trades a compile-time closed boundary for a runtime library — the exact
   trade this ADR exists to reverse.
3. **Dev-only, and it throws in production.** Under the default export condition
   `captureArtifact` refuses to run (`OBSERVE` is undefined), so it can never be
   a production guardrail; it is a test-time tool.
4. **The app's own failure mode is louder.** The bugs this rewrite actually had —
   hydration-key drift, a dropped JSON-LD block, a lost body font, a stale asset
   in `dist/` — are *not* reactive-graph anti-patterns. Diagnostics would have
   passed all four.

**Decision: not adopted, and no new FFI.** The concrete guard retained instead:
`bannedSubstrings` forbids `innerHTML`, `unsafeCoerce` and the rest of the unsafe
surface, and the hydration contract is pinned by `ContractSpec` ("the bootstrap
and module script live in the head, so body has one child") rather than by a
runtime observer. If the effect count grows past a handful, revisit: the right
move then is this tier behind the existing `test` condition with a budget file,
not a bespoke channel.
