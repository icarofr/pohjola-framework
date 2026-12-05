-- | Static export CLI (`make export-static`) — prerenders every static
-- | route, in every language, to a plain HTML file for hosting with no
-- | server at all (GitHub Pages, any plain file host).
-- |
-- | This is a JS-enabled export: the hydrated client bundle and the nonced
-- | Speculation Rules block are in the markup unchanged, so a visitor gets the
-- | same document the live server would send, only prerendered.
-- |
-- | Because navigation is a document request (ADR-021), there is nothing to
-- | degrade: a click asks the host for the next prerendered file, which is
-- | exactly what a file host is good at. No event stream, no patch protocol,
-- | no client router to keep alive without a server behind it.
-- |
-- | Known, accepted gap: prefetch warmth degrades. The live server's
-- | `private, max-age=10` is what lets a hover-prefetched document be reused
-- | by the click that follows it; a static host decides its own cache headers,
-- | so the rules still fire (harmless) but the reuse window is the host's, not
-- | ours. See `App.Layout.Prefetch` for the mechanism this leans on.
-- |
-- | Known, accepted gap: `robots.txt` loses the live server's `no-store`
-- | safety latch (`App.Server.okTextRobots` — an operator-facing emergency
-- | Disallow must propagate immediately, never ride a cached response) once
-- | baked into a static file here. Changing it after export means a fresh
-- | `make export-static` plus a real redeploy, not an instant header flip.
-- | A static host was never going to offer a dynamic no-store response, so
-- | this is named rather than worked around.
-- |
-- | Known, accepted gap: the CSP nonce is generated once per export run
-- | and baked identically into every file, not freshly per request the way
-- | the live server's is. A shared nonce across a whole static site is a
-- | real reduction from the live server's per-request guarantee, but is
-- | the only nonce a build-time export can produce at all — there is no
-- | request to generate one against. Solid's value-boundary escaping — the
-- | unescaped-HTML prop is banned in `src/` — remains the primary XSS defense
-- | either way (see ADR-001, ADR-017); this CSP is defense-in-depth on top of
-- | it, same as the live server.
-- |
-- | Load-bearing constraint: every internal link (`Data.Route.routeUrl`) is
-- | root-relative (`/en/about`), because the live server is always mounted
-- | at a domain root. A GitHub Pages *project* site with no custom domain
-- | is served from `https://user.github.io/repo-name/` instead -- every
-- | link would be missing the `/repo-name` prefix and 404. This export does
-- | not rewrite the whole routing system to carry an arbitrary path prefix
-- | (a much larger, riskier change than this command). Use a custom domain
-- | (`--domain=`, below, writes the `CNAME` file GitHub Pages expects) or a
-- | `<user>.github.io` root repo -- both serve from the domain root, which
-- | is the one assumption this whole codebase already makes.
module App.Cli.ExportStatic (main) where

import Prelude

import App.Bun (randomBase64, writeTextFile, getArgs)
import App.Config (Config, parseBoolConfig)
import App.Env (getEnvDefault)
import App.Layout.Head (Chrome, chromeForConfig)
import App.Layout.Page (renderDocumentExtraHeadWith)
import App.Page (pageRenderer)
import App.Server (cspWithNonce)
import App.Sitemap (renderRobots, renderSitemap)
import Data.Array (uncons)
import Data.Either (Either(..))
import Data.Email (defaultEmailAddress)
import Data.Foldable (for_)
import Data.I18n (Lang, defaultLang)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..), allLangs, routeUrl, staticRoutes)
import Data.String (Pattern(..), contains, drop)
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)
import Effect.Console as Console
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.JSX as JSX

type CliArgs = { baseUrl :: String, outDir :: String, domain :: Maybe String }

-- | Which chrome exported documents use.
-- |
-- | The static export has no dev server, so the only axis that varies is the
-- | View Transitions flag -- and it reads the *same* `VIEW_TRANSITIONS` env var
-- | and the *same* parser as the live server. Two mechanisms for one flag is
-- | how a static build and a server end up disagreeing about what is shipped.
exportChrome :: Boolean -> Chrome
exportChrome = chromeForConfig <<< { pohjolaDev: false, viewTransitions: _ }

defaultBaseUrl :: String
defaultBaseUrl = "https://example.github.io"

defaultOutDir :: String
defaultOutDir = "dist-static"

parseCliArgs :: Array String -> CliArgs
parseCliArgs rawArgs =
  parseNext rawArgs { baseUrl: defaultBaseUrl, outDir: defaultOutDir, domain: Nothing }
  where
  parseNext :: Array String -> CliArgs -> CliArgs
  parseNext args acc = case uncons args of
    Nothing -> acc
    Just { head, tail } ->
      if contains (Pattern "--base-url=") head then
        parseNext tail (acc { baseUrl = drop 11 head })
      else if contains (Pattern "--out=") head then
        parseNext tail (acc { outDir = drop 6 head })
      else if contains (Pattern "--domain=") head then
        parseNext tail (acc { domain = Just (drop 9 head) })
      else
        parseNext tail acc

-- | `pageRenderer`'s `Config` param is unused by every static route today
-- | (see App.Main's own comment on that parameter) -- this exists only to
-- | satisfy the type, not because the static export needs real config.
stubConfig :: Config
stubConfig =
  { port: 0
  , staticRoot: "dist"
  , baseUrl: "https://example.com"
  , resendApiKey: Nothing
  , emailFrom: defaultEmailAddress "noreply@example.com"
  , emailTo: defaultEmailAddress "contact@example.com"
  , postsApiBase: ""
  , rateLimitMax: 0
  , rateLimitWindowMs: 60000.0
  , databaseUrl: Nothing
  , secureCookies: true
  , pohjolaDev: false
  -- The static export reads `VIEW_TRANSITIONS` itself (see `runExportStatic`);
  -- this stub exists only to satisfy `pageRenderer`'s unused parameter.
  , viewTransitions: false
  }

-- | The CSP `<meta>` tag itself, composed as `JSX` -- a static file has no
-- | server to send the header from, so it goes in the markup instead.
-- | Reuses `cspWithNonce` so the policy string has one source of truth
-- | with the live server. Passed to `renderDocumentExtraHead`, not spliced
-- | into already-rendered output: string surgery on rendered HTML is
-- | fragile (a literal `<head>` match breaks the moment `renderHead` ever
-- | gains an attribute), where composing through the same `JSX` tree
-- | `renderDocument` itself builds cannot silently stop matching.
cspMetaTag :: String -> JSX
cspMetaTag nonce =
  H.meta { httpEquiv: "Content-Security-Policy", content: cspWithNonce nonce }

-- | Directory-style output path so both `/en/about` and `/en/about/`
-- | resolve (the common static-host convention: a request for a directory
-- | serves its `index.html`).
routeFilePath :: String -> Lang -> Route -> String
routeFilePath outDir lang route = outDir <> routeUrl lang route <> "/index.html"

exportPage :: Boolean -> String -> String -> String -> Lang -> Route -> Aff Unit
exportPage viewTransitionsOn baseUrl outDir nonce lang route = do
  result <- pageRenderer stubConfig { status: Nothing } route lang
  case result of
    Left err ->
      liftEffect $ Console.error ("✘ " <> routeUrl lang route <> ": " <> show err)
    Right html -> do
      document <- liftEffect
        ( renderDocumentExtraHeadWith
            (exportChrome viewTransitionsOn)
            Nothing
            (cspMetaTag nonce)
            baseUrl
            nonce
            lang
            route
            html
        )
      writeOrLog (routeFilePath outDir lang route) document

-- | Client-side redirect to the default language's home page -- `Route`
-- | has no notion of a bare "/", so there is no rendered page to serve
-- | there directly; this is the static-export equivalent of the live
-- | server's Accept-Language-based `redirectRoot`, minus the content
-- | negotiation a static file can't do.
-- |
-- | Composed through `renderShell`, not a fourth hand-built doctype/html
-- | skeleton: this used to bypass every document-shell seam entirely,
-- | which is exactly why it was the one exported page with no `lang`
-- | attribute and no CSP meta tag at all.
rootRedirectHtml :: Boolean -> String -> String -> Aff String
rootRedirectHtml viewTransitionsOn baseUrl nonce = do
  liftEffect
    ( renderDocumentExtraHeadWith
        (exportChrome viewTransitionsOn)
        Nothing
        (JSX.fragment [])
        baseUrl
        nonce
        defaultLang
        Home
        bodyContent
    )
  where
  target = routeUrl defaultLang Home
  bodyContent =
    H.p {}
      [ JSX.text "Redirecting to "
      , H.a { href: target } [ JSX.text target ]
      , JSX.text "…"
      ]

writeOrLog :: String -> String -> Aff Unit
writeOrLog path content = do
  writeRes <- writeTextFile path content
  case writeRes of
    Left err -> liftEffect $ Console.error ("✘ " <> path <> ": " <> err)
    Right _ -> liftEffect $ Console.log ("✓ " <> path)

runExportStatic :: Aff Unit
runExportStatic = do
  argsList <- liftEffect getArgs
  let cli = parseCliArgs argsList
  nonce <- liftEffect $ randomBase64 18
  -- One read, shared by every exported page: the flag cannot be on for
  -- /en/about and off for the root redirect.
  viewTransitionsRaw <- liftEffect $ getEnvDefault "VIEW_TRANSITIONS" ""
  viewTransitionsOn <- liftEffect $ parseBoolConfig "VIEW_TRANSITIONS" viewTransitionsRaw false
  for_ allLangs \lang ->
    for_ staticRoutes \route ->
      exportPage viewTransitionsOn cli.baseUrl cli.outDir nonce lang route
  redirect <- rootRedirectHtml viewTransitionsOn cli.baseUrl nonce
  writeOrLog (cli.outDir <> "/index.html") redirect
  writeOrLog (cli.outDir <> "/robots.txt") (renderRobots cli.baseUrl)
  writeOrLog (cli.outDir <> "/sitemap.xml") (renderSitemap cli.baseUrl)
  writeOrLog (cli.outDir <> "/.nojekyll") ""
  case cli.domain of
    Just domain -> writeOrLog (cli.outDir <> "/CNAME") domain
    Nothing -> pure unit
  liftEffect $ Console.log ("Static export complete: " <> cli.outDir <> " (base URL " <> cli.baseUrl <> ")")

main :: Effect Unit
main = launchAff_ runExportStatic
