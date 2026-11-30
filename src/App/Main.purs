-- | Server entry point — MPA with prefetch warmth (ADR-021).
-- |
-- | Every response is a complete document rendered by `purs-solid` (ADR-017)
-- | and hydrated by the same tree in the browser. Navigation is ordinary
-- | cross-document: a click is a document request, and `App.Layout.Prefetch`
-- | warms it on hover so the request is already in flight. There is no client
-- | router and no second render path.
-- |
-- | Routes for every language in `allLangs` (En, Fr, Pt): /en/*, /fr/*, /pt/*
module App.Main (main, detectLang, htmlOk) where

import Prelude

import App.Cache (PageCache, defaultTtlMs, insertDynamic, insertStatic, lookupDynamic, lookupStatic, mkPageCache)
import App.Config (Config, loadConfig)
import App.Env (getEnvMaybe)
import App.Error (AppError(..))
import App.Form (FormStatus, parseFormStatus)
import App.Migration (migrate, renderMigrationError)
import App.Page (pageRenderer)
import App.Html (Html)
import App.Layout.Head (chromeFor)
import App.Layout.Page (renderDocumentWith, renderErrorPage)
import App.Logger as Log
import App.Server as Server
import App.Sitemap (renderRobots, renderSitemap)
import Data.Array (head)
import Data.Either (Either(..))
import Data.I18n (Lang, defaultLang, parseLang)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe, isJust)
import Data.Route (Route(..), isStaticRoute, parseRoute, routeUrl)
import Data.String.Common (split, toLower)
import Data.String.Pattern (Pattern(..))
import Data.Tuple (Tuple(..))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)

-- ============================================================================
-- Router
-- ============================================================================

router :: Config -> PageCache -> Server.Request -> Aff Server.Response
router cfg cache { method, path, headers, query, nonce } = case method of
  Server.POST -> pure Server.notFound
  Server.GET -> handleGet cfg cache nonce headers query path
  Server.HEAD -> handleGet cfg cache nonce headers query path
  _ -> pure Server.methodNotAllowed

-- | Shared handler for GET and HEAD (identical except body stripping in Server).
handleGet :: Config -> PageCache -> String -> Map String String -> Map String String -> Array String -> Aff Server.Response
handleGet cfg cache nonce headers query path = case path of
  [] -> redirectRoot headers
  [ "healthz" ] -> pure $ Server.okText "text/plain" "ok"
  [ "robots.txt" ] -> pure $ Server.okTextRobots "text/plain; charset=utf-8" (renderRobots cfg.baseUrl)
  [ "sitemap.xml" ] -> pure $ Server.okTextPublic "application/xml; charset=utf-8" (renderSitemap cfg.baseUrl)
  _ -> case parseRoute path of
    Just { lang, route } -> handleRoute { cfg, cache, nonce, lang, route, headers, query }
    Nothing -> routeMiss404 cfg nonce (langFromPath path)

-- | 404 for a path that parses to no route.
-- |
-- | Always a complete document: with navigation being a document request
-- | (ADR-021), there is exactly one shape for a URL's response now. The
-- | previous "full document or patch, depending on a request header" split is
-- | gone with the retired transport (ADR-017).
routeMiss404 :: Config -> String -> Lang -> Aff Server.Response
routeMiss404 cfg nonce lang = do
  body <- liftEffect (renderErrorPage (chromeFor cfg.pohjolaDev) nonce lang 404)
  pure $ Server.htmlErrorResponse body [] (Server.errorStatusCode 404)

-- | Best-effort language for a route-miss 404: the path's leading segment
-- | wins when it carries a language prefix; unknown/prefixless paths fall
-- | back to the site default. Keeps the rendered error page in the user's
-- | language instead of silently re-languaging them on a typo.
langFromPath :: Array String -> Lang
langFromPath path = fromMaybe defaultLang $ head path >>= parseLang

-- | Everything a page render needs about the current request, bundled.
-- |
-- | Replaces the seven positional arguments `handleRoute`/`handleStatic`
-- | previously threaded. Request-scoped state now has one home, so a future
-- | cross-cutting concern (a session per ADR-002, say) becomes a field rather
-- | than an eighth positional argument at every call site.
type RequestCtx =
  { cfg :: Config
  , cache :: PageCache
  , nonce :: String
  , lang :: Lang
  , route :: Route
  , headers :: Map String String
  , query :: Map String String
  }

-- | `Vary: Accept-Language` — the root redirect is language-negotiated, and
-- | nothing else on a page response varies by request header: there is no
-- | header that switches a response from one document to a different shape.
varyHeader :: Tuple String String
varyHeader = Tuple "Vary" "Accept-Language"

statusFor :: RequestCtx -> Maybe FormStatus
statusFor ctx = Map.lookup "status" ctx.query >>= parseFormStatus

-- | HTML 200 with the same Cache-Control policy as full pages: statusful
-- | responses are never stored; others stay private, short-lived.
htmlOk :: Boolean -> Array (Tuple String String) -> String -> Server.Response
htmlOk statusful hdrs body =
  if statusful then Server.okWithNoStore hdrs body else Server.okWith hdrs body

fullPage :: RequestCtx -> Maybe FormStatus -> Html -> Aff Server.Response
fullPage ctx status html = do
  body <- liftEffect (renderDocumentWith (chromeFor ctx.cfg.pohjolaDev) status ctx.cfg.baseUrl ctx.nonce ctx.lang ctx.route html)
  pure $ htmlOk (isJust status) [ varyHeader ] body

-- | Log a page-render failure. Shared by both error paths so the log shape
-- | cannot drift between them.
logRenderFailure :: RequestCtx -> AppError -> Aff Unit
logRenderFailure ctx err =
  liftEffect $ Log.logErr "page-render-failed"
    [ Tuple "path" (routeUrl ctx.lang ctx.route), Tuple "error" (show err) ]

-- | Full-document error response. This block was previously copy-pasted at
-- | three sites in this module.
failurePage :: RequestCtx -> AppError -> Aff Server.Response
failurePage ctx err = do
  logRenderFailure ctx err
  body <- liftEffect (renderErrorPage (chromeFor ctx.cfg.pohjolaDev) ctx.nonce ctx.lang (errorStatus err))
  pure $ Server.htmlErrorResponse body [ varyHeader ] (Server.errorStatusCode (errorStatus err))

-- | Serve a route.
-- |
-- | Exhaustive over `Route` on purpose. The previous wildcard let a new route
-- | compile while silently inheriting static serving; naming every route forces
-- | a decision. This deliberately does NOT introduce a policy sum type — with
-- | one experimental streaming implementation and dynamically-cached routes
-- | that would be abstraction ahead of need, and exhaustiveness is the property
-- | actually wanted.
handleRoute :: RequestCtx -> Aff Server.Response
handleRoute ctx =
  if hasStatusQuery ctx then
    -- A form-status banner is per-request state. A cached body would drop it,
    -- and a cached body carrying it would show one visitor's banner to the
    -- next. This guard is uniform across every route: previously only the
    -- static path checked it, so PostDetail rendered the banner on a cache miss
    -- and silently dropped it on a hit — the same URL answering differently
    -- depending on cache warmth.
    freshPage ctx
  else if isStaticRoute ctx.route then
    cachedStaticPage ctx
  else
    cachedDynamicPage ctx

-- | True when the request carries a form-status banner query.
hasStatusQuery :: RequestCtx -> Boolean
hasStatusQuery ctx = Map.member "status" ctx.query

-- | Pure page cached per (route, lang) for the process lifetime.
cachedStaticPage :: RequestCtx -> Aff Server.Response
cachedStaticPage ctx = do
  result <- cachedInner ctx
  case result of
    Left err -> failurePage ctx err
    Right html -> fullPage ctx Nothing html

-- | Data-backed page cached under a TTL.
cachedDynamicPage :: RequestCtx -> Aff Server.Response
cachedDynamicPage ctx = do
  result <- cachedInnerDynamic ctx
  case result of
    Left err -> failurePage ctx err
    Right html -> fullPage ctx Nothing html

-- | Lookup or render+insert for static pages. Never caches `Left` errors: a
-- | transient failure must not become the page every later request gets.
cachedInner :: RequestCtx -> Aff (Either AppError Html)
cachedInner ctx = do
  mCached <- liftEffect $ lookupStatic ctx.cache.static ctx.route ctx.lang
  case mCached of
    Just html -> pure (Right html)
    Nothing -> do
      result <- pageRenderer ctx.cfg { status: Nothing } ctx.route ctx.lang
      case result of
        Left err -> pure (Left err)
        Right html -> do
          liftEffect $ insertStatic ctx.cache.static ctx.route ctx.lang html
          pure (Right html)

-- | Lookup or render+insert for dynamic pages. Never caches `Left` errors, for
-- | the same reason.
cachedInnerDynamic :: RequestCtx -> Aff (Either AppError Html)
cachedInnerDynamic ctx = do
  let key = dynamicCacheKey ctx
  mCached <- liftEffect $ lookupDynamic ctx.cache.dynamic key
  case mCached of
    Just html -> pure (Right html)
    Nothing -> do
      result <- pageRenderer ctx.cfg { status: Nothing } ctx.route ctx.lang
      case result of
        Left err -> pure (Left err)
        Right html -> do
          liftEffect $ insertDynamic ctx.cache.dynamic key html defaultTtlMs
          pure (Right html)

-- | Dynamic-cache key: the `(Route, Lang)` pair itself.
-- |
-- | Previously a rendered string (`show route <> ":" <> show lang`), which
-- | rested on `Show Route` being injective — a hand-written instance with
-- | nothing enforcing it. The tuple removes that assumption rather than
-- | testing it: `Ord Route` is derived, so distinct routes are distinct keys
-- | by construction and no encoding can collide.
dynamicCacheKey :: RequestCtx -> Tuple Route Lang
dynamicCacheKey ctx = Tuple ctx.route ctx.lang

-- | Render fresh, cache nothing.
freshPage :: RequestCtx -> Aff Server.Response
freshPage ctx = renderThen ctx (const (pure unit))

-- | Render the page, hand the Html to `store` (which may cache it), respond.
renderThen :: RequestCtx -> (Html -> Aff Unit) -> Aff Server.Response
renderThen ctx store = do
  result <- pageRenderer ctx.cfg { status: statusFor ctx } ctx.route ctx.lang
  case result of
    Left err -> failurePage ctx err
    Right html -> do
      store html
      fullPage ctx (statusFor ctx) html

-- | Map AppError to HTTP status code
errorStatus :: AppError -> Int
errorStatus = case _ of
  NotFound -> 404
  HttpStatusError _ -> 502
  DecodeError _ -> 500
  HttpError _ -> 500
  FfiError _ -> 500
  ResendError _ -> 500
  Unauthorized -> 401

-- ============================================================================
-- Root redirect — / → /fr or /en based on Accept-Language
-- ============================================================================

redirectRoot :: Map String String -> Aff Server.Response
redirectRoot headers =
  -- 302 (not 301): the language preference redirect must be re-evaluated,
  -- and caches must vary on Accept-Language.
  pure $ Server.redirectVary Server.Found (routeUrl lang Home) [ Tuple "Vary" "Accept-Language" ]
  where
  lang = detectLang $ fromMaybe "" $ Map.lookup "accept-language" headers

-- | Detect language from Accept-Language header.
-- | Parses the first token (before q-value and region suffix), delegates to
-- | `parseLang`. Falls back to `defaultLang` for unsupported languages.
-- | Example: "fr-FR,fr;q=0.9" → "fr-FR" → "fr" → Fr
detectLang :: String -> Lang
detectLang header = fromMaybe defaultLang do
  token <- head (split (Pattern ",") header)
  tag <- head (split (Pattern ";q=") token)
  prefix <- head (split (Pattern "-") (toLower tag))
  parseLang prefix

-- ============================================================================
-- Entry point
-- ============================================================================
--
-- POST /api/contact and /api/newsletter were the Contact page's form
-- submission target and Home's newsletter signup — both deleted in the
-- clean-sheet rebuild (see .scratch/clean-sheet-homepage/). The handling
-- they called into (App.Form's decode/honeypot logic, App.Email's send
-- functions) is untouched kernel, still directly tested by
-- test/FormSpec.purs; only the page-specific HTTP glue that had no page
-- left to serve it was removed. Reintroducing a form is a page-content
-- decision for whichever ticket wants one, not assumed here.

main :: Effect Unit
main = do
  cfg <- loadConfig
  migrateOnly <- getEnvMaybe "MIGRATE_ONLY"
  case migrateOnly of
    Just _ -> case cfg.databaseUrl of
      Nothing -> Log.logErr "migrate-no-db" [ Tuple "msg" "DATABASE_URL not set" ]
      Just url -> launchAff_ do
        result <- migrate url
        liftEffect $ case result of
          Left err -> Log.logErr "migrate-failed" [ Tuple "error" (renderMigrationError err) ]
          Right n -> Log.logInfo "migrate-ok" [ Tuple "applied" (show n) ]
    Nothing -> do
      case cfg.databaseUrl of
        Just url -> launchAff_ do
          result <- migrate url
          liftEffect case result of
            Left err -> Log.logErr "auto-migrate-failed" [ Tuple "error" (renderMigrationError err) ]
            Right n -> if n > 0 then Log.logInfo "auto-migrate-ok" [ Tuple "applied" (show n) ] else pure unit
        Nothing -> pure unit
      cache <- mkPageCache
      Server.serve cfg.port cfg.staticRoot (router cfg cache)
