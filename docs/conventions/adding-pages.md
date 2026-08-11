# Adding a new page — checklists

> See [ADR-008](../adr/ADR-008-component-architecture.md) for the rationale
> behind the component architecture and the mandatory `Container` module.

## Component architecture (rule)

Every feature follows this structure — no variations:

```
src/App/Features/<Name>/
  Page.purs              # Orchestrator: calls data fetch, composes children
  View.purs              # Page-level rendering, imports from Components/
  Components/            # Feature-local presentational components (one per file)
    <ComponentName>.purs
  Types.purs             # Data-backed features only
  Service.purs           # Data-backed features only
```

**Two seams, two rules:**

1. **`Components/`** — feature-local presentational render functions. One
   component per file, named PascalCase. Extract any distinct visual unit
   (a card, a form, a section, a sidebar) into its own file. `View.purs` is
   the orchestrator that composes them, not a dumping ground for inline
   helpers. Components are pure: `Lang -> Data -> Html` (props in, Html out).

2. **`App/Ui/`** — shared primitives reused across features (Button, Card,
   Container, Social). A feature component promotes to `App/Ui/` when a
   second feature needs it. `App/Ui/` modules must never import from
   `App/Features/`.

**Container**: all width-constrained wrappers go through `App.Ui.Container.container`:

```purescript
container :: String -> String -> Array Html -> Html
container maxWidth extra inner
-- Produces: <div class="mx-auto w-full {maxWidth} px-4 sm:px-6 lg:px-8 {extra}">{inner}</div>
```

Never hand-write `mx-auto max-w-*` in a view — the `w-full` is load-bearing
(`<main>` is a flex column; without `w-full`, `margin: auto` shrinks children
to content width). `container` centralises the fix.

**Cross-feature imports are forbidden** (enforced by ContractSpec). Features
compose through shared `App/Ui/` primitives and `App.Data.Fetch`, never by
importing a sibling feature's modules.

## Static page (no data fetching)

1. New variant in `data Route` (`src/Data/Route.purs`)
2. Update both codecs in `routeCodec` (En + Fr)
3. Update `routeTitle` (in `Data.Route.purs`)
4. Update `navigationFor` (in `Data.Route.purs`) — `Fragment` unless the route
   owns browser state with a mount/dispose lifecycle (ADR-010)
5. Update `policyFor` in `App/RoutePolicy.purs` — `StaticCached` for a pure page
6. Update `pageRenderer` in `Main.purs`
7. `src/App/Features/<Name>/Page.purs` :: `render :: Lang -> Aff (Either AppError Html)`
   (wrap pure Html in `pure (Right ...)`)
8. `src/App/Features/<Name>/View.purs` — page-level rendering via `container`
9. `src/App/Features/<Name>/Components/` — extract distinct visual units (one per file)
10. i18n keys in `Data.I18n.purs` (both languages)
11. Add to `navItems` if it belongs in navigation
12. Venom assertions in `venom/01_routes.yml` + unit route tests

Steps 1–6 are all compiler-forced: adding the `Route` constructor breaks the
build at each site until it is handled. There is **no** branch to add in
`handleRoute` — it interprets `policyFor`.

**Done when**: `make check` passes and the page renders at both `/en/<route>`
and `/fr/<route>` with localized titles.

## Dynamic route + data fetching (e.g. `/posts/:id`)

1. New variant in `data Route` with an argument: `PostDetail Int`
2. Update both codecs: `"PostDetail": "posts" / int segment` (En + Fr)
3. Update `routeTitle` — pattern-match on `PostDetail _`
4. Update `seoDescription` in `Head.purs` — pattern-match on `PostDetail _`
5. Update `navigationFor` (in `Data.Route.purs`)
6. Update `policyFor` in `App/RoutePolicy.purs`. A detail route that can 404 must
   **not** be `Streamed`: streaming commits the HTTP status with the shell,
   before the fetch result is known. Use `DynamicCached defaultTtlMs`. A list
   page that renders an in-page error instead of failing may be `Streamed`
7. Update `pageRenderer` in `Main.purs` — call the async page renderer
8. Create `src/App/Features/<Name>/Types.purs` — newtype + `DecodeJson`
9. Create `src/App/Features/<Name>/Service.purs` — `fetchX :: Aff (Either AppError a)`
   via `App.Data.Fetch.fetchJson`
10. Create `src/App/Features/<Name>/Page.purs` — `render :: Lang -> Aff (Either AppError Html)`
11. Create `src/App/Features/<Name>/View.purs` — page-level rendering via `container`
12. Create `src/App/Features/<Name>/Components/` — extract cards/items as components
13. i18n keys in `Data.I18n.purs` (both languages)
14. Add the LIST route to `allRoutes` (for sitemap) — omit detail routes
    (dynamic IDs)
15. Add to `navItems` if the list page belongs in navigation
16. Unit tests: route round-trip + DecodeJson in `test/`

**Done when**: `make check` passes, the list page renders, and a detail
page returns 404 for a missing ID.

## ContractSpec enforcement

ContractSpec verifies: every feature has `Page.purs` with a `render*` entry;
a `Service.purs` implies the full `Types/Service/Page/View` split; no imports
from sibling features.
