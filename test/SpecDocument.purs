-- | Document rendering for the contract spec (ADR-017).
-- |
-- | The spec needs the *production* document, not a test-only approximation: a
-- | spec that renders through a different shell than the server would pass
-- | while the real page is broken. This is the same assembly `App.Layout.Page`
-- | performs — `App.Layout.Shell.siteShell` around the route's page body,
-- | inside `App.Layout.Document` — with a test nonce.
-- |
-- | The shell is part of the document, not part of a route, so skipping it here
-- | would leave every document-level assertion (drawer, header, nav, footer,
-- | `#content`) checking a document no request produces.
-- |
-- | Rendering is an `Effect` and it is threaded rather than forced: the spec
-- | binds it once. `unsafePerformEffect` is on the policy ban list, and the spec
-- | should not model it as acceptable.
module SpecDocument
  ( build
  , devRender
  , prodRender
  , render
  , renderHtml
  , markup
  , renderRoute
  , renderRouteWithStatus
  ) where

import Prelude

import App.Form as Form
import App.Layout.Document (documentHtml)
import App.Layout.Head (Chrome)
import App.Layout.Seo (documentOptions)
import App.Layout.Shell (siteShell)
import App.Page (renderRoute) as Page
import Data.Either (Either(..), either)
import Data.I18n (Lang, htmlLang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Effect (Effect)
import Effect.Aff (Aff, throwError)
import Effect.Class (liftEffect)
import Effect.Exception (error, message)
import Solid.Component as Component
import Solid.JSX (JSX)
import Solid.JSX as JSX
import Solid.Web.SSR (renderToString)

-- | The whole document a route produces, page body included — what a request
-- | for `route` in `lang` actually returns.
renderRoute :: String -> String -> Lang -> Route -> Effect String
renderRoute baseUrl nonce lang route =
  render baseUrl nonce lang route (Page.renderRoute route lang)

-- | The same document, from a bare body — what `App.Layout.Page` takes.
renderHtml :: String -> String -> Lang -> Route -> JSX -> Effect String
renderHtml baseUrl nonce lang route content =
  render baseUrl nonce lang route (content)

-- | One page fragment as markup. Route bodies are `JSX`, not documents; the
-- | contract specs assert on exactly what `App.Page.renderRoute` hands the
-- | shell, so they render that node on its own rather than re-deriving it.
markup :: JSX -> Aff String
markup node = liftEffect (renderToString node) >>= case _ of
  Left err -> throwError (error (message err))
  Right html -> pure html

-- | A page with a form-status banner. The banner is document chrome, so it
-- | enters at the shell exactly as it does in `App.Main`.
renderRouteWithStatus
  :: String -> String -> Lang -> Route -> Form.FormStatus -> Effect String
renderRouteWithStatus baseUrl nonce lang route status =
  buildWithStatus baseUrl nonce lang route production [] (Just status) (Page.renderRoute route lang)
  where
  production = { linkedCss: false, liveReload: false, viewTransitions: false } :: Chrome

-- | Production chrome: the one compiled stylesheet inlined, no live reload.
render :: String -> String -> Lang -> Route -> JSX -> Effect String
render baseUrl nonce lang route content =
  build baseUrl nonce lang route { linkedCss: false, liveReload: false, viewTransitions: false } [] content

buildWithStatus
  :: String
  -> String
  -> Lang
  -> Route
  -> Chrome
  -> Array JSX
  -> Maybe Form.FormStatus
  -> JSX
  -> Effect String
buildWithStatus baseUrl nonce lang route chrome extraHead status content =
  map (either identity identity)
    ( documentHtml
        { lang: htmlLang lang
        , nonce
        , head:
            extraHead
              <>
                ( documentOptions
                    { baseUrl
                    , nonce
                    , lang
                    , route
                    , chrome
                    , css: ""
                    , content: JSX.empty
                    , head: []
                    }
                ).head
        , bodyClass: "bg-base-100 text-base-content"
        , content: Component.element siteShell
            { lang
            , route
            , status: map bannerFor status
            , content
            , nonce: Nothing
            }
        , scripts: []
        }
    )

bannerFor :: Form.FormStatus -> { kind :: String, text :: String }
bannerFor status =
  { kind: case status of
      Form.FormError -> "error"
      _ -> "success"
  , text: "spec banner"
  }

-- | Development chrome: CSS as a `<link>` and the live-reload SSE script, so
-- | the spec pins both halves of the chrome record against the real document.
devRender :: String -> String -> Lang -> Route -> JSX -> Effect String
devRender baseUrl nonce lang route content =
  build baseUrl nonce lang route { linkedCss: true, liveReload: true, viewTransitions: false } [] content

prodRender :: String -> String -> Lang -> Route -> JSX -> Effect String
prodRender = render

-- | The page content inside the site shell, inside the document — the same
-- | three layers the server composes for every request.
build
  :: String
  -> String
  -> Lang
  -> Route
  -> Chrome
  -> Array JSX
  -> JSX
  -> Effect String
build baseUrl nonce lang route chrome extraHead content =
  buildWithStatus baseUrl nonce lang route chrome extraHead Nothing content
