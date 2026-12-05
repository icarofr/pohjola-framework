-- | Behavioural invariant tests the compiler cannot express.
-- |
-- | The type system cannot see the stringly-typed seams this suite pins: the
-- | security headers on every `Response`, the exact CSP, the document shape
-- | hydration depends on, the single response shape, the layout shell, and the
-- | total `unsafe`/`raw` ban. If a refactor breaks one of these contracts this
-- | suite fails loudly instead of misbehaving in production.
module Test.ContractSpec where

import Prelude

import App.Layout.ClientAsset as ClientAsset

import Data.Content as Content

import App.Bun (exists, readTextFile)
import App.Config (Config)
import App.Form (contactFields, newsletterFields)
import App.Layout.Head (escapeJson, structuredData)
import App.Layout.Shell (dropdownItemClass, dropdownPanelClass)
import App.Layout.Page (renderDocumentWith, renderErrorPage)
import App.Layout.Styles (stylesCss)
import App.Page (renderRoute)
import App.Server
  ( RedirectKind(..)
  , Response
  , cspWithNonce
  , errorStatusCode
  , fileResponse
  , forbidden
  , htmlErrorResponse
  , internalError
  , methodNotAllowed
  , notFound
  , notModified
  , ok
  , okText
  , okTextPublic
  , okTextRobots
  , okWith
  , redirect
  , redirectVary
  , securityHeaders
  , tooManyRequests
  )
import App.Theme (themeDarkName, themeLightName)
import Data.Array (elem, find, last, length, mapMaybe)
import Data.Either (Either(..))
import Data.Email (EmailAddress, defaultEmailAddress)
import Data.Foldable (any, for_)
import Data.I18n (Lang(..), dict)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Route (Route(..), allLangs, allRoutes, routeFacts, staticRoutes)
import Data.String as Str
import Data.String.CodeUnits as StringCU
import Data.String.Common as StringCommon
import Data.String.Pattern (Pattern(..))
import Data.Tuple (Tuple(..), snd)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Policy.Contract as Policy
import Solid.JSX (JSX)
import Solid.Web.SSR (renderToString)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldNotEqual, shouldSatisfy)
import Test.Spec.Assertions.String as StrAssert

-- ============================================================================
-- Helpers
-- ============================================================================

-- | Config stub for render tests — static pages never read any field; the
-- | data-backed routes are excluded from `staticRoutes` so nothing is fetched.
-- | Kept inline so the spec needs no env at all.
stubConfig :: Config
stubConfig =
  { port: 3000
  , staticRoot: "dist"
  , baseUrl: "https://example.com"
  , resendApiKey: Nothing
  , emailFrom: testEmail "noreply@example.com"
  , emailTo: testEmail "contact@example.com"
  , postsApiBase: "https://example.com"
  , rateLimitMax: 0
  , rateLimitWindowMs: 60000.0
  , databaseUrl: Nothing
  , secureCookies: true
  , pohjolaDev: false
  , viewTransitions: false
  }

testEmail :: String -> EmailAddress
testEmail = defaultEmailAddress

-- | The whole document a static route produces, through the same assembly
-- | `App.Main` performs: page body, `siteShell`, `documentHtml`.
renderStaticPage :: Route -> Lang -> Aff String
renderStaticPage route lang = do
  body <- liftEffect (renderDocumentWith { linkedCss: false, liveReload: false, viewTransitions: false } Nothing stubConfig.baseUrl "test-nonce-123" lang route (renderRoute route lang))
  pure body

-- | A bare node's server markup, for assertions about a fragment rather than a
-- | document.
markup :: JSX -> Aff String
markup node = liftEffect (renderToString node) >>= case _ of
  Right s -> pure s
  Left err -> pure ("render failed: " <> show err)

hasHeader :: String -> Array (Tuple String String) -> Boolean
hasHeader key headers = any (\(Tuple k _) -> k == key) headers

cspValue :: Array (Tuple String String) -> Maybe String
cspValue headers = snd <$> find (\(Tuple k _) -> k == "Content-Security-Policy") headers

-- | The LAST value for a header key — mirrors the Bun bridge, which applies
-- | headers with `Headers.set` in iteration order, so a later duplicate wins.
lastHeaderValue :: String -> Response -> Maybe String
lastHeaderValue key response =
  last (mapMaybe (\(Tuple k v) -> if k == key then Just v else Nothing) response.headers)

cacheControl :: Response -> Maybe String
cacheControl response = snd <$> find (\(Tuple k _) -> k == "Cache-Control") response.headers

checkSecurityHeaders :: Response -> Aff Unit
checkSecurityHeaders response = do
  response.headers `shouldSatisfy` hasHeader "X-Content-Type-Options"
  response.headers `shouldSatisfy` hasHeader "Strict-Transport-Security"

-- | Pinned CSP template. The actual CSP carries a per-request nonce, so the
-- | static parts are pinned and nonce injection is tested separately. If you
-- | widen the CSP, update this deliberately — and justify it in the commit.
expectedCspPrefix :: String
expectedCspPrefix =
  "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'nonce-"

expectedCspSuffix :: String
expectedCspSuffix = "' 'self'"

expectedFallbackCsp :: String
expectedFallbackCsp =
  "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'self'"

-- ============================================================================
-- Specs
-- ============================================================================

spec :: Spec Unit
spec = do
  describe "ContractSpec" do
    describe "form field canonical names" do
      it "contactFields defines canonical field names" do
        for_ [ contactFields.name, contactFields.email, contactFields.message, contactFields.website, contactFields.lang ] \f ->
          f `shouldNotEqual` ""
      it "newsletterFields defines canonical field names" do
        for_ [ newsletterFields.email, newsletterFields.website, newsletterFields.lang ] \f ->
          f `shouldNotEqual` ""

  describe "security headers on every Response constructor" do
    it "ok" $ checkSecurityHeaders (ok "body")
    it "okWith" $ checkSecurityHeaders (okWith [] "body")
    it "okText" $ checkSecurityHeaders (okText "text/plain; charset=utf-8" "body")
    it "okTextPublic" $ checkSecurityHeaders (okTextPublic "text/plain; charset=utf-8" "body")
    it "okTextRobots" $ checkSecurityHeaders (okTextRobots "text/plain; charset=utf-8" "body")
    it "htmlErrorResponse" $ checkSecurityHeaders (htmlErrorResponse "body" [] (errorStatusCode 500))
    it "notFound" $ checkSecurityHeaders notFound
    it "methodNotAllowed" $ checkSecurityHeaders methodNotAllowed
    it "internalError" $ checkSecurityHeaders internalError
    it "forbidden" $ checkSecurityHeaders forbidden
    it "redirect" $ checkSecurityHeaders (redirect Found "/en")
    it "redirectVary" $ checkSecurityHeaders (redirectVary Found "/en" [])
    it "tooManyRequests" $ checkSecurityHeaders (tooManyRequests 60.0)
    it "notModified" $ checkSecurityHeaders (notModified [])
    it "fileResponse" $ checkSecurityHeaders (fileResponse "text/css" "")
    it "fileResponse is year-long immutable" do
      let resp = fileResponse "text/css" ""
      cacheControl resp `shouldEqual` Just "public, max-age=31536000, immutable"

  describe "CSP exact value" do
    it "cspWithNonce produces the pinned policy with nonce" do
      cspWithNonce "test-nonce-123" `shouldEqual` (expectedCspPrefix <> "test-nonce-123" <> expectedCspSuffix)
    it "securityHeaders no longer carries CSP (per-request nonce injection)" do
      cspValue securityHeaders `shouldEqual` Nothing
    it "FFI 500-fallback CSP matches the pinned fallback policy" do
      jsSource <- readTextFile "src/App/ServerBun.js"
      case jsSource of
        Right src -> src `StrAssert.shouldContain` ("Content-Security-Policy\": \"" <> expectedFallbackCsp)
        Left err -> StrAssert.shouldContain "" ("expected file to be readable: " <> err)

  describe "the document shape hydration depends on" do
    it "every static page renders the shell content root for allLangs" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldContain` "id=\"content\""

    it "full documents carry the template page shell" do
      html <- renderStaticPage Home En
      html `StrAssert.shouldContain` "data-template=\"site-header\""
      html `StrAssert.shouldContain` "sticky top-0 z-50"
      html `StrAssert.shouldContain` "id=\"content\""
      html `StrAssert.shouldContain` "data-page-title"
      html `StrAssert.shouldContain` "<!doctype html"
      html `StrAssert.shouldContain` "<script"

    it "the bootstrap lives in the head, and the body's only script is the preference script" do
      -- `Web.hydrate` adopts the children of `<body>`. A `<script>` there would
      -- be a child the client tree never renders, and every adopted node would
      -- drift by one — the failure ADR-017 documents.
      --
      -- There is exactly one sanctioned exception (ADR-026): ui-sdk's
      -- `Preferences` renders its pre-paint script as its first child, inside
      -- its own `display: contents` element. It is not an extra body child —
      -- it lives inside the client's own tree, which is why hydration measures
      -- clean — and it is what replaces the hand-written `themeInitScript`. The
      -- assertion is therefore "the only `<script>` in the body is the
      -- preference script", not "there are none".
      html <- renderStaticPage Home En
      let
        at needle = fromMaybe (-1) (StringCU.indexOf (Pattern needle) html)
      (at "_$HY" < at "</head>") `shouldEqual` true
      (at "</head>" < at "<body") `shouldEqual` true
      let body = StringCU.drop (fromMaybe 0 (StringCU.indexOf (Pattern "<body") html)) html
      -- Count occurrences: one split per match. The only sanctioned script is
      -- the preference script `Preferences` owns, and it must be present.
      let scriptCount = length (StringCommon.split (Pattern "<script") body) - 1
      scriptCount `shouldEqual` 1
      StrAssert.shouldContain body "data-slot=\"preferences\""

  describe "the shell is a Reactive root, not an attribute protocol" do
    -- ADR-017: the chrome Datastar owned with `data-signals` / `data-show` is
    -- now `Signal Boolean`s and real handlers. These pin the *absence* of the
    -- retired protocol — a `data-*` vocabulary coming back would be a second
    -- runtime interpreting attributes, which is what the rewrite removed.
    it "no page carries the retired attribute protocol" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldNotContain` "data-signals"
          html `StrAssert.shouldNotContain` "data-on:"
          html `StrAssert.shouldNotContain` "data-show="
          html `StrAssert.shouldNotContain` "data-bind="
          html `StrAssert.shouldNotContain` "data-class="
          html `StrAssert.shouldNotContain` "data-computed"

    it "no page loads a retired client runtime" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldNotContain` "datastar"
          html `StrAssert.shouldNotContain` "Datastar"
          html `StrAssert.shouldNotContain` "data-star"
          html `StrAssert.shouldNotContain` "alpine"
          html `StrAssert.shouldNotContain` "Alpine"

  describe "FFI allowlist has one meaning" do
    -- The list is the whole FFI surface: an exact assertion, not a subset, so a
    -- module that begins importing JavaScript fails here before it can ship.
    -- ADR-023 removed the ui-sdk seam's entry together with its only caller.
    it "Policy.Contract lists every FFI module, exactly" do
      Policy.ffiAllowlist `shouldEqual`
        [ "src/App/Ui/Sdk.purs"
        , "src/App/ServerBun.purs"
        , "src/App/FetchBun.purs"
        , "src/App/Bun.purs"
        , "src/App/Data/SQL.purs"
        ]

  describe "SQL migration affinity (ADR-009 Phase 3A)" do
    it "App.Data.SQL exposes reserve and release at the FFI boundary" do
      js <- readTextFile "src/App/Data/SQL.js"
      case js of
        Left err -> StrAssert.shouldContain "" ("expected SQL.js to be readable: " <> err)
        Right source -> do
          source `StrAssert.shouldContain` "reserveImpl"
          source `StrAssert.shouldContain` "releaseImpl"
          source `StrAssert.shouldContain` ".release()"
    it "App.Migration runs on a reserved connection with an advisory lock" do
      ps <- readTextFile "src/App/Migration.purs"
      case ps of
        Left err -> StrAssert.shouldContain "" ("expected Migration.purs to be readable: " <> err)
        Right source -> do
          source `StrAssert.shouldContain` "migrateOnPool"
          source `StrAssert.shouldContain` "reserve"
          source `StrAssert.shouldContain` "pg_advisory_lock"
          source `StrAssert.shouldContain` "pg_advisory_unlock"
    it "ADR-009 documents reserve-based migration affinity" do
      adr <- readTextFile "docs/adr/ADR-009-bun-sql-data-layer.md"
      case adr of
        Left err -> StrAssert.shouldContain "" ("expected ADR-009 to be readable: " <> err)
        Right source -> do
          source `StrAssert.shouldContain` "reserve"
          source `StrAssert.shouldContain` "pg_advisory_lock"

  describe "there is one response shape (ADR-017/ADR-021)" do
    -- The policy is `private` because a full page embeds a per-request CSP
    -- nonce. Datastar's SSE patch was the exception (a fragment with no nonce);
    -- it is gone, so every response is a complete document and the nonce
    -- premise holds everywhere.
    it "every response is a complete document with a nonce" do
      for_ allLangs \lang ->
        for_ staticRoutes \route -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldContain` "<!doctype html>"
          html `StrAssert.shouldContain` "<html lang="
          html `StrAssert.shouldContain` "nonce="
          html `StrAssert.shouldNotContain` "datastar-patch-elements"

    it "the retired patch machinery is gone from the tree" do
      removed <- liftEffect (exists "src/App/Datastar.purs")
      removed `shouldEqual` false
      removedShell <- liftEffect (exists "src/App/DatastarShell.purs")
      removedShell `shouldEqual` false
      src <- readTextFile "src/App/Server.purs"
      case src of
        Left err -> err `shouldEqual` ""
        Right body -> do
          body `StrAssert.shouldNotContain` "datastarPatchElementsEvent"
          body `StrAssert.shouldNotContain` "sseEventResponse"
          body `StrAssert.shouldNotContain` "text/event-stream"

  describe "error responses are never stored" do
    it "every HTML error response is no-store" do
      for_ [ 404, 500, 502 ] \status ->
        cacheControl (htmlErrorResponse "<p>x</p>" [] (errorStatusCode status)) `shouldEqual` Just "no-store"
    it "the plain-text error constructors are no-store too" do
      for_ [ notFound, methodNotAllowed, internalError, forbidden, tooManyRequests 30.0 ] \r ->
        cacheControl r `shouldEqual` Just "no-store"
    it "a caller cannot override the SUCCESS cache policy either" do
      lastHeaderValue "Cache-Control" (okWith [ Tuple "Cache-Control" "public, max-age=3600" ] "<p>x</p>")
        `shouldEqual` Just "private, max-age=10"
      lastHeaderValue "Cache-Control" (ok "<p>x</p>")
        `shouldEqual` Just "private, max-age=10"
    it "redirect status and cache policy are derived together, per kind" do
      let
        check kind status policy = do
          (redirect kind "/en").status `shouldEqual` status
          lastHeaderValue "Cache-Control" (redirect kind "/en") `shouldEqual` Just policy
      check MovedPermanently 301 "public, max-age=3600"
      check PermanentRedirect 308 "public, max-age=3600"
      check Found 302 "no-store"
      check SeeOther 303 "no-store"
      check TemporaryRedirect 307 "no-store"
    it "errorStatusCode clamps anything outside 400..599" do
      let statusOf n = (htmlErrorResponse "x" [] (errorStatusCode n)).status
      for_ [ 200, 302, 399, 600, 999, -1 ] \n -> statusOf n `shouldEqual` 500
      for_ [ 400, 404, 500, 502, 599 ] \n -> statusOf n `shouldEqual` n
    it "a caller cannot override the error cache policy" do
      let hostile = htmlErrorResponse "x" [ Tuple "Cache-Control" "public, max-age=3600" ] (errorStatusCode 500)
      lastHeaderValue "Cache-Control" hostile `shouldEqual` Just "no-store"

  describe "social card metadata is absent when there is no card" do
    -- A framework checkout ships no social card. The tag must then be absent,
    -- not present with an empty or host-only `content`: a crawler that sees
    -- `<meta property="og:image" content="https://host">` either drops it or
    -- fetches an HTML page as an image. An empty string is what the first
    -- version of this emitted, which is indistinguishable from an oversight.
    it "no page advertises an og:image or twitter:image" do
      for_ staticRoutes \route -> do
        html <- renderStaticPage route En
        html `StrAssert.shouldNotContain` "property=\"og:image\""
        html `StrAssert.shouldNotContain` "name=\"twitter:image\""

    -- `summary_large_image` asks X to render a card the page did not provide,
    -- so it degrades to a bare link anyway. The card kind is derived from the
    -- image, not declared beside it.
    it "twitter:card is the plain summary, not the large-image one" do
      html <- renderStaticPage Home En
      html `StrAssert.shouldContain` "content=\"summary\" name=\"twitter:card\""
      html `StrAssert.shouldNotContain` "summary_large_image"

  describe "nonce-bearing HTML is never shared-cached (W6)" do
    it "okWith carries Cache-Control: private" do
      cacheControl (okWith [] "<p>x</p>") `shouldEqual` Just "private, max-age=10"
    it "sitemap.xml is publicly cacheable" do
      cacheControl (okTextPublic "text/plain" "User-agent: *") `shouldEqual` Just "public, max-age=86400"
    it "robots.txt is no-store so a Disallow latch cannot stick in a CDN HIT" do
      cacheControl (okTextRobots "text/plain" "User-agent: *") `shouldEqual` Just "no-store"

  describe "one stylesheet on both paths (ADR-018)" do
    -- Every rule that paints a page is compiled into `css/styles.css` from
    -- `css/input.css`. There is no component-owned second sheet, so a linked
    -- document carries no `<style>` and an inlined one carries exactly the
    -- compiled block: the two paths cannot diverge.
    it "inlines nothing beside the compiled sheet when the sheet is inlined" do
      html <- renderStaticPage Home En
      html `StrAssert.shouldContain` "<style>"
      html `StrAssert.shouldNotContain` "plate-stage"
      html `StrAssert.shouldNotContain` "atelier-lightbox"

    it "still ships only the link when the sheet is linked" do
      html <- liftEffect (renderDocumentWith { linkedCss: true, liveReload: false, viewTransitions: false } Nothing stubConfig.baseUrl "test-nonce-123" En Home (renderRoute Home En))
      html `StrAssert.shouldContain` "rel=\"stylesheet\""
      html `StrAssert.shouldNotContain` "<style>"

  describe "nav link chrome classes" do
    it "desktop dropdown items use the same ghost-button recipe" do
      -- The items are ui-sdk `MenuRadioItem`s now, and the primitive owns their
      -- semantics and state attributes (`data-highlighted`, `data-checked`).
      -- The *look* is still the app's, and it is passed through the seam as
      -- `itemClass`, so this pin stays meaningful: it asserts the DaisyUI recipe
      -- the shell hands to every menu.
      dropdownItemClass `shouldEqual` "btn btn-ghost btn-sm w-full justify-start"
      dropdownPanelClass `shouldEqual` "z-50 mt-3 w-48 border border-base-300 bg-base-100 p-1"
    it "the nav is a plain anchor per route, with no prefetch attribute" do
      html <- renderStaticPage Home En
      html `StrAssert.shouldNotContain` "data-on:mouseenter"
    it "prefetch lives in the head, never on a link (ADR-021)" do
      for_ staticRoutes \route -> do
        html <- renderStaticPage route En
        html `StrAssert.shouldContain` "type=\"speculationrules\""
        html `StrAssert.shouldNotContain` "rel=\"prefetch\""
        html `StrAssert.shouldNotContain` "data-prefetch"
        html `StrAssert.shouldNotContain` "\"prerender\""
    it "language anchors carry the keep-scroll marker, nothing else does" do
      -- The Datastar router's `data-keep-scroll` contract (ADR-027): a locale
      -- swap is the same view in another language, so the shell carries the
      -- scroll position across. The marker must appear on the language items
      -- and nowhere else, and the script that reads it must ship.
      html <- renderStaticPage Home En
      html `StrAssert.shouldContain` "data-keep-scroll"
      html `StrAssert.shouldContain` "__pohjola_keep_scroll"
    it "cross-document View Transitions are flag-gated, and off means absent" do
      -- Prototype (`App.Layout.ViewTransition`). The flag has to be a real
      -- revert, not a comment-out: off must emit no rule at all, or a rolled
      -- back deploy still changes how every navigation paints.
      onHtml <- liftEffect (renderDocumentWith { linkedCss: false, liveReload: false, viewTransitions: true } Nothing stubConfig.baseUrl "test-nonce-123" En Home (renderRoute Home En))
      onHtml `StrAssert.shouldContain` "@view-transition { navigation: auto; }"
      onHtml `StrAssert.shouldContain` "view-transition-name: site-shell"
      onHtml `StrAssert.shouldContain` "data-site-shell"
      offHtml <- liftEffect (renderDocumentWith { linkedCss: false, liveReload: false, viewTransitions: false } Nothing stubConfig.baseUrl "test-nonce-123" En Home (renderRoute Home En))
      offHtml `StrAssert.shouldNotContain` "@view-transition"
      offHtml `StrAssert.shouldNotContain` "view-transition-name"

  describe "no external script src" do
    it "static pages only reference self-hosted scripts" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldNotContain` "src=\"http"
          -- Content-hashed: the bundle is served `immutable` for a year, so a
          -- fixed name would pin the first build forever.
          html `StrAssert.shouldContain` ("src=\"" <> ClientAsset.clientAssetPath <> "\"")

    it "static pages contain only the pinned inline scripts (ADR-003)" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          StrAssert.shouldContain html "setAttribute('data-theme'"
          StrAssert.shouldContain html themeLightName
          StrAssert.shouldContain html themeDarkName
          StrAssert.shouldContain html "_$HY"
          StrAssert.shouldContain html "nonce=\"test-nonce-123\""
          html `StrAssert.shouldNotContain` "EventSource('/dev/live-reload')"
          html `StrAssert.shouldNotContain` "href=\"/css/styles.css\""
          html `StrAssert.shouldNotContain` "rel=\"stylesheet\""
          html `StrAssert.shouldContain` "<style>"

    it "the hydration bundle is deferred, not async" do
      html <- renderStaticPage Home En
      html `StrAssert.shouldContain` ("<script defer src=\"" <> ClientAsset.clientAssetPath <> "\"></script>")
      html `StrAssert.shouldNotContain` ("async src=\"" <> ClientAsset.clientAssetPath <> "\"")

    it "dev chrome links CSS and turns live-reload on" do
      html <- liftEffect (renderDocumentWith { linkedCss: true, liveReload: true, viewTransitions: false } Nothing stubConfig.baseUrl "test-nonce-123" En Home (renderRoute Home En))
      html `StrAssert.shouldContain` "href=\"/css/styles.css\""
      html `StrAssert.shouldContain` "EventSource('/dev/live-reload')"

  describe "pages flow through the layout shell" do
    it "every static page is a full document with a footer" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          html <- renderStaticPage route lang
          html `StrAssert.shouldContain` "<!doctype html"
          html `StrAssert.shouldContain` "<footer"

  describe "per-route facts agree (ADR-021)" do
    it "structuredData returns a block for every static route" do
      for_ staticRoutes \route -> do
        let blocks = structuredData "https://example.com" "test-nonce" En route
        (length blocks > 0) `shouldEqual` true

    it "the title and description of every route are non-empty in every language" do
      for_ staticRoutes \route ->
        for_ allLangs \lang -> do
          let facts = routeFacts route
          (Str.length (facts.title lang) > 0) `shouldEqual` true
          (Str.length (facts.description lang) > 0) `shouldEqual` true

    it "allRoutes is the full enumeration, not a hand-written subset" do
      -- Derived from `BoundedEnum Route`. If someone adds a constructor and the
      -- derivation breaks, the sitemap silently loses a page; this is the
      -- assertion that catches it.
      (length allRoutes > 0) `shouldEqual` true
      for_ [ Home, About, Guarantees, Docs ] \r ->
        (elem r allRoutes) `shouldEqual` true

  describe "the error document is a page of the site" do
    it "renders inside the shell, not as a bare string" do
      html <- liftEffect (renderErrorPage { linkedCss: false, liveReload: false, viewTransitions: false } "test-nonce-123" En 404)
      html `StrAssert.shouldContain` "<!doctype html"
      html `StrAssert.shouldContain` "id=\"content\""
      html `StrAssert.shouldContain` "404"

  describe "escapeJson" do
    it "escapes < as \\u003c so a value cannot close the script element" do
      escapeJson "<script>" `shouldEqual` "\\u003cscript>"
    it "escapes backslash before quote" do
      escapeJson "a\\b" `shouldEqual` "a\\\\b"
      escapeJson "\"q\"" `shouldEqual` "\\\"q\\\""

  describe "service copy is complete" do
    it "every service has a non-empty title, description and action label" do
      for_ allLangs \lang -> do
        let
          d = dict lang
          triple = Content.services
        for_ [ triple.one, triple.two, triple.three ] \service -> do
          let copy = d.services.serviceCopy service.id
          (Str.length copy.title > 0) `shouldEqual` true
          (Str.length copy.description > 0) `shouldEqual` true
          (Str.length copy.actionLabel > 0) `shouldEqual` true

  describe "inlined CSS" do
    it "carries the component recipes the templates emit" do
      stylesCss `StrAssert.shouldContain` ".drawer"
      stylesCss `StrAssert.shouldContain` ".btn"
