-- | HTTP document assembly — not the template entry. Feature views call
-- | `App.Ui.Templates.Render.renderPage`.
-- |
-- | ## What this module owns
-- |
-- | The skeleton (doctype, `<html lang>`, `<head>`, `<body class>`) and the
-- | decision of what goes in the head for a route. It owns no route logic:
-- | `App.Layout.Seo` resolves `Lang`/`Route` into description, canonical URL
-- | and alternates, and this module hands those to `App.Layout.Document`.
-- |
-- | ## Why the render is effectful
-- |
-- | `documentHtml` runs Solid's server serialiser, which is an `Effect`. A
-- | render failure is therefore a value the caller must handle rather than a
-- | silent empty page; `App.Main` turns `Left` into a 500 document.
-- |
-- | ## The extra-head seam, and why it comes first
-- |
-- | `renderDocumentExtraHead` exists for `App.Cli.ExportStatic`'s CSP `<meta>`
-- | tag. The live server sends CSP as a header via `withCsp`, so the server
-- | path needs no hook; a static export has no server to send a header from, so
-- | the policy has to live in the markup.
-- |
-- | `extraHead` is prepended, not appended: a CSP `<meta>` only governs
-- | elements parsed *after* it, not retroactively. Placed second it would leave
-- | the inline theme-init script executing before any policy applied to it —
-- | silently ungated rather than merely blocked.
module App.Layout.Page
  ( bodyClass
  , renderDocument
  , renderDocumentWith
  , renderDocumentExtraHead
  , renderDocumentExtraHeadWith
  , renderErrorPage
  , staticPage
  ) where

import Prelude

import App.Error (AppError)
import App.Form (FormStatus(..))
import App.Form as Form
import App.Layout.Document (documentHtml)
import App.Layout.Head (Chrome, productionChrome)
import App.Layout.LangScroll as LangScroll
import App.Layout.Seo (documentOptions)
import App.Layout.Shell (siteShell)
import Data.Either (Either(..), either)
import Data.I18n (Lang, dict, htmlLang)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..))
import Effect (Effect)
import Effect.Aff (Aff)
import Solid.Component as Component
import Solid.JSX (JSX)
import Solid.JSX as JSX
import Solid.DOM.HTML as H

bodyClass :: String
bodyClass = "bg-base-100 text-base-content"

staticPage :: JSX -> Aff (Either AppError JSX)
staticPage = pure <<< Right

-- | The served document for a route, with no form status and no extra head.
renderDocument :: String -> String -> Lang -> Route -> JSX -> Effect String
renderDocument = renderDocumentWith productionChrome Nothing

renderDocumentWith :: Chrome -> Maybe FormStatus -> String -> String -> Lang -> Route -> JSX -> Effect String
renderDocumentWith chrome status = renderDocumentExtraHeadWith chrome status JSX.empty

renderDocumentExtraHead :: JSX -> String -> String -> Lang -> Route -> JSX -> Effect String
renderDocumentExtraHead extraHead = renderDocumentExtraHeadWith productionChrome Nothing extraHead

-- | The whole document: the route-aware head from `App.Layout.Seo`, the site
-- | chrome wrapping the page body, and the hydration bootstrap.
renderDocumentExtraHeadWith
  :: Chrome
  -> Maybe FormStatus
  -> JSX
  -> String
  -> String
  -> Lang
  -> Route
  -> JSX
  -> Effect String
renderDocumentExtraHeadWith chrome status extraHead baseUrl nonce lang route content =
  map (either identity identity)
    ( documentHtml
        { lang: htmlLang lang
        , nonce
        , head: [ extraHead ] <> headNodes
        , bodyClass
        , content: Component.element siteShell
            { lang
            , route
            , status: map (bannerFor lang) status
            , content
            , nonce: Just nonce
            }
        , scripts: [ LangScroll.langScrollScript nonce ]
        }
    )
  where
  -- The route-aware head, resolved by `App.Layout.Seo` from `Lang` and `Route`.
  headNodes :: Array JSX
  headNodes =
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

-- | The shell's banner is plain strings; this is the one place `FormStatus`
-- | becomes them, using the dictionary's own copy so the banner and the form's
-- | inline status text cannot drift.
bannerFor :: Lang -> FormStatus -> { kind :: String, text :: String }
bannerFor lang status =
  { kind: case status of
      FormError -> "error"
      _ -> "success"
  , text: Form.statusText lang status
  }

-- | The error document. Same shell, a centred code and message where the page
-- | body would be, and `noindex` because an error page must never be indexed.
renderErrorPage :: Chrome -> String -> Lang -> Int -> Effect String
renderErrorPage chrome nonce lang statusCode =
  let
    d = dict lang
    message = if statusCode == 404 then d.common.error404 else d.common.error500
  in
    renderDocumentWith chrome Nothing "" nonce lang Home
      ( H.div { class: "mx-auto max-w-3xl px-6 py-24 text-center" }
          [ H.h1 { class: "text-5xl font-bold" } [ JSX.text (show statusCode) ]
          , H.p { class: "mt-4 text-lg opacity-70" } [ JSX.text message ]
          ]
      )
