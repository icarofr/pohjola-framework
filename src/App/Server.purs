-- | HTTP server boundary — Bun.serve via tamed FFI (ADR-003, ADR-007).
-- |
-- | Effects in the type (Aff for async), errors as values. The PS side owns
-- | all routing, security headers, and error containment. The JS side
-- | (App.ServerBun.js) is plumbing only — no app logic.
-- | Export list is explicit for the opaque `ErrorStatus` boundary and the
-- | closed `RedirectKind` set. `ErrorStatus 200` is unconstructible outside
-- | this module and `errorStatusCode` is the only way in.
-- |
-- | This was previously an open `module App.Server where`, which exports every
-- | constructor — so the "constructor unexported" claim in the comment below
-- | was false and the boundary was still a convention. Adding a member here
-- | without thinking is how that regresses.
module App.Server
  ( Method(..)
  , Request
  , Response
  , ErrorStatus
  , errorStatusCode
  , RedirectKind(..)
  , redirectStatus
  , redirectCachePolicy
  , securityHeaders
  , cspWithNonce
  , withCsp
  , htmlCacheControl
  , publicDocumentCacheControl
  , errorCacheControl
  , ok
  , okWith
  , okWithNoStore
  , okText
  , okTextPublic
  , okTextRobots
  , okTextWith
  , htmlErrorResponse
  , notFound
  , methodNotAllowed
  , internalError
  , redirect
  , redirectVary
  , tooManyRequests
  , withRequestId
  , notModified
  , fileResponse
  , serve
  , nextRequestId
  , parseMethod
  , parsePath
  , parseQuery
  , headersToMap
  , isUnsafePath
  , sameOriginOk
  , forbidden
  ) where

import Prelude

import App.Logger (Level(..))
import App.Logger as AppLog
import App.ServerBun (JsRequest, JsResponse, generateNonce, serveImpl)
import Data.Array (cons, filter, mapMaybe, tail)
import Data.Either (Either(..))
import Data.Foldable (any, intercalate)
import Data.FormURLEncoded (decode)
import Data.FormURLEncoded as FormURLEncoded
import Data.Int as Int
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..), fromMaybe)
import Data.String (split, stripSuffix) as S
import Data.String.Common (toLower)
import Data.String.Pattern (Pattern(..))
import Data.Tuple (Tuple(..))
import Effect (Effect)
import Effect.Aff (Aff, attempt, launchAff_)
import Effect.Class (liftEffect)
import Effect.Ref as Ref
import Effect.Uncurried (EffectFn1, EffectFn2, mkEffectFn2, runEffectFn1)
import Foreign.Object (Object)
import Foreign.Object as Object

-- ============================================================================
-- Types
-- ============================================================================

data Method = GET | HEAD | POST | MethodOther String

derive instance eqMethod :: Eq Method

instance showMethod :: Show Method where
  show = case _ of
    GET -> "GET"
    HEAD -> "HEAD"
    POST -> "POST"
    MethodOther m -> m

type Request =
  { id :: String
  , ip :: String
  , method :: Method
  , path :: Array String
  , headers :: Map String String
  , body :: Aff String
  , query :: Map String String
  , nonce :: String
  }

-- | A response body is a `String`. There is no stream variant: ADR-017 made
-- | every response a complete document, so the only body this tree can produce
-- | is one it rendered in full. The type says so rather than leaving a
-- | `StreamBody` branch nobody constructs.
type Response =
  { status :: Int
  , headers :: Array (Tuple String String)
  , body :: String
  }

-- ============================================================================
-- Security headers — applied to every response
-- ============================================================================

-- | CSP is NOT here — it's per-request (nonce-based). See `cspWithNonce` and
-- | `withCsp`. The `serve` function injects it after generating the nonce.
-- |
-- | Threat model: the primary XSS defense is upstream — `purs-solid` escapes
-- | text at the value boundary, and the one unescaped-string constructor it
-- | offers is a banned substring across `src/` (see `Policy.Contract` and
-- | ADR-017), so the served path cannot reach it. `Solid.DOM.element` is a
-- | plain untyped tag builder, not a string sink. CSP is defense-in-depth for
-- | future developer mistakes.
-- |
-- | `unsafe-inline` is dropped in favour of per-request nonces, and
-- | `'unsafe-eval'` is gone with Datastar (ADR-017). See ADR-000 addendum.
securityHeaders :: Array (Tuple String String)
securityHeaders =
  [ Tuple "X-Content-Type-Options" "nosniff"
  , Tuple "X-Frame-Options" "DENY"
  , Tuple "Referrer-Policy" "strict-origin-when-cross-origin"
  , Tuple "Strict-Transport-Security" "max-age=31536000; includeSubDomains" -- Disable for local dev if needed
  , Tuple "Permissions-Policy" "camera=(), microphone=(), geolocation=()" -- Restrictive defaults
  ]

-- | CSP with a per-request nonce (ADR-017).
-- |
-- | `'unsafe-eval'` and `'strict-dynamic'` went with Datastar: nothing in the
-- | page compiles an expression with `new Function` any more, and the only
-- | external script is one `defer` bundle from our own origin. That is what
-- | `'self'` covers, so it is a real boundary rather than a fallback for
-- | browsers without `strict-dynamic`.
-- |
-- | Nonced inline scripts stay: the pre-paint theme script and the `_$HY`
-- | hydration bootstrap are both generated per request and carry `nonce`.
cspWithNonce :: String -> String
cspWithNonce nonce =
  "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; script-src 'nonce-"
    <> nonce
    <> "' 'self'"

-- | Inject the nonce-based CSP into a response's headers. Called by `serve`
-- | after generating the nonce. Replaces any existing CSP header.
withCsp :: String -> Response -> Response
withCsp nonce response =
  response { headers = cons (Tuple "Content-Security-Policy" (cspWithNonce nonce)) (filter (not <<< isCsp) response.headers) }
  where
  isCsp (Tuple k _) = k == "Content-Security-Policy"

-- ============================================================================
-- Constructors
-- ============================================================================

-- | Cache policy for successful HTML responses.
-- |
-- | `private` is not optional for a full page. Those embed a per-request CSP
-- | nonce (`renderDocument` takes one). A shared cache storing such a
-- | response would replay one visitor's nonce to
-- | every other visitor, which destroys the property that makes a nonce worth
-- | having — unpredictability per response. CSP itself would not break, since
-- | the cached response carries its own matching header, but the defence it
-- | provides would be hollow.
-- |
-- | The `max-age` is load-bearing, and was established by measurement rather
-- | than reasoning. `private` alone leaves the response explicit but never
-- | fresh, with no validator to revalidate against — so nothing is reused at
-- | all. With ten seconds the visitor's own browser serves a revisit from
-- | cache; measured, a back navigation to the previous document is
-- | `fromDiskCache: true`.
-- |
-- | It does *not* make a forward click free: nothing has requested the
-- | destination yet, so that click is still a full document. Closing that gap
-- | is a prefetch question, not a cache-header question — see ADR-020
-- | (superseded by ADR-021, which landed that prefetch on the document).
-- |
-- | The trade: within that window one nonce is reused, for that visitor only.
-- | Exploiting it requires already knowing the nonce, and learning it requires
-- | reading the response — which same-origin policy prevents, and which would
-- | permit immediate injection anyway.
-- |
-- | There is no second response class to reason about. Before ADR-017 an AJAX
-- | fragment path (`renderFragment`) could answer the same URL with a
-- | nonce-free body, and this policy had to justify covering both. That path
-- | is gone: every HTML response is a complete document with a nonce, so
-- | `private` and `max-age` have one reason each — one visitor's nonce is
-- | never shared, and a revisit is served from the visitor's own cache.
-- |
-- | This also settles ADR-007's worry that `Vary` "proved fragile": with
-- | `private`, shared caches do not store these responses at all, so the CDN
-- | mishandling that motivated the concern cannot arise. `Vary` still guards
-- | the browser's own cache, which handles it correctly.
htmlCacheControl :: Tuple String String
htmlCacheControl = Tuple "Cache-Control" "private, max-age=10"

-- | Nonce-free public documents (sitemap.xml). Shared-cacheable for a day.
-- | robots.txt is *not* this policy: a Disallow latch must not survive a day
-- | in a CDN HIT (see `okTextRobots`).
publicDocumentCacheControl :: Tuple String String
publicDocumentCacheControl = Tuple "Cache-Control" "public, max-age=86400"

-- | robots.txt — index/Disallow is a safety latch, not a static brochure.
robotsCacheControl :: Tuple String String
robotsCacheControl = Tuple "Cache-Control" "no-store"

-- | Static files (images, fonts, JS, CSS). Same policy in `fileResponse`
-- | and Bun.serve routes (`App.ServerBun.js`). `{ dir, headers }` does not
-- | emit Cache-Control on current Bun, so the FFI wraps `Bun.file`.
-- | `CDN-Cache-Control` (RFC 9213) and Cloudflare's twin keep the edge on
-- | origin TTL when Browser Cache TTL is Respect Existing Headers.
assetCachePolicy :: String
assetCachePolicy = "public, max-age=31536000, immutable"

assetCacheControl :: Tuple String String
assetCacheControl = Tuple "Cache-Control" assetCachePolicy

cdnAssetCacheControl :: Tuple String String
cdnAssetCacheControl = Tuple "CDN-Cache-Control" assetCachePolicy

cloudflareCdnAssetCacheControl :: Tuple String String
cloudflareCdnAssetCacheControl = Tuple "Cloudflare-CDN-Cache-Control" assetCachePolicy

ok :: String -> Response
ok body = okWith [] body

-- | Successful HTML response.
-- |
-- | Unlike `redirectVary`, this does **not** take a caching choice, and that is
-- | deliberate rather than an oversight of the same class. Redirects have two
-- | genuinely correct behaviours selected by HTTP semantics — a 302 must be
-- | re-evaluated, a 301 is permanently cacheable — so the caller has a real
-- | decision to make. Successful HTML here has one: every response this
-- | constructor produces is a complete document that embeds a per-request CSP
-- | nonce and must never be shared-cached. There is no second class since
-- | ADR-017 retired the fragment path, so a public arm would not express a
-- | choice — it would only *create* a hazard, letting a caller publish one
-- | visitor's nonce. Today that is unrepresentable; `ContractSpec` pins it.
-- |
-- | Policy emitted **last**, so a caller-supplied `Cache-Control` in `hdrs`
-- | cannot replace it. It previously came first and was overridable — the same
-- | defect fixed for the error and redirect constructors, left behind here.
okWith :: Array (Tuple String String) -> String -> Response
okWith hdrs body =
  { status: 200
  , headers: securityHeaders
      <> [ Tuple "Content-Type" "text/html; charset=utf-8" ]
      <> hdrs
      <> [ htmlCacheControl ]
  , body: body
  }

okWithNoStore :: Array (Tuple String String) -> String -> Response
okWithNoStore hdrs body =
  { status: 200
  , headers: securityHeaders <> [ Tuple "Content-Type" "text/html; charset=utf-8" ] <> hdrs <> [ errorCacheControl ]
  , body: body
  }

okText :: String -> String -> Response
okText contentType body =
  { status: 200, headers: securityHeaders <> [ Tuple "Content-Type" contentType ], body: body }

okTextPublic :: String -> String -> Response
okTextPublic contentType body =
  { status: 200
  , headers: securityHeaders <> [ Tuple "Content-Type" contentType ] <> [ publicDocumentCacheControl ]
  , body: body
  }

-- | robots.txt. `no-store` so a stale Disallow cannot ride a day-long CDN HIT.
okTextRobots :: String -> String -> Response
okTextRobots contentType body =
  { status: 200
  , headers: securityHeaders <> [ Tuple "Content-Type" contentType ] <> [ robotsCacheControl ]
  , body: body
  }

okTextWith :: Array (Tuple String String) -> String -> String -> Response
okTextWith hdrs contentType body =
  { status: 200
  , headers: securityHeaders <> [ Tuple "Content-Type" contentType ] <> hdrs
  , body: body
  }

-- | 304 Not Modified response carrying security headers and validator metadata.
notModified :: Array (Tuple String String) -> Response
notModified hdrs =
  { status: 304
  , headers: securityHeaders <> hdrs
  , body: ""
  }

-- | An HTTP error status, guaranteed to be in 400..599.
-- |
-- | Exported as a type only — the constructor is withheld by the export list
-- | above, so `errorStatusCode` is the sole way to obtain one. That is what
-- | keeps `htmlErrorResponse`'s `no-store` from being a convention about who
-- | happens to call it today.
newtype ErrorStatus = ErrorStatus Int

-- | Smart constructor. **Clamps rather than rejects** — the signature is total,
-- | so there is no failure channel to report through.
-- |
-- | Out-of-range inputs become 500: anything below 400 is a success or redirect
-- | status that must never be answered with `no-store`, and anything above 599
-- | is not a valid HTTP status at all and would otherwise reach `new Response`
-- | at the Bun boundary. The previous version bounded only the lower end, so
-- | `errorStatusCode 999` passed through.
errorStatusCode :: Int -> ErrorStatus
errorStatusCode n = ErrorStatus (if n >= 400 && n <= 599 then n else 500)

-- | Cache policy for error responses: never store them.
-- |
-- | Emitted **last** in every error constructor. The Bun bridge applies headers
-- | with `Headers.set` in iteration order (`ServerBun.js`), so a duplicate key
-- | later in the array wins. Placing this after caller-supplied `extraHeaders`
-- | means a caller cannot replace the policy by passing its own
-- | `Cache-Control` — previously it came first and was overridable.
-- |
-- | `htmlCacheControl`'s `max-age` exists so a revisited document is served
-- | from the visitor's own cache instead of the network (a back navigation is
-- | the common case; a forward click is covered by the head-level prefetch in
-- | ADR-021, which is a different mechanism answering a different question).
-- | Applied to an
-- | error that is exactly wrong: a transient 502 or
-- | 500 would stick in the visitor's browser for ten seconds, so a retry after
-- | the upstream recovered would still be answered from cache. Errors are the
-- | one response class where staleness is never acceptable, because the whole
-- | point of retrying is to get a different answer.
errorCacheControl :: Tuple String String
errorCacheControl = Tuple "Cache-Control" "no-store"

-- | HTML **error** response with a status and extra headers.
-- |
-- | Named for what it is rather than what it renders. The previous generic
-- | status constructor implied any HTML response could use it, while the body
-- | unconditionally emitted `no-store` — so a future successful page routed
-- | through it would have silently become non-cacheable. The status is now an
-- | `ErrorStatus`, so the constructor cannot be reached with a 2xx at all: the
-- | policy is enforced by the type rather than by every caller happening to be
-- | an error today.
htmlErrorResponse :: String -> Array (Tuple String String) -> ErrorStatus -> Response
htmlErrorResponse body extraHeaders (ErrorStatus status) =
  { status
  , headers: securityHeaders
      <> [ Tuple "Content-Type" "text/html; charset=utf-8" ]
      <> extraHeaders
      <> [ errorCacheControl ]
  , body: body
  }

notFound :: Response
notFound =
  { status: 404, headers: securityHeaders <> [ Tuple "Content-Type" "text/plain; charset=utf-8" ] <> [ errorCacheControl ], body: "Not Found" }

methodNotAllowed :: Response
methodNotAllowed =
  { status: 405, headers: securityHeaders <> [ Tuple "Content-Type" "text/plain; charset=utf-8" ] <> [ errorCacheControl ], body: "Method Not Allowed" }

internalError :: Response
internalError =
  { status: 500, headers: securityHeaders <> [ Tuple "Content-Type" "text/plain; charset=utf-8" ] <> [ errorCacheControl ], body: "Internal Server Error" }

forbidden :: Response
forbidden =
  { status: 403, headers: securityHeaders <> [ Tuple "Content-Type" "text/plain; charset=utf-8" ] <> [ errorCacheControl ], body: "Forbidden" }

-- | ADR-005: mutating requests. `Sec-Fetch-Site: same-origin` is enough.
-- | If that header is absent, `Origin` must match `baseUrl` when present;
-- | an absent Origin is not treated as cross-origin (old sameOriginOk).
sameOriginOk :: String -> Map String String -> Boolean
sameOriginOk baseUrl headers =
  case Map.lookup "sec-fetch-site" headers of
    Just "same-origin" -> true
    Just _ -> false
    Nothing ->
      case Map.lookup "origin" headers of
        Nothing -> true
        Just origin -> normalizeOrigin origin == normalizeOrigin baseUrl

normalizeOrigin :: String -> String
normalizeOrigin url = fromMaybe url (S.stripSuffix (Pattern "/") url)

-- | The kind of redirect, which fixes BOTH the status code and the cache policy.
-- |
-- | Two rounds of iteration landed here. The first version baked `no-store`
-- | into a generic constructor — a policy justified only by today's callers.
-- | The second made the policy an independent argument, which forced a decision
-- | but could not force a *sound* one: a public policy remained pairable with a
-- | 302, and the status was a bare `Int`, so a non-3xx status was expressible too.
-- |
-- | HTTP already determines the pairing, so the caller has no free choice to
-- | make: 301 and 308 are permanent and cacheable; 302, 303 and 307 are
-- | request-dependent and must not be stored. Encoding the kind rather than the
-- | policy makes the invalid combinations unrepresentable instead of merely
-- | undocumented.
data RedirectKind
  = MovedPermanently
  -- ^ 301 — permanent, cacheable.
  | PermanentRedirect
  -- ^ 308 — permanent, cacheable, method-preserving.
  | Found
  -- ^ 302 — request-dependent. The root language redirect: a stored copy would
  -- pin one visitor's `Accept-Language` for everyone reusing it.
  | SeeOther
  -- ^ 303 — post/redirect/get. The form response carries a `?status=` banner,
  -- which is per-request state.
  | TemporaryRedirect

-- ^ 307 — request-dependent, method-preserving.
--
-- The kind derives the status/policy pairing, but not the *location*: for a
-- permanent kind the caller remains responsible for supplying a
-- request-independent target, which an arbitrary `String` cannot prove.

derive instance eqRedirectKind :: Eq RedirectKind

-- | Status code for a redirect kind. Total, and the only source of a redirect
-- | status — a non-3xx redirect is now unrepresentable.
redirectStatus :: RedirectKind -> Int
redirectStatus = case _ of
  MovedPermanently -> 301
  PermanentRedirect -> 308
  Found -> 302
  SeeOther -> 303
  TemporaryRedirect -> 307

-- | Cache policy for a redirect kind. Derived from the kind, not chosen: the
-- | permanent kinds are cacheable, the request-dependent ones never stored.
redirectCachePolicy :: RedirectKind -> Tuple String String
redirectCachePolicy = case _ of
  MovedPermanently -> Tuple "Cache-Control" "public, max-age=3600"
  PermanentRedirect -> Tuple "Cache-Control" "public, max-age=3600"
  Found -> errorCacheControl
  SeeOther -> errorCacheControl
  TemporaryRedirect -> errorCacheControl

redirect :: RedirectKind -> String -> Response
redirect kind location = redirectVary kind location []

-- | Policy emitted last so caller-supplied `extraHeaders` cannot replace it.
redirectVary :: RedirectKind -> String -> Array (Tuple String String) -> Response
redirectVary kind location extraHeaders =
  { status: redirectStatus kind
  , headers: securityHeaders <> [ Tuple "Location" location ] <> extraHeaders <> [ redirectCachePolicy kind ]
  , body: ""
  }

-- | 429 for rate-limited POSTs, with Retry-After so well-behaved clients
-- | (and curl users) know when the window opens again.
tooManyRequests :: Number -> Response
tooManyRequests retryAfterSec =
  { status: 429
  , headers: securityHeaders <>
      [ Tuple "Content-Type" "text/plain; charset=utf-8"
      , Tuple "Retry-After" (show (Int.ceil retryAfterSec))
      , errorCacheControl
      ]
  , body: "Too Many Requests"
  }

-- | Append the correlation header. Called by `serve` for EVERY response
-- | (including 500 containment), so clients/log readers can always
-- | correlate.
withRequestId :: String -> Response -> Response
withRequestId rid response = response { headers = response.headers <> [ Tuple "x-request-id" rid ] }

-- | Static file response (CSS, JS, images — never risk String mangling).
-- | Test-only: in production, Bun's `{ dir }` routes serve static files.
fileResponse :: String -> String -> Response
fileResponse contentType body =
  { status: 200
  , headers: securityHeaders <>
      [ Tuple "Content-Type" contentType
      , assetCacheControl
      , cdnAssetCacheControl
      , cloudflareCdnAssetCacheControl
      ]
  , body: body
  }

-- ============================================================================
-- Server
-- ============================================================================

-- | Start the Bun.serve server. The handler runs in Aff; all errors are
-- | caught by `attempt` and mapped to `internalError`. The FFI callback
-- | bridge uses EffectFn2 — the FFI calls our callback with the untyped request
-- | and a respond function; we run the handler and call respond with the
-- | PS response converted to a JS object.
serve :: Int -> String -> (Request -> Aff Response) -> Effect Unit
serve port staticRoot handler = do
  counter <- Ref.new 0
  let
    callback :: EffectFn2 JsRequest (EffectFn1 JsResponse Unit) Unit
    callback = mkEffectFn2 \rawReq respond -> do
      rid <- nextRequestId counter
      nonce <- generateNonce
      let
        request =
          { id: rid
          , ip: rawReq.ip
          , method: parseMethod rawReq.method
          , path: parsePath rawReq.path
          , headers: headersToMap rawReq.headers
          , body: pure rawReq.body
          , query: parseQuery rawReq.query
          , nonce
          }
      AppLog.log Info "request" [ Tuple "rid" rid, Tuple "method" (show request.method), Tuple "path" rawReq.path, Tuple "ip" request.ip ]
      launchAff_ do
        result <- attempt (handler request)
        response <- case result of
          Left err -> do
            liftEffect $ AppLog.log Err "request-error" [ Tuple "rid" rid, Tuple "error" (show err) ]
            pure internalError
          Right r -> pure r
        liftEffect $ AppLog.log Info "response" [ Tuple "rid" rid, Tuple "status" (show response.status) ]
        let
          finalResponse = withRequestId rid (withCsp nonce response)
          rawResp =
            { status: finalResponse.status
            , headers: finalResponse.headers
            , bodyValue: finalResponse.body
            }
        liftEffect $ runEffectFn1 respond rawResp
  serveImpl port staticRoot callback
  AppLog.log Info "server-started" [ Tuple "port" (show port) ]

-- | Monotonic request id — correlates every log line and the x-request-id
-- | response header for a request.
nextRequestId :: Ref.Ref Int -> Effect String
nextRequestId counter = do
  n <- Ref.modify (_ + 1) counter
  pure ("req-" <> show n)

-- ============================================================================
-- Internals — request parsing (FFI passes untyped strings, PS parses)
-- ============================================================================

parseMethod :: String -> Method
parseMethod method = case toLower method of
  "get" -> GET
  "head" -> HEAD
  "post" -> POST
  _ -> MethodOther method

-- | Split path on "/" — empty segments collapse (/en//about ≡ /en/about).
-- | The FFI passes url.pathname (e.g. "/en/posts"), no query string.
parsePath :: String -> Array String
parsePath pathname =
  filter (not <<< eq "") $ S.split (Pattern "/") pathname

-- | Parse query string (e.g. "?_frag=1") into a Map. The FFI passes
-- | url.search which starts with "?" or is empty.
parseQuery :: String -> Map String String
parseQuery queryString =
  case S.split (Pattern "?") queryString of
    [ _ ] -> Map.empty
    parts ->
      let
        qs = intercalate "?" (fromMaybe [] (tail parts))
      in
        case decode qs of
          Just form ->
            Map.fromFoldable (mapMaybe (\(Tuple k mv) -> Tuple k <$> mv) (FormURLEncoded.toArray form))
          Nothing -> Map.empty

headersToMap :: Object String -> Map String String
headersToMap obj = Map.fromFoldable (Object.toUnfoldable obj :: Array (Tuple String String))

-- ============================================================================
-- Utility functions for testing
-- ============================================================================

-- | Reject traversal: ".." segments or anything containing / or \ as a
-- | segment. Kept for ServerSpec tests; not on the production hot path
-- | (Bun's `{ dir }` routes use kernel-level path safety).
isUnsafePath :: Array String -> Boolean
isUnsafePath path = any isUnsafe path
  where
  isUnsafe segment = segment == ".." || segment == "\\"
