-- | The two attributes `dom-indexed` cannot express, in one place.
-- |
-- | `DOM.HTML.Indexed.HTMLmeta` predates Open Graph, so it has no `property`
-- | attribute — and `og:*` tags require exactly that attribute name. `img` has
-- | no `loading` or `decoding`. Neither is a case for casting a typed prop
-- | (that would assert a promise the library does not keep), so both use
-- | `Solid.DOM.element`, which accepts unchecked attribute names.
-- |
-- | Confining them here is the point: `Solid.DOM.element` appears in exactly
-- | one module with a four-function API, instead of at every call site that
-- | needs an og tag. A gate rule pins that (Policy.Contract.untypedElementSeam).
module App.Layout.Attrs
  ( metaName
  , metaProperty
  , imgWithLoading
  , sourceWithSizes
  , openDialogButton
  , openDialogButtonWith
  , metaHttpEquiv
  , preloadImage
  , inertDiv
  , themeIcon
  , menuIcon
  , closeIcon
  , isOpen
  , dropdown
  , closeDropdownElement
  , isElementOpen
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Effect (Effect)
import Solid.DOM (element)
import Solid.DOM.HTML as H
import Solid.DOM.Aria as Aria
import Solid.JSX (JSX)
import Web.Event.Event (Event)
import Solid.Signal (Accessor)

-- | `og:title`, `og:image`, … — the attribute must literally be `property`.
metaProperty :: { content :: String, property :: String } -> JSX
metaProperty props =
  element "meta" { property: props.property, content: props.content } []

-- | The plain `name=` meta tag, kept here so a head builder never mixes the
-- | two call shapes.
metaName :: { content :: String, name :: String } -> JSX
metaName props =
  element "meta" { name: props.name, content: props.content } []

type ImgBox =
  { width :: Int
  , height :: Int
  }

type ImgInput =
  { src :: String
  , alt :: String
  , class :: String
  , box :: Maybe ImgBox
  , loading :: String
  , decoding :: String
  , fetchPriority :: Maybe String
  }

-- | An `<img>` with `loading`, `decoding`, `width`/`height` and
-- | `fetchpriority` — none of which `DOM.HTML.Indexed.HTMLimg` declares in a
-- | row a caller can leave out. `purs-solid` has no `Maybe`-shaped attribute,
-- | so absence is a branch, not a null to interpolate: an attribute this
-- | function is not given is an attribute the document does not claim.
-- |
-- | The box is the image's intrinsic size. Pass `Nothing` when the CSS sizes
-- | the element on both axes (`h-full w-full object-cover`), because then a
-- | ratio attribute would only contradict the real one.
imgWithLoading :: ImgInput -> JSX
imgWithLoading props = case props.box, props.fetchPriority of
  Nothing, Nothing ->
    element "img"
      { src: props.src
      , alt: props.alt
      , class: props.class
      , loading: props.loading
      , decoding: props.decoding
      }
      []
  Nothing, Just priority ->
    element "img"
      { src: props.src
      , alt: props.alt
      , class: props.class
      , loading: props.loading
      , decoding: props.decoding
      , fetchpriority: priority
      }
      []
  Just box, Nothing ->
    element "img"
      { src: props.src
      , alt: props.alt
      , class: props.class
      , width: box.width
      , height: box.height
      , loading: props.loading
      , decoding: props.decoding
      }
      []
  Just box, Just priority ->
    element "img"
      { src: props.src
      , alt: props.alt
      , class: props.class
      , width: box.width
      , height: box.height
      , loading: props.loading
      , decoding: props.decoding
      , fetchpriority: priority
      }
      []

-- | A `<button>` that opens a dialog through Invoker Commands
-- | (`command` / `commandfor`), which `DOM.HTML.Indexed.HTMLbutton` does not
-- | declare. The dialog opens on the first click even before any JavaScript has
-- | run, which is why a dialog here is a native `<dialog>` rather than a Solid
-- | portal.
-- |
-- | Emits no `data-*` marker: the mounter that watched for one is retired
-- | (ADR-017), and the command itself is the whole protocol.
-- |
-- | This module renders nothing today, on purpose: it is the typed emitter an
-- | application adopts when it adds a dialog, and the FFI allowlist entry the
-- | shape needs (`command` is not in `dom-indexed`'s row) costs nothing until
-- | then.
openDialogButton
  :: { class :: String
     , label :: Maybe String
     , ariaControls :: String
     , ariaHaspopup :: String
     , target :: String
     , plate :: Int
     }
  -> JSX
openDialogButton props = openDialogButtonWith props []

-- | The same button with children — a thumbnail is the image itself, not a
-- | label, so the picture is the button's content.
openDialogButtonWith
  :: forall r
   . { class :: String
     , label :: Maybe String
     , ariaControls :: String
     , ariaHaspopup :: String
     , target :: String
     , plate :: Int
     | r
     }
  -> Array JSX
  -> JSX
-- Two shapes, not one with a nullable attribute. `aria-label=""` is not the
-- same as no `aria-label`: an empty accessible name *overrides* the content,
-- so a button whose only label was its visible text becomes nameless (axe:
-- "buttons must have discernible text"). Absence has to be a branch.
--
-- The `where` exists to keep the decision in one place: `AtLeastOne` lets the
-- type checker see both arms, and the two renderers below stay literal.
openDialogButtonWith props children = case props.label of
  Nothing ->
    element "button"
      { type: "button"
      , class: props.class
      -- Explicit `tabindex`, not a redundant default. Safari on macOS with
      -- "Keyboard navigation" below "All controls" (`AppleKeyboardUIMode`
      -- 0/1, the default) Tabs only to elements that carry a tabindex of
      -- their own; a bare `<button>` is skipped along with every other form
      -- control. Measured on a two-plate project: plain Tab reached the
      -- carousel's indicators (ui-sdk sets one) and skipped the plates, the
      -- viewport and both step buttons, so the lightbox could not be opened
      -- by keyboard at all. Option-Tab is Safari's escape hatch, but
      -- requiring a modifier to reach the primary control of a page is not
      -- accessible.
      , tabindex: 0
      -- The command *value* is the argument the Invoker Command has no field
      -- for: a dialog that pages through items reads it back to land on the
      -- one the visitor clicked. It travels as the command's value rather than
      -- a `data-*` marker, because ADR-017 retired the mounter that watched
      -- for one.
      , command: "show-modal"
      , commandfor: props.target
      , value: show props.plate
      , "aria-haspopup": popupKind props.ariaHaspopup
      , "aria-controls": props.ariaControls
      }
      children
  Just label ->
    element "button"
      { type: "button"
      , class: props.class
      -- Same reason as the branch above: Safari's limited Tab skips a button
      -- without an explicit tabindex.
      , tabindex: 0
      , command: "show-modal"
      , commandfor: props.target
      , value: show props.plate
      , "aria-haspopup": popupKind props.ariaHaspopup
      , "aria-controls": props.ariaControls
      , "aria-label": label
      }
      children

-- | `<link rel=preload as=image>` with a responsive ladder. `as`,
-- | `imagesrcset` and `imagesizes` are outside `HTMLlink`'s row, so this is the
-- | third (and last) untyped seam: exactly the attributes `dom-indexed` predates.
preloadImage :: { href :: String, srcset :: String, sizes :: String, type :: String } -> JSX
preloadImage props =
  element "link"
    { rel: "preload"
    , href: props.href
    , as: "image"
    , type: props.type
    , imagesrcset: props.srcset
    , imagesizes: props.sizes
    , fetchpriority: "high"
    }
    []

-- | `meta http-equiv=...` is in the typed row, so this is a plain `H.meta`.
metaHttpEquiv :: { httpEquiv :: String, content :: String } -> JSX
metaHttpEquiv props = H.meta { httpEquiv: props.httpEquiv, content: props.content }

-- | A `<div>` that goes `inert` when the accessor says so.
-- |
-- | `inert` is not a CSS state: it removes the subtree from hit-testing, the
-- | tab order, and the accessibility tree at once, which is what the page
-- | behind an open drawer needs. `DOM.HTML.Indexed.HTMLdiv` does not declare
-- | it, so it goes through the same single `Solid.DOM.element` seam as the
-- | rest of this module. `AttrValue Boolean` sets the bare attribute when true
-- | and removes it when false, and `ToBinding (Accessor Boolean)` keeps the
-- | binding live, so the attribute follows the drawer without a re-render.
-- |
-- | `data-inert` would be worse than useless: it looks like the attribute in a
-- | test but changes nothing in the browser.
inertDiv :: Accessor Boolean -> { class :: String } -> Array JSX -> JSX
inertDiv inert props children =
  element "div" { class: props.class, inert: inert } children

-- | The `aria-haspopup` vocabulary, kept as a `String` at the call site so this
-- | module is the only place that knows the closed set.
popupKind :: String -> Aria.HasPopup
popupKind = case _ of
  "listbox" -> Aria.Listbox
  "tree" -> Aria.Tree
  "grid" -> Aria.Grid
  "dialog" -> Aria.Dialog
  _ -> Aria.Menu

-- | A `<source>` with `srcset` and `sizes`, neither of which
-- | `DOM.HTML.Indexed.HTMLsource` declares (it predates responsive images).
sourceWithSizes :: { type :: String, srcset :: String, sizes :: String } -> JSX
sourceWithSizes props =
  element "source"
    { type: props.type
    , srcset: props.srcset
    , sizes: props.sizes
    }
    []

-- | A `<details>` disclosure bound to a signal.
-- |
-- | `dom-indexed`'s `HTMLdetails` row has `open` but no `ontoggle`, and SVG is
-- | not in it at all, so this is one more member of the same sanctioned seam:
-- | shapes the typed layer cannot express, kept in this module.
dropdown
  :: { id :: String
     , isOpen :: Accessor Boolean
     , onToggle :: Event -> Effect Unit
     }
  -> Array JSX
  -> JSX
dropdown props children =
  element "details"
    { class: "dropdown dropdown-end"
    , id: props.id
    , open: props.isOpen
    , onToggle: props.onToggle
    }
    children

foreign import detailsOpen :: Event -> Boolean

foreign import closeElement :: String -> Effect Unit

foreign import elementOpen :: String -> Boolean

-- | Whether the `<details>` with this id is open *right now*, read off the
-- | element.
-- |
-- | The signal is the wrong witness in the first task after a click: `toggle`
-- | is queued, so the element is open while the signal still reads closed. A
-- | dismissal path that trusts the signal alone lets Escape through in exactly
-- | the window a keyboard user is most likely to press it.
isElementOpen :: String -> Boolean
isElementOpen = elementOpen

-- | Close a disclosure by id.
-- |
-- | The signal and the element are two writers of one fact, and the element's
-- | own `toggle` arrives a task late. Closing both keeps the dismissal honest
-- | in that window instead of depending on which one lands first.
closeDropdownElement :: String -> Effect Unit
closeDropdownElement = closeElement

-- | An annotated empty child list. Without the annotation `element "path" {} []`
-- | leaves the children type ambiguous, because an empty array could be a text
-- | binding or a list of nodes.
noChildren :: Array JSX
noChildren = []

-- | Whether a `<details>` is open, read from the element the listener is on.
-- |
-- | `Solid.Internal.Props` (where `purs-solid` reads `checked` for a checkbox)
-- | is internal, and `solid-js` does not hand the underlying event to a handler — it
-- | wraps it, so the event has no `target`. `currentTarget` survives that
-- | wrapping, so this reads the disclosure's own state rather than guessing at
-- | the event's shape.
isOpen :: Event -> Effect Boolean
isOpen event = pure (detailsOpen event)

-- | One theme glyph. SVG is a separate namespace from HTML and `dom-indexed`
-- | has no row for it, so this is the same sanctioned seam as `og:*`: attribute
-- | names the typed layer cannot express, in one module.
themeIcon :: String -> String -> JSX
themeIcon mode d =
  element "svg"
    { xmlns: "http://www.w3.org/2000/svg"
    , class: "h-5 w-5"
    , fill: "none"
    , viewBox: "0 0 24 24"
    , stroke: "currentColor"
    , "stroke-width": "2"
    , "stroke-linecap": "round"
    , "stroke-linejoin": "round"
    , "data-theme-icon": mode
    -- The trigger's `aria-label` already names the control, and three icons
    -- would otherwise read as three unlabelled graphics.
    , "aria-hidden": true
    }
    [ element "path" { d } noChildren ]

-- | The hamburger glyph. The mobile trigger shipped as a `btn` whose only
-- | child was an `sr-only` span, so it rendered as an empty outlined square —
-- | the control was reachable and activated correctly, but it looked like a
-- | glitch. `aria-hidden` because the button's own `aria-label` names it.
menuIcon :: JSX
menuIcon =
  element "svg"
    { xmlns: "http://www.w3.org/2000/svg"
    , class: "h-5 w-5"
    , fill: "none"
    , viewBox: "0 0 24 24"
    , stroke: "currentColor"
    , "stroke-width": "2"
    , "stroke-linecap": "round"
    , "stroke-linejoin": "round"
    , "aria-hidden": true
    }
    [ element "path" { d: "M4 6h16M4 12h16M4 18h16" } noChildren ]

-- | The close glyph, the hamburger's counterpart.
-- |
-- | The drawer's close control rendered the literal string "Close menu" — a
-- | wide word where the trigger it mirrors is a 3rem square holding a glyph.
-- | The drawer header therefore carried the wordmark and a text button of
-- | similar visual weight, and the control read as navigation rather than as
-- | the way out. This is the same 24-unit grid, the same 2-unit stroke and the
-- | same `h-5 w-5` box as `menuIcon`, so opening and closing the drawer are the
-- | same affordance drawn twice.
closeIcon :: JSX
closeIcon =
  element "svg"
    { xmlns: "http://www.w3.org/2000/svg"
    , class: "h-5 w-5"
    , fill: "none"
    , viewBox: "0 0 24 24"
    , stroke: "currentColor"
    , "stroke-width": "2"
    , "stroke-linecap": "round"
    , "stroke-linejoin": "round"
    , "aria-hidden": true
    }
    [ element "path" { d: "M6 6l12 12M18 6L6 18" } noChildren ]
