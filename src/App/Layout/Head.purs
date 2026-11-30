-- | `<head>` content as typed `JSX` nodes (ADR-017).
-- |
-- | Ported from the string-`Html` version of this module. Every tag is a typed
-- | element from `Solid.DOM.HTML`, so attribute names are checked against the
-- | DOM index and every text value is escaped at the value boundary.
-- |
-- | Takes fully-resolved strings rather than `Lang`/`Route`, so the
-- | route-aware mapping stays in one place (`App.Layout.Seo`) and this module
-- | only knows how to render.
module App.Layout.Head
  ( Chrome
  , devChrome
  , productionChrome
  , chromeFor
  , SeoInput
  , headMeta
  , seoHead
  , structuredData
  , stylesheetSolid
  , componentCss
  , titleSolid
  , inlineScript
  , inlineScriptOfType
  , lcpPreload
  , moduleScript
  , liveReloadSolid
  , themeInitSolid
  , escapeJson
  ) where

import Prelude

import App.Browser.PlateStage (plateStageCss)
import App.Layout.Attrs as Attrs
import App.Theme (themeInitScript)
import Data.Content (siteInfo)
import Data.Foldable (intercalate)
import Data.I18n (Lang, htmlLang)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..), canonicalRoute, routeFacts, routeUrl)
import Data.String (Pattern(..), Replacement(..))
import Data.String.Common (replaceAll)
import Data.Tuple (Tuple(..))
import Solid.DOM (element) as D
import Solid.DOM.HTML as H
import Solid.JSX (JSX, fragment, text)

-- | How a document loads its CSS and its dev tooling. Named here because the
-- | head is what acts on it; `App.Main` and `App.Cli.ExportStatic` only choose
-- | one.
type Chrome =
  { linkedCss :: Boolean
  , liveReload :: Boolean
  }

productionChrome :: Chrome
productionChrome = { linkedCss: false, liveReload: false }

devChrome :: Chrome
devChrome = { linkedCss: true, liveReload: true }

chromeFor :: Boolean -> Chrome
chromeFor true = devChrome
chromeFor false = productionChrome

-- | Describes the page without depending on `Lang` or `Route`.
type SeoInput =
  { description :: String
  , title :: String
  , canonicalUrl :: String
  , ogType :: String
  , ogImage :: String
  , ogLocale :: String
  , ogSiteName :: String
  , alternates :: Array { hreflang :: String, href :: String }
  , twitterCard :: String
  }

-- | Everything that describes the page but does not depend on the route:
-- | charset, viewport, theme colour, author.
headMeta :: Array JSX
headMeta =
  [ H.meta { charset: "UTF-8" }
  , H.meta { name: "viewport", content: "width=device-width, initial-scale=1.0" }
  , H.meta { name: "theme-color", content: siteInfo.themeColor }
  , H.meta { name: "author", content: siteInfo.title }
  ]

-- | The SEO block: description, canonical, hreflang alternates, Open Graph,
-- | Twitter card.
seoHead :: SeoInput -> Array JSX
seoHead seo =
  [ Attrs.metaName { name: "description", content: seo.description }
  , H.link { rel: "canonical", href: seo.canonicalUrl }
  ]
    <> map (\alt -> H.link { rel: "alternate", hreflang: alt.hreflang, href: alt.href }) seo.alternates
    <>
      [ H.link { rel: "icon", href: "/favicon.svg" }
      , Attrs.metaProperty { property: "og:type", content: seo.ogType }
      , Attrs.metaProperty { property: "og:title", content: seo.title }
      , Attrs.metaProperty { property: "og:description", content: seo.description }
      , Attrs.metaProperty { property: "og:url", content: seo.canonicalUrl }
      , Attrs.metaProperty { property: "og:site_name", content: seo.ogSiteName }
      , Attrs.metaProperty { property: "og:locale", content: seo.ogLocale }
      , Attrs.metaProperty { property: "og:image", content: seo.ogImage }
      , Attrs.metaName { name: "twitter:card", content: seo.twitterCard }
      , Attrs.metaName { name: "twitter:title", content: seo.title }
      , Attrs.metaName { name: "twitter:description", content: seo.description }
      , Attrs.metaName { name: "twitter:image", content: seo.ogImage }
      ]

-- | In production the one compiled sheet is inlined. Dev links the file so
-- | live-reload can replace it.
-- |
-- | Component-owned CSS (`plateStageCss`, `lightboxCss`) is NOT in
-- | `css/input.css` — it lives beside the components that depend on it — so
-- | the linked sheet cannot carry it. Whenever the sheet is linked, the same
-- | rules ship in an inline `<style>` after the link, or dev and the static
-- | export would render the stage markup with no stage layout.
stylesheetSolid :: { linked :: Boolean, css :: String } -> JSX
stylesheetSolid options =
  if options.linked then
    fragment
      [ H.link { rel: "stylesheet", href: "/css/styles.css" }
      , H.style {} [ text componentCss ]
      ]
  else
    H.style {} [ text (options.css <> componentCss) ]

-- | CSS owned by a component module rather than by `css/input.css`. Emitted on
-- | every page, linked or inlined, so the two paths cannot diverge.
componentCss :: String
componentCss = plateStageCss <> lightboxCss

titleSolid :: String -> JSX
titleSolid = \pageTitle -> H.title {} [ text pageTitle ]

-- | The lightbox frame the plate stage sits in. Kept beside the stage's own
-- | rules rather than in `css/input.css` because both describe one component:
-- | the dialog is the stage's frame, and a change to either alone is a layout
-- | bug.
lightboxCss :: String
lightboxCss =
  """
.atelier-lightbox { width: 100vw; max-width: none; margin: 0; padding: 0; overflow: hidden; border: 0; background: transparent; color: inherit; }
.atelier-lightbox[open] { display: block; position: fixed; inset: 0; height: 100dvh; max-height: none; }
.atelier-lightbox::backdrop { background: color-mix(in srgb, var(--color-base-content) 72%, transparent); }
.atelier-lightbox__sheet { position: relative; width: 100%; height: 100%; max-height: none; overflow: hidden; display: flex; flex-direction: column; background: var(--color-base-100); color: var(--color-base-content); }
.atelier-lightbox__close-form { position: absolute; top: 0.75rem; right: 0.75rem; z-index: 3; margin: 0; }
.atelier-lightbox__close { border: 1px solid var(--color-base-300); background-color: var(--color-base-100); }
.atelier-lightbox .plate-stage { display: flex; flex-direction: column; flex: 1; min-height: 0; }
.atelier-lightbox .plate-stage__viewport { flex: 1; min-height: 0; aspect-ratio: auto; }
.atelier-lightbox .plate-stage__image { object-fit: contain; }
.atelier-lightbox .plate-stage__controls { padding: 0.75rem 1rem; }
"""

-- | A nonced inline `<script>`.
-- |
-- | `text` escapes, which is wrong for script content — so this is the one place
-- | `Solid.DOM.element` is used for a script, with the body passed as an
-- | unescaped string. Every caller passes a constant defined in this repo
-- | (`Theme.themeInitScript`, the live-reload snippet), never user data. ADR-003
-- | keeps that closed set open to audit: these are the only two.
inlineScript :: String -> String -> JSX
inlineScript nonce body =
  D.element "script" { nonce } [ text body ]

-- | A nonced inline `<script>` with a `type`.
-- |
-- | Speculation Rules is the only script here that is not JavaScript: the
-- | browser parses the block as JSON, and without `type="speculationrules"` it
-- | would be evaluated as script and throw. Same unescaped path and same closed
-- | set of constant bodies as `inlineScript` (ADR-003).
inlineScriptOfType :: String -> String -> String -> JSX
inlineScriptOfType scriptType nonce body =
  D.element "script" { nonce, type: scriptType } [ text body ]

-- | The pre-paint theme script. Runs before the body is parsed so the first
-- | paint is already in the stored theme — without it a returning dark-mode
-- | visitor sees a light flash on every navigation.
themeInitSolid :: String -> JSX
themeInitSolid nonce = inlineScript nonce themeInitScript

liveReloadSolid :: String -> JSX
liveReloadSolid nonce = inlineScript nonce devLiveReloadBody

devLiveReloadBody :: String
devLiveReloadBody =
  "(()=>{var es=new EventSource('/dev/live-reload');es.onmessage=function(){location.reload()};es.onerror=function(){es.close();setTimeout(function(){location.reload()},400)}})()"

-- | The LCP preload for a route whose hero is a responsive photo. `Nothing`
-- | (or an image with no ladder) renders nothing: a preload guessing the wrong
-- | URL costs a second request, so absence is the honest answer.
lcpPreload :: Maybe { href :: String, srcset :: String, sizes :: String, type :: String } -> Array JSX
lcpPreload Nothing = []
lcpPreload (Just preload) =
  [ Attrs.preloadImage
      { href: preload.href, srcset: preload.srcset, sizes: preload.sizes, type: preload.type }
  ]

-- | A deferred external module script. `defer` rather than `async`: the client
-- | bundle must run after the document has parsed, because it hydrates nodes
-- | the server rendered.
-- |
-- | It needs no nonce: `script-src` allows `'self'`, and the bundle is served
-- | from our own origin. Keeping it nonce-free means the CSP does not have to
-- | be regenerated per script.
moduleScript :: String -> JSX
moduleScript src = H.script { src, defer: true } ([] :: Array JSX)

-- ============================================================================
-- JSON-LD structured data — exhaustive on Route, XSS-escaped
-- ============================================================================

-- | The `<script type="application/ld+json">` block a route publishes.
-- |
-- | The object is assembled by hand rather than through `argonaut`, because the
-- | escaping rule is the security property: `escapeJson` turns `<` into
-- | `\u003c` so a value can never close the script element. The result is
-- | emitted through `Solid.DOM.element`, the only unescaped path in the view
-- | layer. Values are route-derived copy, never request data.
-- |
-- | JSON-LD is deliberately NOT a field of `RouteFacts`. The other per-route
-- | facts are values (a title, a description, an image URL); this one is a
-- | *shape* — a `WebSite` node versus an `Organization` node, with different
-- | fields entirely. Folding it into the record would mean a sum type inside a
-- | record, which is the same amount of `case` with an extra indirection.
-- |
-- | It stays a total match, so adding a route still fails here.
structuredData :: String -> String -> Lang -> Route -> Array JSX
structuredData baseUrl nonce lang route =
  case route of
    Home -> [ jsonLdScript nonce (websiteJsonLd baseUrl lang) ]
    About -> [ jsonLdScript nonce (aboutPageJsonLd baseUrl lang) ]
    Guarantees -> [ jsonLdScript nonce (pageJsonLd baseUrl lang Guarantees) ]
    Docs -> [ jsonLdScript nonce (pageJsonLd baseUrl lang Docs) ]

websiteJsonLd :: String -> Lang -> Array (Tuple String String)
websiteJsonLd baseUrl lang =
  [ Tuple "@context" "https://schema.org"
  , Tuple "@type" "WebSite"
  , Tuple "name" siteInfo.title
  , Tuple "url" (canonicalHref baseUrl lang Home)
  , Tuple "inLanguage" (htmlLang lang)
  , Tuple "description" ((routeFacts Home).description lang)
  ]

aboutPageJsonLd :: String -> Lang -> Array (Tuple String String)
aboutPageJsonLd baseUrl lang =
  [ Tuple "@context" "https://schema.org"
  , Tuple "@type" "AboutPage"
  , Tuple "name" ((routeFacts About).title lang)
  , Tuple "url" (canonicalHref baseUrl lang About)
  , Tuple "inLanguage" (htmlLang lang)
  , Tuple "description" ((routeFacts About).description lang)
  , Tuple "publisher"
      ( "{\"@type\":\"Organization\",\"name\":\""
          <> escapeJson siteInfo.title
          <> "\",\"url\":\""
          <> escapeJson baseUrl
          <> "\"}"
      )
  ]

pageJsonLd :: String -> Lang -> Route -> Array (Tuple String String)
pageJsonLd baseUrl lang route =
  [ Tuple "@context" "https://schema.org"
  , Tuple "@type" "WebPage"
  , Tuple "name" ((routeFacts route).title lang)
  , Tuple "url" (canonicalHref baseUrl lang route)
  , Tuple "inLanguage" (htmlLang lang)
  , Tuple "description" ((routeFacts route).description lang)
  ]

canonicalHref :: String -> Lang -> Route -> String
canonicalHref baseUrl lang route = baseUrl <> routeUrl lang (canonicalRoute route)

-- | The block itself. `text` escapes, which would break the JSON — so the body
-- | goes through `Solid.DOM.element`'s untyped child binding, the same closed
-- | path `inlineScript` uses. The `nonce` keeps it under the pinned CSP.
jsonLdScript :: String -> Array (Tuple String String) -> JSX
jsonLdScript nonce pairs =
  D.element "script"
    { type: "application/ld+json", nonce }
    [ text (jsonObject pairs) ]

-- | Minimal, deterministic JSON object emission over string values.
-- |
-- | Hand-written rather than `argonaut` so the escaping order is visible and
-- | testable: backslash first, then quote, then `<`. The order matters —
-- | escaping `<` first would let the later backslash pass rewrite the `\u003c`
-- | it just produced.
jsonObject :: Array (Tuple String String) -> String
jsonObject pairs =
  "{"
    <> intercalate ","
      (map (\(Tuple key value) -> "\"" <> escapeJson key <> "\":\"" <> escapeJson value <> "\"") pairs)
    <> "}"

-- | Escape `<` as `\u003c` (the JSON-LD XSS fix), plus `"` and `\` for valid
-- | JSON strings.
escapeJson :: String -> String
escapeJson =
  replaceAll (Pattern "\\") (Replacement "\\\\")
    >>> replaceAll (Pattern "\"") (Replacement "\\\"")
    >>> replaceAll (Pattern "<") (Replacement "\\u003c")
