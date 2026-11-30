# Adding a language

Checklist for introducing a new `Lang`. Every step is checked by the compiler,
a unit test, or the gate; none of them needs new JavaScript.

1. **`Lang` ADT** — add the constructor in `Data/I18n.purs`, and extend
   `allLangs`, `langTag` and `parseLang`. `allLangs` is what makes the rest
   compile-check: `dict` is a record indexed by `Lang` and the chrome's
   `labelsFor` is exhaustive, so a missing translation is a type error rather
   than a runtime `undefined`.
2. **Route codec** — add the branch in `Data/Route.purs`'s `routeCodec` for the
   new URL prefix. `parseRoute` and `routeUrl` are inverse by construction, and
   `allRoutes` keeps the sitemap and `hreflang` alternates complete.
3. **Dictionary** — add the full `dict` record. Copying an existing language's
   record and translating it in place is the intended workflow; the record type
   is the checklist.
4. **`ogLocale`** — add a case in `App/Layout/Head.purs`'s `ogLocale`
   (e.g. `xx_YY`). The server-rendered `<head>` emits it on every direct
   request.
5. **exact routes and redirects** — if the new language needs an alias (a
   different slug per language), add it to `RouteFacts` / the redirect table in
   `Data.Route`'s language codec and `App.Page`'s two arms. The gate checks
   every route is reachable in every language.
6. **No client work** — there is no fragment head-sync script any more
   (ADR-017). A language switch is a normal document request for the same route
   with a different prefix, so the new document arrives with its own `<html
   lang>`, `<title>`, `og:locale` and `hreflang` alternates already correct.
   `data-page-title` / `data-page-lang` on `#content` still exist, but they are
   constants for e2e assertions and for hydration agreement — not fields some
   script rewrites.

Chrome copy (nav home, etc.) comes from the dictionary (`d.nav.*`), not
hardcoded shell helpers. The shell's option list (`langLink` in
`App/Layout/Shell.purs`) and the dictionary's `allLangs` must agree — the
`ShellSpec`/e2e language-switch tests catch a language that is translated but
not reachable, or reachable but not translated.

Verify with `make test` and `bun x playwright test e2e/i18n.spec.js`.
