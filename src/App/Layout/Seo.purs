-- | Everything the Solid document needs, resolved from `Lang` and `Route`.
-- |
-- | The route-aware half of the document head: which description, which
-- | canonical URL, which hreflang alternates. It hands `App.Layout.Document`
-- | and `App.Layout.Head` plain strings and typed nodes — route logic stays
-- | here, rendering stays there.
module App.Layout.Seo
  ( documentOptions
  , seoInput
  ) where

import Prelude

import App.Layout.Document (DocumentOptions)
import App.Layout.ClientAsset as ClientAsset
import App.Layout.Head as Head
import App.Layout.Prefetch as Prefetch
import App.Layout.Head (SeoInput)
import App.Layout.Styles (stylesCss)
import App.Layout.ViewTransition as ViewTransition
import Data.Content (siteInfo)
import Data.I18n (Lang(..), htmlLang)
import Data.Maybe (Maybe(..))
import Data.Route (Route, canonicalRoute, routeFacts, routeTitle, routeUrl)
import Data.Route as Route
import Solid.JSX (JSX)

-- | The route-aware SEO block.
seoInput :: String -> Lang -> Route -> SeoInput
seoInput baseUrl lang route =
  { description: seoDescription lang route
  , title: routeTitle lang route
  , canonicalUrl: canonicalHref baseUrl lang route
  , ogType: "website"
  , ogImage: map ((<>) baseUrl) (ogImage route)
  , ogLocale: ogLocale lang
  , ogSiteName: siteInfo.title
  , alternates: alternates baseUrl route
  , twitterCard: case ogImage route of
      Nothing -> "summary"
      Just _ -> "summary_large_image"
  }
  where
  alternates _ canonical =
    map (\l -> { hreflang: htmlLang l, href: baseUrl <> routeUrl l canonical })
      Route.allLangs

-- | The full document, for a server render.
documentOptions
  :: { baseUrl :: String
     , nonce :: String
     , lang :: Lang
     , route :: Route
     , chrome :: { linkedCss :: Boolean, liveReload :: Boolean, viewTransitions :: Boolean }
     , css :: String
     , content :: JSX
     , head :: Array JSX
     }
  -> DocumentOptions
documentOptions input =
  { lang: htmlLang input.lang
  , nonce: input.nonce
  , bodyClass: "content-only"
  , head:
      input.head
        <> Head.headMeta
        <> Head.seoHead (seoInput input.baseUrl input.lang input.route)
        <> Head.structuredData input.baseUrl input.nonce input.lang input.route
        <>
          [ Head.stylesheetSolid { linked: input.chrome.linkedCss, css: inlineCss input }
          , Head.titleSolid (routeTitle input.lang input.route)
          , -- Pre-paint theme. Must run before the body parses, or a returning
            -- dark-mode visitor sees a light flash on every navigation.
            Head.themeInitSolid input.nonce
          ]
        <> (if input.chrome.liveReload then [ Head.liveReloadSolid input.nonce ] else [])
        -- Prefetch (ADR-021). One nonced Speculation Rules block: it tells the
        -- browser to start the document request when a link is hovered, so the
        -- click finds it already in flight. It does not intercept the click;
        -- navigation stays the browser's.
        <> [ Prefetch.speculationRulesScript input.nonce ]
        -- Cross-document View Transitions (ADR-025). Empty when the flag is
        -- off, so the document keeps its current bytes in that case. The flag
        -- comes from `VIEW_TRANSITIONS` via `chromeForConfig`.
        <> ViewTransition.viewTransitionHead input.chrome.viewTransitions
        -- The hydration entry, in the head and deferred. It must NOT be in the
        -- body: `Web.hydrate` adopts the children of `<body>`, so a script
        -- there would be one child more than the client tree renders.
        -- The name comes from the build manifest, not a literal. A fixed
        -- `client.js` served as `immutable` for a year is how a CDN pins one
        -- build forever while the HTML moves on.
        <> [ Head.moduleScript ClientAsset.clientAssetPath ]
  , content: input.content
  -- The language-switch scroll carry (see `App.Layout.LangScroll`). It only
  -- acts when the link that was clicked carried `data-keep-scroll`, so an
  -- ordinary navigation is untouched — the browser still owns that scroll.
  , scripts: []
  }

-- | The sheet to inline: the caller may pass one, otherwise the compiled
-- | stylesheet this repo ships. `input.css` is empty from the server path, so
-- | the fallback is the real sheet rather than an unstyled page.
inlineCss :: forall r. { css :: String | r } -> String
inlineCss input = if input.css == "" then stylesCss else input.css

-- | Projections of `Data.Route.routeFacts`: one declaration per route, read
-- | here rather than re-matched. The `case` lives in `routeFacts`.
seoDescription :: Lang -> Route -> String
seoDescription lang route = (routeFacts route).description lang

-- | Social preview still.
-- |
-- | `Maybe`, not a sentinel, and `Nothing` on every route: this framework
-- | checkout ships its three illustrations under `/images/service-*.svg` but
-- | no social card. An empty *string* would still be emitted, so every page
-- | would advertise `<meta property="og:image" content="https://host">` —
-- | an absolute URL that is not an image, which a crawler either drops or
-- | fetches and rejects. The honest answer is that there is none, so the meta
-- | tag is absent until an app names one (`App.Layout.Head.seoHead`).
ogImage :: Route -> Maybe String
ogImage _ = Nothing

ogLocale :: Lang -> String
ogLocale Pt = "pt_BR"
ogLocale En = "en_US"
ogLocale Fr = "fr_FR"

canonicalHref :: String -> Lang -> Route -> String
canonicalHref baseUrl lang route = baseUrl <> routeUrl lang (canonicalRoute route)

