-- | Server entry point — MPA architecture
-- |
-- | Server renders all HTML via the Html ADT, Alpine.js provides interactivity.
-- | Bilingual routes: /en/* and /fr/*
module App.Main (main, pageRenderer, detectLang) where

import Prelude

import App.Alpine (alpineRequestHeader)
import App.Cache (PageCache, insertDynamic, insertStatic, lookupDynamic, lookupStatic, mkPageCache)
import App.Config (Config, loadConfig)
import App.Email (ResendConfig, parseForm, sendContactEmail, sendNewsletterEmail)
import App.Env (getEnvMaybe)
import App.Error (AppError(..))
import App.Form (ContactSubmission(..), FormStatus(..), NewsletterSubmission(..), decodeContact, decodeNewsletter, formStatusQuery, parseFormStatus, apiContactPath, apiNewsletterPath)
import App.Migration (migrate, renderMigrationError)
import App.Features.About.Page as About
import App.Features.Contact.Page as Contact
import App.Features.Home.Page as Home
import App.Features.Legal.Page as Legal
import App.Features.Posts.Page as Posts
import App.Html (Html)
import App.Layout.Page (renderErrorPage, renderFragment, renderPage, renderShellClose, renderShellOpen)
import App.Logger as Log
import App.RateLimit (RateLimiter, RateLimitVerdict(..), checkRateLimit, mkRateLimiter)
import App.RoutePolicy (RoutePolicy(..), StreamSpec, cacheKeyFor, policyFor)
import App.Server as Server
import App.ServerBun (streamResponseImpl)
import App.Sitemap (renderRobots, renderSitemap)
import Data.Array (filter, head)
import Data.Either (Either(..))
import Data.I18n (Lang, defaultLang, parseLang)
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe, isNothing)
import Data.Route (Navigation(..), Route(..), navigationFor, parseRoute, routeUrl)
import Data.String.Common (split, toLower)
import Data.String.Pattern (Pattern(..))
import Data.Tuple (Tuple(..))
import Effect (Effect)
import Effect.Aff (Aff, launchAff_)
import Effect.Class (liftEffect)

-- ============================================================================
-- Router
-- ============================================================================

-- | Rate-limit gate for the two form POST endpoints. A `rateLimitMax` of 0
-- | disables limiting (local dev). Denials get a 429 with Retry-After equal
-- | to the current window's remaining lifetime (not a fresh full window) —
-- | telling a denied client to wait 60s when the window opens in 3s is wrong.
rateGate :: Config -> RateLimiter -> Server.Request -> Aff Server.Response -> Aff Server.Response
rateGate cfg limiter request next =
  if cfg.rateLimitMax <= 0 then next
  else do
    verdict <- liftEffect $ checkRateLimit limiter cfg.rateLimitMax cfg.rateLimitWindowMs request.ip
    case verdict of
      Allowed -> next
      Denied retryAfterMs -> do
        liftEffect $ Log.logWarn "rate-limited" [ Tuple "rid" request.id, Tuple "ip" request.ip ]
        pure $ Server.tooManyRequests (retryAfterMs / 1000.0)

-- | Everything a page render needs about the current request, bundled.
-- |
-- | Replaces the seven positional arguments `handleRoute`/`handleStatic`
-- | previously threaded (Config, PageCache, nonce, Lang, Route, headers,
-- | query). This is the server-side analogue of naming the model: request-scoped
-- | state has one home, so a new cross-cutting concern (a session per ADR-002,
-- | say) is a field rather than an eighth positional argument at every call
-- | site.
type RequestCtx =
  { cfg :: Config
  , cache :: PageCache
  , nonce :: String
  , lang :: Lang
  , route :: Route
  , headers :: Map String String
  , query :: Map String String
  }

router :: Config -> RateLimiter -> PageCache -> Server.Request -> Aff Server.Response
router cfg limiter cache request@{ method, path, headers, body, query, nonce } = case method of
  Server.POST -> case path of
    _ | path == filter (not <<< eq "") (split (Pattern "/") apiContactPath) -> rateGate cfg limiter request (handleContact cfg request.id headers body)
    _ | path == filter (not <<< eq "") (split (Pattern "/") apiNewsletterPath) -> rateGate cfg limiter request (handleNewsletter cfg request.id headers body)
    _ -> pure Server.notFound
  Server.GET -> handleGet cfg cache nonce headers query path
  Server.HEAD -> handleGet cfg cache nonce headers query path
  _ -> pure Server.methodNotAllowed

-- | Shared handler for GET and HEAD (identical except body stripping in Server).
handleGet :: Config -> PageCache -> String -> Map String String -> Map String String -> Array String -> Aff Server.Response
handleGet cfg cache nonce headers query path = case path of
  [] -> redirectRoot headers
  [ "healthz" ] -> pure $ Server.okText "text/plain" "ok"
  [ "robots.txt" ] -> pure $ Server.okText "text/plain" (renderRobots cfg.baseUrl)
  [ "sitemap.xml" ] -> pure $ Server.okText "application/xml" (renderSitemap cfg.baseUrl)
  _ -> case parseRoute path of
    Just { lang, route } -> handleRoute { cfg, cache, nonce, lang, route, headers, query }
    Nothing -> pure $ Server.htmlResponse (renderErrorPage nonce (langFromPath path) 404) [] 404

-- | Best-effort language for a route-miss 404: the path's leading segment
-- | wins when it carries a language prefix; unknown/prefixless paths fall
-- | back to the site default. Keeps the rendered error page in the user's
-- | language instead of silently re-languaging them on a typo.
langFromPath :: Array String -> Lang
langFromPath path = fromMaybe defaultLang (head path >>= parseLang)

-- | Select the correct page renderer for a route.
-- | Static pages use `staticPage` (pure Html, no error path).
-- | Data-backed pages (Posts) fetch via Aff and may return `Left AppError`.
pageRenderer :: Config -> Route -> Lang -> Aff (Either AppError Html)
pageRenderer cfg route lang = case route of
  Home -> Home.render lang
  About -> About.render lang
  Contact -> Contact.render lang
  Legal -> Legal.render lang
  PostList -> Posts.renderList cfg lang
  PostDetail id -> Posts.renderDetail cfg lang id

-- | Serve a route.
-- |
-- | One interpreter over `RoutePolicy` — the policy (App.RoutePolicy) decides
-- | caching and streaming; this function decides nothing. Adding a route adds
-- | no branch here, which is the whole point: the previous version was a
-- | three-deep `case`/`if` tree where a new route silently inherited whatever
-- | the fallthrough happened to do.
-- |
-- | A fragment request is honoured only for a `Fragment` route. A
-- | `FullDocument` route is served whole even when a fragment is asked for, so
-- | a hand-written `?_frag=1` cannot strip a route of the full-document
-- | navigation its browser lifecycle depends on (ADR-010).
handleRoute :: RequestCtx -> Aff Server.Response
handleRoute ctx =
  if isFragmentRequest ctx.headers ctx.query && navigationFor ctx.route == Fragment then
    handleFragment ctx
  else if hasStatusQuery ctx then
    -- A form-status banner is per-request state: a cached body would drop it,
    -- and caching a body that carries it would show one visitor's banner to
    -- the next. Either way the answer is a fresh render.
    freshPage ctx
  else case policyFor ctx.route of
    StaticCached -> cachedStaticPage ctx
    DynamicCached ttlMs -> cachedDynamicPage ctx ttlMs
    Streamed spec -> streamPage ctx spec
    Uncached -> freshPage ctx

-- | The single failure path for page rendering: log with the route, answer the
-- | mapped status with the branded error page. This block was previously
-- | copy-pasted at four sites in this module.
renderFailure :: RequestCtx -> AppError -> Aff Server.Response
renderFailure ctx err = do
  liftEffect $ Log.logErr "page-render-failed"
    [ Tuple "path" (routeUrl ctx.lang ctx.route), Tuple "error" (show err) ]
  pure $ Server.htmlResponse (renderErrorPage ctx.nonce ctx.lang (errorStatus err)) [] (errorStatus err)

-- | A full-document response. `Vary: x-alpine-request` because the same URL
-- | answers a full page or a fragment depending on that header — without it a
-- | cache would serve a bare fragment as a whole document.
fullPage :: RequestCtx -> Maybe FormStatus -> Html -> Server.Response
fullPage ctx status html =
  Server.okWith [ Tuple "Vary" alpineRequestHeader ]
    (renderPage ctx.cfg.baseUrl ctx.nonce ctx.lang ctx.route status html)

statusFor :: RequestCtx -> Maybe FormStatus
statusFor ctx = Map.lookup "status" ctx.query >>= parseFormStatus

hasStatusQuery :: RequestCtx -> Boolean
hasStatusQuery ctx = Map.member "status" ctx.query

-- | Render the page, hand the Html to `store` (which may cache it), respond.
-- | The one place a page-render failure becomes a response.
renderThen :: RequestCtx -> (Html -> Aff Unit) -> Aff Server.Response
renderThen ctx store = do
  result <- pageRenderer ctx.cfg ctx.route ctx.lang
  case result of
    Left err -> renderFailure ctx err
    Right html -> do
      store html
      pure $ fullPage ctx (statusFor ctx) html

freshPage :: RequestCtx -> Aff Server.Response
freshPage ctx = renderThen ctx (const (pure unit))

cachedStaticPage :: RequestCtx -> Aff Server.Response
cachedStaticPage ctx = do
  mCached <- liftEffect $ lookupStatic ctx.cache.static ctx.route ctx.lang
  case mCached of
    Just html -> pure $ fullPage ctx Nothing html
    Nothing -> renderThen ctx \html ->
      liftEffect $ insertStatic ctx.cache.static ctx.route ctx.lang html

cachedDynamicPage :: RequestCtx -> Number -> Aff Server.Response
cachedDynamicPage ctx ttlMs = do
  let key = cacheKeyFor ctx.lang ctx.route
  mCached <- liftEffect $ lookupDynamic ctx.cache.dynamic key
  case mCached of
    Just html -> pure $ fullPage ctx Nothing html
    Nothing -> renderThen ctx \html ->
      liftEffect $ insertDynamic ctx.cache.dynamic key html ttlMs

-- | Stream a route: the shell (head, CSS, nav) reaches the browser before
-- | upstream data resolves. The ReadableStream is built by the FFI
-- | (`streamResponseImpl`) and populated in the JS event loop — no forked Aff
-- | fiber, because the Aff scheduler does not resume forked fibers reliably on
-- | Bun (ADR-007). The PS side contributes only pure synchronous renderers,
-- | supplied by the route's `StreamSpec`.
-- |
-- | The status is committed with the shell, so a streamed route cannot answer
-- | 404/500 from its data — see GUARANTEES clause 9.
streamPage :: RequestCtx -> StreamSpec -> Aff Server.Response
streamPage ctx spec = do
  stream <- liftEffect $ streamResponseImpl
    (spec.url ctx.cfg)
    (spec.content ctx.lang)
    (renderShellOpen ctx.cfg.baseUrl ctx.nonce ctx.lang ctx.route)
    (renderShellClose ctx.nonce ctx.lang ctx.route)
  pure $ Server.streamResponse stream

-- | Alpine AJAX fragment — nav + content only, no document shell.
handleFragment :: RequestCtx -> Aff Server.Response
handleFragment ctx = do
  result <- pageRenderer ctx.cfg ctx.route ctx.lang
  case result of
    Left err -> renderFailure ctx err
    Right html ->
      pure $ Server.okWith [ Tuple "Vary" alpineRequestHeader ]
        (renderFragment ctx.lang ctx.route html)

-- | A fragment request is either an Alpine AJAX navigation (x-alpine-request
-- | header) or a prefetch of a ?_frag=1 URL. Both return the same fragment.
isFragmentRequest :: Map String String -> Map String String -> Boolean
isFragmentRequest headers query =
  Map.lookup alpineRequestHeader headers == Just "true" || Map.lookup "_frag" query == Just "1"

-- | Map AppError to HTTP status code
errorStatus :: AppError -> Int
errorStatus = case _ of
  NotFound -> 404
  HttpStatusError _ -> 502
  DecodeError _ -> 500
  HttpError _ -> 500
  FfiError _ -> 500
  ResendError _ -> 500

-- ============================================================================
-- Root redirect — / → /fr or /en based on Accept-Language
-- ============================================================================

redirectRoot :: Map String String -> Aff Server.Response
redirectRoot headers =
  -- 302 (not 301): the language preference redirect must be re-evaluated,
  -- and caches must vary on Accept-Language.
  pure $ Server.redirectVary 302 (routeUrl lang Home) [ Tuple "Vary" "Accept-Language" ]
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
-- POST handlers
-- ============================================================================

-- | Detect language from form body (hidden `lang` field), fall back to default.
formLang :: String -> Lang
formLang bodyStr = fromMaybe defaultLang (parseForm bodyStr "lang" >>= parseLang)

-- | Same-origin gate for form POSTs. If an Origin header is present, it must
-- | match our deployed origin exactly. Absent header (curl, no-JS, privacy
-- | tools) is allowed — CSRF risk without Origin is handled by the honeypot
-- | and redirect-only responses (no body, no side effects beyond email).
sameOriginOk :: Config -> Map String String -> Boolean
sameOriginOk cfg headers = case Map.lookup "origin" headers of
  Nothing -> true
  Just origin -> origin == cfg.baseUrl

-- | Success redirect back to the referring form, with banner status query.
redirectStatus :: Lang -> Route -> FormStatus -> Aff Server.Response
redirectStatus lang route status =
  pure $ Server.redirect 303 (routeUrl lang route <> "?status=" <> formStatusQuery status)

-- | Build a ResendConfig from the app config when the API key is present.
resendConfig :: Config -> Maybe ResendConfig
resendConfig cfg = (\apiKey -> { apiKey, from: cfg.emailFrom, to: cfg.emailTo }) <$> cfg.resendApiKey

handleContact :: Config -> String -> Map String String -> Aff String -> Aff Server.Response
handleContact cfg rid headers body =
  if not (sameOriginOk cfg headers) then do
    liftEffect $ Log.logWarn "form-rejected" [ Tuple "rid" rid, Tuple "reason" "origin" ]
    pure Server.notFound
  else do
    bodyStr <- body
    let lang = formLang bodyStr
    case decodeContact bodyStr of
      HoneypotHit -> do
        liftEffect $ Log.logWarn "form-rejected" [ Tuple "rid" rid, Tuple "reason" "honeypot" ]
        redirectStatus lang Contact FormSuccess
      InvalidContact -> redirectStatus lang Contact FormError
      SubmitContact contactForm -> case resendConfig cfg of
        Nothing -> do
          liftEffect $ Log.logWarn "email-not-configured" [ Tuple "rid" rid, Tuple "form" "contact" ]
          redirectStatus lang Contact FormError
        Just rc -> do
          result <- sendContactEmail rc { name: contactForm.name, email: contactForm.email, message: contactForm.message }
          case result of
            Right _ -> redirectStatus lang Contact FormSuccess
            Left err -> liftEffect (Log.logErr "email-failed" [ Tuple "rid" rid, Tuple "form" "contact", Tuple "error" (show err) ]) *> redirectStatus lang Contact FormError

handleNewsletter :: Config -> String -> Map String String -> Aff String -> Aff Server.Response
handleNewsletter cfg rid headers body =
  if not (sameOriginOk cfg headers) then do
    liftEffect $ Log.logWarn "form-rejected" [ Tuple "rid" rid, Tuple "reason" "origin" ]
    pure Server.notFound
  else do
    bodyStr <- body
    let lang = formLang bodyStr
    case decodeNewsletter bodyStr of
      NewsletterHoneypot -> do
        liftEffect $ Log.logWarn "form-rejected" [ Tuple "rid" rid, Tuple "reason" "honeypot" ]
        redirectStatus lang Home FormSubscribed
      InvalidNewsletter -> redirectStatus lang Home FormError
      SubmitNewsletter emailAddr -> case resendConfig cfg of
        Nothing -> do
          liftEffect $ Log.logWarn "email-not-configured" [ Tuple "rid" rid, Tuple "form" "newsletter" ]
          redirectStatus lang Home FormError
        Just rc -> do
          result <- sendNewsletterEmail rc emailAddr
          case result of
            Right _ -> redirectStatus lang Home FormSubscribed
            Left err -> liftEffect (Log.logErr "email-failed" [ Tuple "rid" rid, Tuple "form" "newsletter", Tuple "error" (show err) ]) *> redirectStatus lang Home FormError

-- ============================================================================
-- Entry point
-- ============================================================================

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
      limiter <- mkRateLimiter
      cache <- mkPageCache
      when (isNothing cfg.resendApiKey) $ Log.logWarn "resend-key-missing" [ Tuple "msg" "contact/newsletter forms will return status=error" ]
      Server.serve cfg.port cfg.staticRoot (router cfg limiter cache)
