-- | The ui-sdk behavior seam (ADR-019).
-- |
-- | ## Why this module exists
-- |
-- | The app owns *markup and styling* (DaisyUI classes, `App.Ui.*` primitives)
-- | and, before this module, owned the carousel's *behavior* too:
-- | `Browser.PlateStage` read `scrollLeft` and `clientWidth` through FFI,
-- | divided them into an index, clamped it, and translated Arrow/Home/End keys
-- | into scroll writes. That behavior is where the bugs were, and none of it
-- | was testable through an interface — only through a browser.
-- |
-- | `@ui-sdk/solid`'s Carousel supplies that behavior: scroll observation,
-- | page changes, keyboard handling, per-slide `aria-roledescription`, and
-- | `aria-disabled` on the step buttons. This module is the whole surface the
-- | app sees of it. Callers never import ui-sdk, never see a `createComponent`,
-- | and never learn which primitive is behind the slot.
-- |
-- | ## Scope, deliberately
-- |
-- | Only the carousel is here, and the other three layers were ruled out by a
-- | measurement rather than by preference (ADR-019):
-- |
-- | - `Drawer`, `Menu`, and `Dialog` cannot be *imported* on the server: their
-- |   `popup` module calls Solid's `template()` at top level and throws
-- |   `Client-only API called on the server side`. Every page here is rendered
-- |   with `renderToString` and hydrated from the same tree, so this is not a
-- |   no-JS trade — the modules cannot be in the document at all.
-- | - When they do run, they contribute nothing behind a mount point, and the
-- |   drawer's links, the menu's links, and the lightbox's photos are in the
-- |   first byte on purpose.
-- |
-- | The carousel earned its adapter because scroll observation, page
-- | arithmetic, and arrow/Home/End handling are not in the platform, and it
-- | renders on both sides.
-- |
-- | ## Adapter discipline
-- |
-- | `App.Ui.Sdk.js` is plumbing: props in, ui-sdk parts out. No app logic, no
-- | markup decisions, no styling. Everything the caller can vary is a field on
-- | `Behavior`. Everything ui-sdk requires but the app must not know about
-- | (part composition, `createComponent` nesting, which compiled tree is
-- | server-side) stays behind this line. Per ADR-003 and ADR-019.
module App.Ui.Sdk
  ( Behavior
  , Layer(..)
  , Side(..)
  , layerName
  , defaultBehavior
  , renderBehavior
  , isAvailable
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Effect (Effect)
import Solid.JSX (JSX)

-- | Which primitive backs a behavior.
-- |
-- | A closed type with one inhabited member today. The other constructors are
-- | kept because they name the behaviors the adapter is *prepared* for and
-- | because `renderBehavior`'s totality is what lets a caller switch on a layer
-- | without a `Maybe`. `renderBehavior` throws for an unadopted layer rather
-- | than silently rendering nothing, so adding one is a visible change.
data Layer = Dialog | Drawer | Menu | Carousel

derive instance eqLayer :: Eq Layer
derive instance ordLayer :: Ord Layer

instance showLayer :: Show Layer where
  show = case _ of
    Dialog -> "dialog"
    Drawer -> "drawer"
    Menu -> "menu"
    Carousel -> "carousel"

-- | Drawer edge. Meaningful only when `Layer` is `Drawer`; ui-sdk ignores it
-- | otherwise, and so does `defaultBehavior`.
data Side = Start | End

derive instance eqSide :: Eq Side
derive instance ordSide :: Ord Side

instance showSide :: Show Side where
  show = case _ of
    Start -> "start"
    End -> "end"

-- | The name the adapter dispatches on, and the reason `Behavior.layer` is a
-- | `String` rather than the `Layer` it was built from.
-- |
-- | The adapter used to read `layer.constructor.name`. That is correct in
-- | development and silently wrong in the browser bundle: minification renames
-- | the constructor, so `Carousel` arrived as `n`, the adapter threw
-- | `no adapter for n`, hydration aborted, and the page rendered its server
-- | markup as a still image — slides present, no pager, no scroll. A name that
-- | survives minification has to be a value, not a runtime identity.
layerName :: Layer -> String
layerName = show

-- | Everything a caller can vary about a behavior.
-- |
-- | Deliberately flat, and deliberately *values* rather than signals. `page` is
-- | a `Int` read at render time, with `onPageChange` to write it back. That is
-- | what keeps one signal authoritative instead of the scroll position and a
-- | signal disagreeing after hydration — the same reason `Layout.Shell` binds
-- | `checked` and `onChange` together.
-- |
-- | `rootClass` and `viewportClass` exist because the seam owns behavior and
-- | the app owns styling: DaisyUI and the project's BEM selectors keep applying
-- | unchanged, which is what lets the CSS contract tests stay meaningful.
type Behavior =
  { layer :: String
  , open :: Boolean
  , label :: String
  , side :: Side
  , prevLabel :: String
  , nextLabel :: String
  -- | One thumbnail per slide, in slide order. Empty renders no indicator
  -- | group at all, which is what a two-slide carousel wants.
  , thumbs :: Array JSX
  , thumbClass :: String
  , thumbGroupLabel :: String
  , rootClass :: String
  , viewportClass :: String
  , prevClass :: String
  , nextClass :: String
  , items :: Array { value :: String, label :: String }
  -- | Optional controlled page. `Nothing` leaves the page to the primitive,
  -- | which is what a carousel wants: passing a constant would re-assert it on
  -- | every step and undo the user's press. `onPageChange` still reports where
  -- | it landed, so the app can mirror it without owning it.
  , page :: Maybe Int
  , onOpenChange :: Boolean -> Effect Unit
  , onPageChange :: Int -> Effect Unit
  }

-- | The behavior a component starts from: closed, labelled, at page zero.
defaultBehavior :: (Boolean -> Effect Unit) -> Behavior
defaultBehavior onOpenChange =
  { layer: layerName Carousel
  , open: false
  , label: ""
  , side: End
  , prevLabel: ""
  , nextLabel: ""
  , thumbs: []
  , thumbClass: ""
  , thumbGroupLabel: ""
  , rootClass: ""
  , viewportClass: ""
  , prevClass: ""
  , nextClass: ""
  , items: []
  , page: Nothing
  , onOpenChange
  , onPageChange: \_ -> pure unit
  }

-- | Render a behavior around some slides.
-- |
-- | `slides` go inside the carousel's content; each becomes one snap item.
-- | `thumbs` go inside ui-sdk's indicator group, in the same order, and become
-- | its roving `tab` stops: the library supplies the `tablist` role, the single
-- | tab stop, `aria-selected`, `aria-controls`, and Arrow/Home/End, so the
-- | thumbnail strip is keyboard-navigable without the app handling a key.
-- | `chrome` is app-owned markup the behavior must not interpret — the pager
-- | status text, a kicker — appended inside the behavior's root so a caller's
-- | `role="status"` stays a child of the region it describes.
-- |
-- | Children travel **inside** the record, not as a curried second argument. A
-- | curried FFI would make PureScript call `renderBehavior(b)(cs)` while a
-- | natural Solid adapter reads that as `renderBehavior(b)` returning the
-- | element — and an element is callable — so a wrong child list would fail
-- | deep inside the renderer instead of at the seam. One argument keeps the
-- | adapter a plain function of a record, which is also what makes it testable
-- | without a component context.
foreign import renderBehavior
  :: { behavior :: Behavior, slides :: Array JSX, chrome :: Array JSX }
  -> JSX

-- | Whether the ui-sdk bundle is present. Used by `SpecDocument` to skip
-- | behavior assertions in a build that did not compile it, so the suite
-- | reports "not built" rather than a misleading pass.
foreign import isAvailable :: Boolean
