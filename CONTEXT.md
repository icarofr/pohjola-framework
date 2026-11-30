# Pohjola

PureScript 0.15.16 + Bun SSR **multi-page app**. `purs-solid` renders each document on the server and the browser hydrates that same tree (`App.Browser.Entry`). A click is an ordinary document request; a nonced Speculation Rules block in the head starts the next request on hover intent (ADR-021). One hand-written browser script exists — the bundled `client.js` — and it is compiled from PureScript.

## Language

**Feature**:
A route-rendering unit under `src/App/Features/<Name>/`, either static (`Page.purs` + `View.purs`) or data-backed (adds `Types.purs` + `Service.purs`).
_Avoid_: Module, page component

**Page**:
A feature's static entry point (`Page.purs`, `render`) that assembles a `PageTemplate` from dictionary copy and hands it to `App.Ui.Templates.Render.renderPage`.
_Avoid_: Controller, handler

**View**:
A feature's `View.purs` — pure functions that fill a template's slot record from copy and route context. Feature views may only call slot constructors: no styling calls, no `class_`, no hardcoded text.
_Avoid_: Component, presenter

**Slot**:
A named field in a `PageTemplate` variant's record (e.g. `LandingHeroSlots.headline`) that a feature view fills. Slots are the only surface a feature view writes to.
_Avoid_: Prop, field (when talking about a template's public surface)

**Fixed-arity slot**:
A slot whose cardinality is a named record (`ValueSextuple`, `FeatureTriple`, `ImageTriple`, `HubCardTriple`) rather than an `Array`, so a wrong item count is a compile error instead of a silent runtime fallback. Adding a seventh item is a type change — a new field — not an array append.
_Avoid_: List slot, array slot

**PageTemplate**:
The closed algebra of page shapes a feature may render: `Landing | Editorial | Hub | Feed | Schedule | Article | Form`. Every `View.purs` imports `App.Ui.Templates.Render`; adding an eighth constructor requires extending `Policy.Contract.uiTemplateModules` plus an ADR.
_Avoid_: Layout, page type

**Route**:
A constructor of the `Route` ADT (currently `Home | About | Guarantees | Docs`) with one bidirectional codec per language — `print` and `parse` share the same codec, so a route missing from either language's URL space is a compile error, not a routing bug. `routeFacts` is the one place a route declares its title, description, sitemap membership and staticness.
_Avoid_: Path, URL

**App.Page**:
The route → view seam, and deliberately **two** total matches over `Route`:
- `renderRoute :: Route -> Lang -> Html` — pure, and the tree the browser hydrates.
- `pageRenderer :: Config -> RenderCtx -> Route -> Lang -> Aff (Either AppError Html)` — the effectful half the server calls; static routes are `pure (Right (view lang))`.
A route with one arm and not the other does not compile, so "server renders it, client cannot hydrate it" is unrepresentable.
_Avoid_: Router, dispatcher — there is no client router

**RenderCtx**:
`{ status :: Maybe FormStatus }` — request-level chrome state handed to `pageRenderer`. It carries document-level facts; it never becomes a positional argument on a feature view.
_Avoid_: Props, page state

**Hydration**:
`Solid.Web.hydrate` adopting the server's `<body>` in the browser, yielding `hydration-ok`. It works because both sides render the *same* shell from the same root, so hydration keys line up. A mismatch is a bug caught by `e2e/navigation.spec.js`, not a styling detail.
_Avoid_: Re-render, mount — hydration adopts nodes rather than creating them

**Chrome**:
The site-wide UI outside a feature's own content — nav, drawer, footer, close/menu labels — rendered by `App.Layout.Shell` rather than by any feature. Chrome labels come from `Data.I18n`'s dictionary, not hardcoded.
_Avoid_: Layout chrome, shell (ambiguous with the `Shell` module itself)

**DocumentChrome**:
How a document delivers CSS and whether live-reload is on. Production inlines the sheet and omits live-reload; `make dev` links the stylesheet file and emits the live-reload script.
_Avoid_: Chrome (that's nav/drawer/footer), theme

**Prefetch warmth**:
The perceptual property that makes an MPA feel instant: the next document request is already in flight because a nonced Speculation Rules block fired on hover. It is *not* a router, and it never changes the link markup.
_Avoid_: SPA navigation, soft navigation

**Content firewall**:
`Policy.Contract`'s compile-time scan (part of `make gate`) that rejects hardcoded English-looking string literals in feature code and shared templates, forcing copy through `Data.I18n`. Glob: `src/App/Features/*/{Page,View}.purs` and `src/App/Ui/Templates/*.purs`.
_Avoid_: Copy gate, i18n gate — the firewall is one check among several `make gate` runs

**Statusful** (page):
A response carrying a `FormStatus` — a form submission's success/error result — rather than plain navigation. It is statusful whenever the request has a `?status=` query (`App.Main.hasStatusQuery`), and that check is what picks `Cache-Control: no-store` over `private, max-age=10`: a cached banner would be served to the next visitor. A form's *result* is still a document; there is no patch response to cache separately.
_Avoid_: Stateful — different meaning; this is about response cache policy, not application state

**Gate**:
`make gate` — the structural policy scan (`Test.Gate` against `Policy.Contract` and `Policy.Law`): banned unsafe imports (including `innerHTML`), the FFI allowlist, the two untyped-surface allowlists (`script` elements in `App.Layout.Head` only, `Solid.DOM.element` in three modules), the content firewall, the closed template set, the feature-view contract, and catalog sync for every `Law`. Distinct from `make test` (behavioral specs) and `make check` (the full local verification ladder).
_Avoid_: Lint, policy check — several checks exist; "gate" names this specific structural one

**Law**:
A named constructor of `Policy.Law` whose `catalogNeedle` must appear in `docs/GUARANTEES.md`. Names which guarantees exist. The compiler forces a needle per constructor; `make gate` fails if the catalog omits one. Scan-config lists live in `Policy.Contract`; `Test.Policy.Scan` is the filesystem adapter.
_Avoid_: Guarantee (the catalog title), policy (the scan lists)
