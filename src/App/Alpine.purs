-- | Alpine.js integration — the single seam between server-rendered HTML and
-- | browser interactivity.
-- |
-- | Owns the swap target ID, the AJAX detection header, the `spaLink` helper,
-- | and every Alpine attribute the app is allowed to emit.
-- |
-- | ## Why expressions are a type, not a String
-- |
-- | Alpine attribute values are JavaScript. While `xData`, `onClick`, and
-- | friends took a `String`, every call site hand-wrote unchecked JS inside a
-- | PureScript string literal — a typo in `"menuOpen = false"` compiled fine
-- | and failed in the browser, with Playwright as the only net. That was the
-- | one place in this stack where the compiler could not see a runtime error.
-- |
-- | `Expr` is abstract: this module exports the type but not its constructor,
-- | so an expression can only be *generated* by a builder below. Hand-written
-- | JS at a call site is now a type error, not a convention violation.
-- |
-- | Mirroring the `Html` ADT's refusal of an unescaped-HTML constructor
-- | (ADR-001), there is deliberately **no** escape hatch. A new interaction shape
-- | is added as a named builder here — reviewed once, asserted by
-- | ContractSpec — rather than improvised at a call site.
module App.Alpine
  ( contentTarget
  , alpineRequestHeader
  , spaLink
  , Expr
  , renderExpr
  , xDataFlag
  , xShowFlag
  , xShowNotFlag
  , setFlag
  , toggleFlag
  , ariaExpandedFlag
  , themeToggle
  , onClick
  , onClickOutside
  , onKeydownEscapeWindow
  , onMouseenter
  , prefetchHover
  , xTargetPush
  , xCloak
  , xSync
  , xAutofocus
  ) where

import Prelude

import App.Html (Attr, Html, attr, el, flag, href)
import Data.Array ((:))
import Data.I18n (Lang)
import Data.Route (Navigation(..), Route, navigationFor, routeUrl)

-- ============================================================================
-- Constants — the contract between server fragments and Alpine AJAX
-- ============================================================================

-- | The DOM element ID that Alpine AJAX swaps on navigation.
-- | Used by: Page.purs (defines the target), spaLink (targets it),
-- | Main.purs (fragment response must contain it).
contentTarget :: String
contentTarget = "content"

-- | The request header that Alpine AJAX sends on click navigation.
-- | The server checks this (AND ?_frag=1 in the URL) to return a fragment
-- | instead of a full page. See App.Main.isFragmentRequest.
alpineRequestHeader :: String
alpineRequestHeader = "x-alpine-request"

-- ============================================================================
-- Expr — a generated Alpine/JS expression
-- ============================================================================

-- | An Alpine expression. Abstract by design: the constructor is not exported,
-- | so values come only from the builders in this module.
newtype Expr = Expr String

-- | The rendered expression text. Exported so tests can assert on the
-- | generated JS; not needed in order to build attributes.
renderExpr :: Expr -> String
renderExpr (Expr s) = s

-- | JS boolean literal.
boolLit :: Boolean -> String
boolLit true = "true"
boolLit false = "false"

-- ============================================================================
-- Expression builders — the vocabulary of interactions the app supports
-- ============================================================================

-- | Assign a boolean flag: `setFlag "open" false` → `open = false`
setFlag :: String -> Boolean -> Expr
setFlag name value = Expr (name <> " = " <> boolLit value)

-- | Invert a boolean flag: `toggleFlag "open"` → `open = !open`
toggleFlag :: String -> Expr
toggleFlag name = Expr (name <> " = !" <> name)

-- | Theme toggle: flip the `dark` class on `<html>` and persist the choice.
-- |
-- | The one multi-statement expression in the app. It lives here as a single
-- | named value so it is written once, reviewed once, and asserted by
-- | ContractSpec — rather than retyped at a call site.
themeToggle :: Expr
themeToggle = Expr
  ( "document.documentElement.classList.toggle('dark'); "
      <> "localStorage.setItem('theme', document.documentElement.classList.contains('dark') ? 'dark' : 'light')"
  )

-- | Fetch this link's fragment on hover. Sends the `x-alpine-request` header
-- | so the server answers with a fragment, which the browser caches — the
-- | subsequent click then resolves with no round-trip.
prefetchExpr :: Expr
prefetchExpr = Expr
  ("fetch($el.href, {headers: {'" <> alpineRequestHeader <> "': 'true'}})")

-- ============================================================================
-- Attribute constructors
-- ============================================================================

-- | Alpine component scope holding one boolean flag:
-- | `xDataFlag "open" false` → `x-data="{ open: false }"`
xDataFlag :: String -> Boolean -> Attr
xDataFlag name value =
  attr "x-data" ("{ " <> name <> ": " <> boolLit value <> " }")

-- | Visible while the flag is true.
xShowFlag :: String -> Attr
xShowFlag name = attr "x-show" name

-- | Visible while the flag is false.
xShowNotFlag :: String -> Attr
xShowNotFlag name = attr "x-show" ("!" <> name)

-- | `aria-expanded` bound to a boolean flag. Ties the accessible state to the
-- | same flag that drives visibility, so the two cannot drift apart.
ariaExpandedFlag :: String -> Attr
ariaExpandedFlag name = attr ":aria-expanded" (name <> ".toString()")

-- | Hide element until Alpine initializes (boolean attribute, no value).
xCloak :: Attr
xCloak = flag "x-cloak"

-- | Sync state across Alpine components (boolean attribute).
xSync :: Attr
xSync = flag "x-sync"

-- | Alpine AJAX navigation target. Takes the DOM element ID to swap.
xTargetPush :: String -> Attr
xTargetPush = attr "x-target.push"

-- | Focus management (boolean attribute).
xAutofocus :: Attr
xAutofocus = flag "x-autofocus"

-- ============================================================================
-- Event handlers — every one takes a generated Expr
-- ============================================================================

onClick :: Expr -> Attr
onClick e = attr "@click" (renderExpr e)

onClickOutside :: Expr -> Attr
onClickOutside e = attr "@click.outside" (renderExpr e)

onKeydownEscapeWindow :: Expr -> Attr
onKeydownEscapeWindow e = attr "@keydown.escape.window" (renderExpr e)

onMouseenter :: Expr -> Attr
onMouseenter e = attr "@mouseenter" (renderExpr e)

-- | Hover prefetch attribute — see `prefetchExpr`.
prefetchHover :: Attr
prefetchHover = onMouseenter prefetchExpr

-- ============================================================================
-- SPA link helper
-- ============================================================================

-- | Navigation link, Alpine AJAX enhanced when the target route allows it.
-- |
-- | For a `Fragment` route this bakes in `x-target.push` (swap the content
-- | target) and hover prefetch, so a click swaps `#content` in place.
-- |
-- | For a `FullDocument` route it degrades to a plain anchor: no swap target,
-- | no fragment prefetch. Routes that own browser state with a mount/dispose
-- | lifecycle must not be swapped into `#content`, and that decision lives on
-- | the route (`Data.Route.navigationFor`) rather than at each call site — so
-- | linking to such a route is safe from anywhere, including from links
-- | written before the route existed.
-- |
-- | With JS disabled this is a normal `<a>` either way — the href is real.
-- | Additional attributes (class, aria-label, …) pass through.
spaLink :: Lang -> Route -> Array Attr -> Array Html -> Html
spaLink lang route extraAttrs children =
  el "a" (href (routeUrl lang route) : ajaxAttrs <> extraAttrs) children
  where
  ajaxAttrs = case navigationFor route of
    Fragment -> [ xTargetPush contentTarget, prefetchHover ]
    FullDocument -> []
