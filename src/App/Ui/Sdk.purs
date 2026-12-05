-- | The ui-sdk seam (ADR-019, ADR-026).
-- |
-- | ## Why this module exists
-- |
-- | This framework owns *markup and styling* (DaisyUI classes, `App.Ui.*`
-- | primitives). It does not own *behavior*: focus trapping, escape handling,
-- | outside-press dismissal, roving tabindex, scroll-snap observation, page
-- | arithmetic, `prefers-color-scheme` tracking, and storage round-trips are
-- | where the bugs live, and none of them is testable without a browser.
-- |
-- | `@ui-sdk/solid` supplies all of it behind documented, accessible parts.
-- | This module is the whole surface the app sees of it: callers never import
-- | ui-sdk, never see a controller object, and never write an event listener
-- | for something a primitive already owns.
-- |
-- | ## The rule (ADR-026)
-- |
-- | If ui-sdk ships a part, prop or callback for a behavior, the app uses it.
-- | A hand-rolled equivalent needs an entry in `Policy.Contract` with a written
-- | reason, exactly like `ffiAllowlist`; the gate fails otherwise.
-- |
-- | ## What this module is *not*
-- |
-- | It marshals. It takes PureScript values, hands them to ui-sdk components,
-- | and reports callbacks back as `Effect Unit`. It does not re-derive
-- | behavior: no key forwarding, no scroll arithmetic, no page mirroring. Every
-- | one of those was a bug at some point — a re-dispatched `keydown` that
-- | duplicated the viewport's own handling, a `plate * slideWidth` that landed
-- | between snap points, a page mirror written from the wrong callback that
-- | left the caption 600-900ms behind the thumbnail.
-- |
-- | ## Two compiled trees
-- |
-- | ui-sdk ships unprocessed `.jsx` under its `solid` export condition, and esbuild
-- | cannot compile it: Solid 2 moved JSX behind `@solidjs/web`, whose
-- | `jsx-runtime` exports no generic `jsx`. `scripts/build-ui-sdk.js` therefore
-- | runs `@solidjs/compiler` twice — `ssr` for the server bundle, `dom` for the
-- | browser one — exactly as `purs-solid`'s own Vite plugin does. `isServer`
-- | below is the same flag `@solidjs/web` resolves by, so the tree and the
-- | runtime cannot disagree.
module App.Ui.Sdk
  ( Behavior
  , CarouselController
  , DrawerHandle
  , CloseProps
  , DrawerProps
  , MenuProps
  , RadioGroupProps
  , RadioItem
  , Layer(..)
  , Side(..)
  , defaultBehavior
  , chromePreferences
  , drawerClose
  , createDrawerHandle
  , drawerCloseButton
  , isAvailable
  , radioItems
  , setThemePreference
  , openDrawer
  , layerName
  , renderBehavior
  , renderDrawer
  , renderMenu
  , setPage
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Effect (Effect)
import Solid.JSX (JSX)
import Solid.Signal (Accessor)

-- | Which primitive backs a behavior.
-- |
-- | A closed set, on purpose. Adding a primitive is a deliberate edit here and
-- | a name added to `COMPONENTS` in `scripts/build-ui-sdk.js`, not something a
-- | feature can do by accident.
data Layer
  = Carousel
  | Drawer
  | Menu

derive instance eqLayer :: Eq Layer

instance showLayer :: Show Layer where
  show = case _ of
    Carousel -> "carousel"
    Drawer -> "drawer"
    Menu -> "menu"

-- | The name a `Behavior` carries. A string, never `constructor.name`:
-- | minification renames constructor functions, so an identity check passes in
-- | development and throws `no adapter for n` in the served bundle — which
-- | aborted hydration on a live page whose server markup still looked perfect.
layerName :: Layer -> String
layerName = show

-- | The edge a drawer enters from. `show` is its wire value.
data Side = Start | End | Bottom

derive instance eqSide :: Eq Side

instance showSide :: Show Side where
  show = case _ of
    Start -> "start"
    End -> "end"
    Bottom -> "bottom"

-- | A ui-sdk carousel controller. Opaque: the app calls `setPage` and nothing
-- | else, so it never learns the shape of the thing it is paging.
foreign import data CarouselController :: Type

-- | A drawer controller, for opening the drawer from outside its own parts.
-- | The shell does not need one today; it exists so a second entry point is a
-- | prop rather than a second event listener.
foreign import data DrawerHandle :: Type

-- | Go to a page (1-based), clamped to the pages there are. `false` when it was
-- | cancelled, when the page is not a whole number, or when the carousel is
-- | already there.
foreign import setPage :: CarouselController -> Int -> Effect Boolean

-- | Open a drawer from code.
foreign import drawerOpenImpl :: DrawerHandle -> Effect Unit

-- | Close a drawer from code.
foreign import drawerClose :: DrawerHandle -> Effect Unit

-- | Everything a carousel caller can vary.
-- |
-- | Deliberately flat, and deliberately *values* rather than signals, except
-- | where a signal is the point (the page, which the caller mirrors to render a
-- | caption in step with the scroll).
type Behavior =
  { layer :: String
  , open :: Boolean
  , label :: String
  , side :: Side
  , prevLabel :: String
  , nextLabel :: String
  -- | One thumbnail per slide, in slide order. Empty renders no indicator
  -- | group at all, which is what a single-slide carousel wants.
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
  -- | it landed, so the caller can mirror it without owning it.
  , page :: Maybe Int
  -- | Focus the viewport when the carousel is inside a modal. See the
  -- | `CarouselViewport` docs: it "takes focus for the arrow keys", so naming
  -- | it with `autofocus` is what puts a keyboard user where the keys work.
  -- | Never set for an in-page carousel: `autofocus` on a non-modal element
  -- | fires at document load and would steal focus on arrival.
  , autofocus :: Boolean
  -- | Receive the controller once it exists, so a caller can page from outside.
  , onController :: CarouselController -> Effect Unit
  , onOpenChange :: Boolean -> Effect Unit
  -- | One callback, wired to both of the primitive's: the live `onPageChange`
  -- | (fires the moment a page is committed, for every reason — `next-press`,
  -- | `swipe`, `scroll`, `imperative`) and the settle-time
  -- | `onPageChangeComplete`. The live write keeps a caption or pager in step
  -- | with the tab that moved; the settle write is what corrects the mirror
  -- | when a gesture resolves backwards, since an aborted swipe ends on a page
  -- | the live callback never reported.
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
  , autofocus: false
  , onController: \_ -> pure unit
  , onOpenChange
  , onPageChange: \_ -> pure unit
  }

-- | Render a carousel behavior around some slides.
foreign import renderBehavior
  :: { behavior :: Behavior, slides :: Array JSX, chrome :: Array JSX } -> JSX

-- | Render a drawer.
-- |
-- | Mirrors ui-sdk's documented composition: the trigger is the caller's
-- | button, the backdrop is the drawer's own (it manages opacity), and the
-- | sheet is the content. `DrawerBackdrop`, escape handling, focus trapping,
-- | page inertness and outside-press dismissal are the component's business.
-- | A drawer, without a trigger.
-- |
-- | The trigger lives in the header, and the drawer's sheet is a sibling of
-- | the page. ui-sdk supports exactly this split ("Opening from Anywhere"): one
-- | `createDrawerController()` connects a trigger anywhere to the sheet. So this
-- | renders the controller, the backdrop and the sheet, hands the controller
-- | back through `onController`, and the app's hamburger calls `openDrawer`.
-- |
-- | `DrawerBackdrop` manages its own opacity, escape and outside-press
-- | dismissal are the component's, and `modal: true` makes the page behind
-- | inert and non-scrolling -- all three were hand-written here before.
type DrawerProps =
  { id :: String
  -- | The controller shared with the trigger that opens this drawer.
  , controller :: DrawerHandle
  -- | The edge to enter from, already shown to its wire value (`"start"`,
  -- | `"end"`, `"bottom"`). A `Side` value cannot cross the FFI: a PureScript
  -- | constructor arrives in JavaScript as an object, and ui-sdk writes
  -- | `data-side` straight from the prop, so the attribute read
  -- | `data-side="[object Object]"` and every side animation was dead.
  , side :: String
  , sheetClass :: String
  , sheetLabel :: String
  , onOpenChange :: Boolean -> Effect Unit
  -- | A builder, not a value. `DrawerClose` (and any other part) reads the
  -- | drawer's context when it is *created*, so content built before the root
  -- | exists throws "`<DrawerClose> must be used inside <Drawer>`".
  , content :: Unit -> JSX
  }

foreign import renderDrawer :: DrawerProps -> JSX

-- | Open the drawer from a control elsewhere in the page.
foreign import openDrawer :: DrawerHandle -> Effect Unit

-- | A `DrawerClose` control. Renders a real `<button>`; the drawer closes it.
-- |
-- | Kept here rather than as bare markup because `DrawerClose` carries the
-- | semantics and the drawer's own close path, which an `onClick` shim would
-- | have to reproduce.
type CloseProps =
  { class :: String
  , label :: String
  -- | The glyph. A builder, so it is realised inside the part rather than
  -- | before the drawer exists.
  , icon :: Unit -> JSX
  }

foreign import drawerCloseButton :: CloseProps -> JSX

-- | The controller a drawer and its trigger share.
-- |
-- | `createDrawerController` is documented as the way to "open the drawer from
-- | anywhere", and it is created *before* either part is built. That matters:
-- | the header's trigger and the sheet are siblings, so a controller discovered
-- | after the fact would have to reach the trigger through a signal, and the
-- | trigger would render inert until that signal updated.
foreign import createDrawerHandle :: Effect DrawerHandle

-- | One item in a menu radio group. `href` makes it a native anchor.
-- |
-- | `keepScroll` marks a navigation that is the *same view in another
-- | language* rather than a new page, so the document swap carries the scroll
-- | position across instead of jumping to the top. Only the language menu sets
-- | it; see `App.Layout.LangScroll`.
type RadioItem =
  { value :: String
  , label :: String
  , href :: String
  , keepScroll :: Boolean
  }

-- | A `MenuRadioGroup` of single-choice items. Build it with `renderMenu`'s
-- | lazy `items`, never at record-construction time.
-- |
-- | `value` is the current choice and `onValueChange` reports a new one, which
-- | is how the primitive describes a radio group. The group renders inside a
-- | `renderMenu`'s `items`, so it is a `JSX` value like any other item.
type RadioGroupProps =
  { name :: String
  -- | The class every item carries. The primitive owns the item's semantics and
  -- | state attributes; the app owns how it looks, so the DaisyUI recipe comes
  -- | through here rather than from a stylesheet rule keyed on `data-slot`.
  , itemClass :: String
  -- | An `Accessor` rather than a value: the group re-reads it, so the selected
  -- | item follows the preference without the caller re-rendering the menu.
  , value :: Accessor String
  , onValueChange :: String -> Effect Unit
  , items :: Array RadioItem
  }

foreign import radioItems :: RadioGroupProps -> JSX

-- | The `Preferences` element for the shell's theme choice.
-- |
-- | ui-sdk's `Preferences` renders one inline script as its first child that
-- | puts every saved value on its `data-*` attribute as the page loads, before
-- | hydration. That is what `Theme.themeInitScript` hand-wrote; this replaces it,
-- | `nonce` and all. The child is `display: contents`, so it adds no box.
-- |
-- | `onChange` mirrors the choice into the app so the trigger can draw the right
-- | glyph. The value `ui-sdk` keeps is the source of truth; this is a reader.
-- | `nonce` is the per-request CSP nonce on the server and `Nothing` in the
-- | browser, where `Preferences` emits no script.
foreign import chromePreferences :: Maybe String -> (String -> Effect Unit) -> JSX

-- | Write the theme preference. `createPreference` owns the value, the storage
-- | and the pre-paint script; this is the one call that changes it.
foreign import setThemePreference :: String -> Effect Unit

-- | Render a menu around a trigger and its items.
-- |
-- | `Menu` owns arrow-key roving, typeahead, Escape, outside-press dismissal
-- | and focus return. `items` are `MenuItem`s (actions) and the primitive's
-- | radio group is used when the menu is a single-choice list, which is what
-- | both the theme picker and the language picker are.
type MenuProps =
  { triggerClass :: String
  , triggerLabel :: String
  , triggerContent :: JSX
  , contentClass :: String
  , contentLabel :: String
  -- | Builders, not values. A part created outside its primitive's root throws
  -- | "Menu parts must be used inside <Menu>", because the context is provided by
  -- | the root and read at creation time. So each item is created lazily, inside
  -- | the menu's own children getter, rather than when the caller assembles the
  -- | record.
  , items :: Array (Unit -> JSX)
  }

foreign import renderMenu :: MenuProps -> JSX

-- | Whether the seam is compiled and loadable.
foreign import isAvailable :: Boolean
