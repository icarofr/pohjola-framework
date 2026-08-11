<!-- Human-facing process doc — agents: skip unless explicitly asked to work on process/docs. -->

<!-- Human-facing process doc — agents: skip unless explicitly asked to work on process/docs. -->

# New App Setup

How to turn this boilerplate into an app. Follow in order. The gate, tests, and
ADRs are part of the deliverable — not the demo features they happen to cover.

## Checklist

1. **Clone, start fresh**: `git clone` (or copy), then
   `rm -rf .git && git init`. The boilerplate's history is not your app's.
2. **Update `spago.yaml`**: `package.name` → your app's name (`ps-alpine-starter` → yours).
3. **Update `Data.Content.siteInfo`** — title, description, email, socials.
   This is metadata only; no copy (see `Data.Content` module header).
4. **Update `Data.I18n`** — rewrite `en` and `fr`. The compiler enforces both
   stay in sync: one record type, a missing key in either is a compile error.
5. **Update `Data.Route`** — replace the demo routes with your app routes.
   Both language codecs (compiler enforces), `routeTitle`, `allRoutes` for the
   sitemap, `seoDescription` in `Head.purs`, then `pageRenderer` in `Main.purs`.
6. **Delete `src/App/Features/Posts/`** (the data-backed demo) — or keep it as
   your first template. It renders JSONPlaceholder data you don't own; don't
   ship it.
7. **Delete unneeded demo features** — About/Contact/Home/Legal are starter
   copy. Keep Contact if you ship forms (it's the static template).
8. **Update the Makefile** — `BASE_URL` (default `http://localhost:3001`) and
   `IMAGE_NAME` (default `localhost/ps-alpine-starter:latest`).
9. **Update `venom/*.yml` route assertions** — the routes, POST paths, and
   404/redirect expectations are demo-specific. Keep the *shapes* (security
   headers, `server.js` 404, honeypot silent success) — change the paths.
10. **Update `e2e/*.spec.js`** — navigation, i18n, theme, forms, no-js: every
    spec asserts demo routes and copy. Port the *behaviours* (JS-off parity,
    language toggle, dark mode) to your routes.
11. **Run `make check`** — gate + build + test + assets-check. It MUST PASS
    on the emptied app. This is the baseline invariant (backlog item #16):
    the skeleton enforces nothing about your routes, only that the discipline
    still runs. If `make check` fails before your first feature, you deleted
    enforcement, not content — find and fix it before adding anything.
12. **Write your first app-specific ADR** — before the first
    anything-architectural: persistence, auth, a second data feature. The
    ADR is how the next agent (or future you) learns *why*. See `docs/adr/`
    for the existing four and their shape.
13. **Update `docs/AGENT_CONTEXT.md`** — replace the boilerplate "always load"
    list with your app's core files (your `Data.*` and `App.*` modules), and
    keep the "What NOT to do" table pointing at *your* enforcement.
14. **First feature** — copy the Posts pattern (data-backed:
    `Types`/`Service`/`Page`/`View` + `App.Data.Fetch`) or the Contact pattern
    (static: `Page` + `View`). Never invent a third shape; if one is genuinely
    needed, write the ADR first (backlog #14).

## Starting a new app: what to delete, in what order

This repository is a fork-and-delete template, not a package — the reasoning is
in ADR-011. Deletion is therefore a normal step, not a smell. Order matters
because the compiler is what guides you:

1. **Delete feature directories** you don't need under `src/App/Features/`.
   Keep one as a reference until your first feature compiles.
2. **Rewrite `data Route`** in `src/Data/Route.purs`, then let the build fail.
   Every remaining step is a compiler error, in this order: both `routeCodec`
   branches → `routeTitle` → `navigationFor` → `prefetchFor` → `allRoutes` /
   `staticRoutes` / `navItems`.
3. **Rewrite `policyFor`** in `src/App/RoutePolicy.purs` — one caching/streaming
   decision per route. Remove the `StreamSpec` wiring for deleted features.
4. **Rewrite `pageRenderer`** in `src/App/Main.purs`. This is the only edit
   needed there; `handleRoute` interprets the policy and needs no route branch.
5. **Replace the dictionary** in `src/Data/I18n.purs` and the metadata in
   `Data.Content`. Both languages, or it won't compile (guarantee 7).
6. **Delete the feature tests** (`test/PostsSpec.purs`, route cases) but keep
   `ContractSpec`, `FormSpec`, `RateLimitSpec`, and the property tests. That is
   the enforcement skeleton — see below.
7. **Re-pin the CSP** in `ContractSpec` if your asset origins differ, with a
   comment saying why.
8. `make check` until green.

Infrastructure improvements you make here do **not** flow back to other forks,
and other forks' improvements don't flow to you. That is the accepted cost of
ADR-011; revisit only under the conditions that ADR records.

## What you inherit

Forks inherit the **shapes** of the assertions, not their **content**:
the `ContractSpec` invariant that pages flow through `Layout.Page`, the gate
bans, the ADR discipline. The routes, copy, features, and tests you replace.
Keep the enforcement skeleton intact — it's the part that makes the next
feature safe to write fast.
