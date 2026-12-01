-- | The site shell in `purs-solid` (ADR-017).
-- |
-- | The chrome the retired transport used to own with reactive `data-*`
-- | attributes now uses the reactive graph directly: two
-- | `Signal Boolean`s for the two dropdowns, one `Signal ThemeMode` for the
-- | theme, and real `onClick` handlers. There is no attribute protocol, no
-- | `data-*` vocabulary to keep in sync, and no second runtime interpreting
-- | it — the closed set of behaviours is a handful of typed functions.
-- |
-- | The behaviour is still progressively enhanced rather than JS-only:
-- |
-- | - The drawer is DaisyUI's `drawer-toggle` checkbox, so it opens and closes
-- |   with CSS alone; the menu links are plain anchors.
-- | - Both dropdowns are `<details>`, so they open on a click with no script.
-- |   The signal only *adds* outside-click and Escape dismissal.
-- | - The theme buttons write `data-theme` on `<html>` and the UA storage key;
-- |   before any interaction the server-rendered `data-theme` (set by the
-- |   pre-paint script in the head) already decided the palette.
-- |
-- | Every string is a typed `text` node. Nothing in this module can emit
-- | unescaped markup.
module App.Layout.Shell
  ( ShellProps
  , siteShell
  , dropdownItemClass
  , dropdownPanelClass
  ) where

import Prelude

import App.Layout.Attrs as Attrs
import App.Theme (ThemeMode(..), themeDarkName, themeLightName, themePrefAttribute, themeStorageKey)
import App.Ui.Templates.Contract as Contract
import App.Ui.TextTone as TextTone
import Data.Content (contactHref)
import Data.I18n (Lang(..), dict, htmlLang, langTag)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..), routeTitle, routeUrl)
import Data.String.Common (toUpper)
import Data.Tuple.Nested ((/\))
import DOM.HTML.Indexed.ButtonType (ButtonType(..))
import DOM.HTML.Indexed.InputType (InputType(..))
import Effect (Effect)
import Solid.DOM.Aria as Aria
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Reactivity (createEffect)
import Solid.Signal (Accessor, Setter, createSignal, get, set, untrack)
import Web.DOM.Element as Element
import Web.Storage.Storage as Storage
import Web.Event.Event (EventType(..), preventDefault)
import Web.Event.Event as Event
import Web.Event.EventTarget (addEventListener, eventListener, removeEventListener)
import Web.HTML.HTMLInputElement as HTMLInputElement
import Web.UIEvent.KeyboardEvent as KeyboardEvent
import Web.DOM.NonElementParentNode (getElementById)
import Web.HTML (window)
import Web.HTML.HTMLDocument as HTMLDocument
import Web.HTML.HTMLElement (click, focus, fromElement)
import Web.HTML.HTMLHtmlElement as HTMLHtmlElement
import Web.HTML.Window as Window

type ShellProps =
  { lang :: Lang
  , route :: Route
  , status :: Maybe { kind :: String, text :: String }
  , content :: JSX
  }

type Labels =
  { siteTitle :: String
  , brand :: String
  , menuLabel :: String
  , homeLabel :: String
  , aboutLabel :: String
  , guaranteesLabel :: String
  , docsLabel :: String
  , contactLabel :: String
  , langPt :: String
  , langEn :: String
  , langFr :: String
  , langToggleLabel :: String
  , themeLight :: String
  , themeDark :: String
  , themeSystem :: String
  , themeLabel :: String
  , copyright :: String
  , disclaimer :: String
  , closeMenuLabel :: String
  , closeSidebarLabel :: String
  , navAriaLabel :: String
  , footerInquiryTitle :: String
  }

labelsFor :: Lang -> Labels
labelsFor lang =
  let
    d = dict lang
  in
    { siteTitle: d.common.siteTitle
    , brand: d.nav.brand
    , menuLabel: d.common.menuLabel
    , homeLabel: d.nav.home
    , aboutLabel: d.nav.about
    , guaranteesLabel: d.nav.guarantees
    , docsLabel: d.nav.docs
    , contactLabel: d.nav.contact
    , langPt: d.common.langPt
    , langEn: d.common.langEn
    , langFr: d.common.langFr
    , langToggleLabel: d.common.langToggleLabel
    , themeLight: d.common.themeLight
    , themeDark: d.common.themeDark
    , themeSystem: d.common.themeSystem
    , themeLabel: d.common.themeLabel
    , copyright: d.footer.copyright
    , disclaimer: d.common.disclaimer
    , closeMenuLabel: d.common.closeMenuLabel
    , closeSidebarLabel: d.common.closeSidebarLabel
    , navAriaLabel: d.common.navAriaLabel
    , footerInquiryTitle: d.footer.inquiryTitle
    }

siteDrawerId :: String
siteDrawerId = "site-drawer"

wordmarkClass :: String
wordmarkClass = "inline-flex min-h-11 items-center font-display text-lg font-semibold tracking-tight"

dropdownTriggerClass :: String
dropdownTriggerClass = "btn btn-ghost h-11 min-h-11 px-3"

-- | Stable ids for the two disclosures, so the dismissal path can close the
-- | *element* as well as the signal. They have to be reachable from JS because
-- | a `<details>` `toggle` event is queued, not synchronous: for one task after
-- | a click the element is open and the signal still says closed, so writing
-- | the signal alone is a no-op and the panel survives the Escape.
themeMenuId :: String
themeMenuId = "site-theme-menu"

langMenuId :: String
langMenuId = "site-lang-menu"

dropdownPanelClass :: String
dropdownPanelClass = "dropdown-content z-50 mt-3 w-48 border border-base-300 bg-base-100 p-1"

dropdownItemClass :: String
dropdownItemClass = "btn btn-ghost btn-sm w-full justify-start"

desktopNavClass :: String
desktopNavClass = "inline-flex min-h-11 items-center font-sans text-sm font-medium " <> TextTone.toneClass TextTone.Ink

activeNavClass :: Boolean -> String
activeNavClass isActive =
  desktopNavClass <> if isActive then " border-b border-primary" else " border-b border-transparent"

siteShell :: Component.Component ShellProps
siteShell = Component.component \props -> do
  -- A `Signal a` is `Tuple (Accessor a) (Setter a)`, so the pair binding is
  -- the whole API: `themeOpen` reads, `setThemeOpen` writes.
  themeOpen /\ setThemeOpen <- createSignal false
  langOpen /\ setLangOpen <- createSignal false
  -- The drawer is DaisyUI's `drawer-toggle` checkbox, so it works with CSS
  -- alone. Mirroring it into a signal is what lets Escape close it: the label
  -- that opens it is not focusable, so focus stays on `<body>` and no keydown
  -- ever reaches the shell div. `checked` writes the signal back to the input,
  -- and `onChange` reads the input into the signal, so the native label click
  -- and the signal can never disagree.
  drawerOpen /\ setDrawerOpen <- createSignal false
  -- Set once, by the first real drawer toggle. The focus effect below reads it
  -- so that a drawer which merely *renders* closed — every page load — cannot
  -- claim focus. See the effect for the symptom this prevents.
  drawerTouched /\ markDrawerTouched <- createSignal false
  currentTheme /\ setCurrentTheme <- createSignal ThemeLight

  let
    labels = labelsFor props.lang

    -- Escape closes everything, drawer included.
    closeMenus :: Effect Unit
    closeMenus = do
      closeDropdowns
      set markDrawerTouched true
      set setDrawerOpen false

    -- Only the two dropdowns: the drawer is a native checkbox, so its own
    -- `<label>` click already toggles it. Closing it here too would write the
    -- signal on every document click and let Solid's `checked` binding flip
    -- the input back right after the label's activation behavior ran — the
    -- drawer would reopen on close.
    --
    -- Both the signal and the element are closed. The signal alone is not
    -- enough: a `<details>` `toggle` is queued a task out, so for one task
    -- after the opening click the element is open and the signal still says
    -- closed, and writing `false` to a signal that is already `false` changes
    -- nothing — the panel would survive an Escape pressed on landing.
    closeDropdowns :: Effect Unit
    closeDropdowns = do
      set setThemeOpen false
      set setLangOpen false
      Attrs.closeDropdownElement themeMenuId
      Attrs.closeDropdownElement langMenuId

    drawerIsOpen :: Accessor Boolean
    drawerIsOpen = drawerOpen

    -- Enter and Space activate a `<label role="button">` the way they activate
    -- a real button. The label's native activation (toggling the checkbox) is
    -- what opens or closes the drawer; this only supplies the keyboard path,
    -- and `preventDefault` keeps Space from scrolling the page first.
    drawerKeyHandler :: KeyboardEvent.KeyboardEvent -> Effect Unit
    drawerKeyHandler event
      | KeyboardEvent.key event == "Enter" || KeyboardEvent.key event == " " = do
          preventDefault (KeyboardEvent.toEvent event)
          activateDrawerLabel
      | otherwise = pure unit

    -- Click the control the way a pointer would. Going through the element's
    -- own `click()` keeps one activation path — the label's — instead of
    -- duplicating "toggle the checkbox" here.
    activateDrawerLabel = do
      win <- window
      doc <- Window.document win
      target <- getElementById hamburgerId (HTMLDocument.toNonElementParentNode doc)
      case target >>= fromElement of
        Nothing -> pure unit
        Just el -> click el

    -- Escape and outside-click are both document-level concerns, and both are
    -- attached once rather than when a menu opens.
    --
    -- Attaching them per-open was the shorter code and had a real gap: the
    -- listener does not exist yet in the task that follows the opening click,
    -- so Escape pressed immediately after a click was dropped on the floor. A
    -- 30ms window is invisible by hand and very visible to a keyboard user
    -- landing on the trigger. The handlers consult the signal instead, which is
    -- always current, so nothing is installed on a deadline.
    --
    -- The drawer is deliberately not closed from a document click. Its own
    -- `<label>` toggles the checkbox, and writing the signal on the same click
    -- loses the race with that activation: the `checked` binding flips the
    -- input back and the drawer reopens as it closes.
    withDismissal :: Effect (Effect Unit)
    withDismissal = do
      win <- window
      doc <- Window.document win
      let target = HTMLDocument.toEventTarget doc
      clickListener <- eventListener \_ -> closeDropdowns
      -- Escape is only *ours* while one of these menus is open. Swallowing the
      -- key unconditionally broke a native `<dialog>`: it closes on Escape
      -- through the browser's own cancel path, and a `preventDefault` on the
      -- document from a listener that had nothing to close stopped it, so the
      -- dialog became impossible to dismiss.
      keyListener <- eventListener \event ->
        case KeyboardEvent.fromEvent event of
          Just keyEvent
            | KeyboardEvent.key keyEvent == "Escape" -> do
                -- The signal *or* the element: a `<details>` `toggle` lands a
                -- task after the click that opened it, so right then the
                -- element is open and the signal still reads closed. Either
                -- witness is enough to know the key is ours.
                fromSignal <- get (untrack (themeOpen || langOpen || drawerIsOpen))
                let fromDom = Attrs.isElementOpen themeMenuId || Attrs.isElementOpen langMenuId
                when (fromSignal || fromDom) do
                  preventDefault event
                  closeMenus
          _ -> pure unit
      addEventListener (EventType "click") clickListener false target
      addEventListener (EventType "keydown") keyListener false target
      pure do
        removeEventListener (EventType "click") clickListener false target
        removeEventListener (EventType "keydown") keyListener false target

    -- Hand focus from the invisible toggle to the panel whenever the browser
    -- parks it there. See `focusWhenItSticks` in `Shell.js`: a single deferred
    -- `focus()` loses the race with DaisyUI's 100ms `visibility` transition,
    -- during which the browser re-parks focus on the `sr-only` checkbox.
    withDrawerFocusGuard :: Effect (Effect Unit)
    withDrawerFocusGuard = do
      win <- window
      doc <- Window.document win
      let target = HTMLDocument.toEventTarget doc
      guardListener <- eventListener \event -> do
        case Event.target event >>= Element.fromEventTarget of
          Just el -> do
            elId <- Element.id el
            when (elId == siteDrawerId) do
              focusWhenItSticks drawerPanelId
          Nothing -> pure unit
      addEventListener (EventType "focusin") guardListener false target
      pure do
        removeEventListener (EventType "focusin") guardListener false target

  -- A constant accessor, written out: `\_ ->` leaves the tracked type
  -- unconstrained, and that ambiguity leaks into the effect below it.
  createEffect (pure unit :: Accessor Unit) \_ -> withDismissal

  -- Keep focus off the invisible toggle while the drawer is open.
  --
  -- Activating a `<label for>` runs the checkbox's own activation behavior, and
  -- the browser focuses that checkbox. Here it is `sr-only` and
  -- `tabIndex -1`, so focus lands on a control nobody can see, and every arrow
  -- key afterwards goes nowhere: a keyboard user opens the drawer and is
  -- stranded on an invisible node.
  createEffect (pure unit :: Accessor Unit) \_ -> withDrawerFocusGuard

  -- The drawer needs Escape but not the outside-click listener: the overlay is
  -- itself a `<label for="site-drawer">`, so clicking outside already closes it
  -- in the browser.
  --
  -- Opening also moves focus into the panel, and closing moves it back to the
  -- hamburger. The move is deferred one task because it races `inert`: the
  -- hamburger sits inside `.drawer-content`, so the moment that subtree goes
  -- inert the browser blurs it and focus falls to `<body>`. Running the move
  -- after the attribute is committed is what makes the panel, rather than
  -- `<body>`, the thing left focused.
  -- Both branches move focus and register nothing further, so each hands back a
  -- no-op teardown — the shape the effect slot expects.
  --
  -- Focus only follows a drawer move the visitor made. This guard is what stops
  -- the page from *arriving* with the hamburger selected: the effect's first run
  -- sees the freshly-seeded `false`, took that as "the drawer just closed", and
  -- moved focus onto the hamburger label on every load — which the browser
  -- reports as `:focus-visible`, so the trigger read as tab-selected the instant
  -- the page appeared, on mobile and desktop alike.
  --
  -- A drawer move can only happen after the visitor has interacted, and the
  -- `change` handler on the checkbox is the single funnel every path goes
  -- through, so the flag is recorded there rather than inferred from state.
  createEffect drawerIsOpen \open -> do
    touched <- get (untrack drawerTouched)
    if touched then
      if open then do
        deferFocus drawerPanelId
        pure (pure unit)
      else do
        deferFocus hamburgerId
        pure (pure unit)
    else pure (pure unit)

  pure $ H.div
    { class: "drawer drawer-end min-h-dvh bg-base-100 font-sans text-base-content antialiased"
    , id: contentTarget
    , "data-page-title": routeTitle props.lang props.route
    , "data-page-lang": htmlLang props.lang
    }
    [ H.input
        { type: InputCheckbox
        , class: "drawer-toggle"
        , id: siteDrawerId
        -- The checkbox stays because DaisyUI's CSS *is* the drawer mechanism:
        -- `:checked` reveals the panel, and it is what makes the open and
        -- close transitions work without this shell touching a class. It is
        -- an implementation detail, not a control, so it is `tabIndex -1`
        -- (never a tab stop). `aria-label` gives it a name of its own: two
        -- `<label for>` elements now point at it, and without an explicit name
        -- the accessible name would be both labels concatenated, which makes
        -- the control ambiguous to a screen reader and to a query by name.
        , tabIndex: -1
        , "aria-label": labels.menuLabel
        , checked: drawerOpen
        , onChange: \event -> case Event.target event >>= HTMLInputElement.fromEventTarget of
            Just input -> do
              set markDrawerTouched true
              HTMLInputElement.checked input >>= set setDrawerOpen
            Nothing -> pure unit
        }
    -- The page behind an open drawer is inert. Without this, opening the
    -- drawer leaves every link in `<main>` and the footer in the tab order
    -- *behind* the panel, so Tab walks off the panel and lands on content the
    -- user cannot see. `inert` takes those nodes out of hit-testing, the tab
    -- order, and the accessibility tree at once; `aria-hidden` would not
    -- remove the focusables.
    , Attrs.inertDiv drawerOpen { class: "drawer-content flex min-h-full flex-col" }
        [ renderHeader props labels themeOpen setThemeOpen langOpen setLangOpen currentTheme setCurrentTheme drawerOpen drawerKeyHandler
        , statusBanner props.status
        , H.main { class: "flex-1" } [ props.content ]
        , renderFooter props labels
        ]
    , renderDrawerSide props labels currentTheme setCurrentTheme closeMenus drawerOpen drawerKeyHandler
    ]

contentTarget :: String
contentTarget = "content"

-- | The drawer panel's id, so opening the drawer can put focus on the panel
-- | and closing it can put focus back on the hamburger.
drawerPanelId :: String
drawerPanelId = "site-drawer-panel"

-- | The hamburger the shell focuses when the drawer closes.
hamburgerId :: String
hamburgerId = "site-drawer-button"

-- | Move keyboard focus to an element by id, if it is in the document.
-- |
-- | Silently does nothing when the id is absent or is not an `HTMLElement`,
-- | which is the correct outcome on the desktop layout where the drawer panel
-- | is `md:hidden`.
moveFocusTo :: String -> Effect Unit
moveFocusTo id = do
  win <- window
  doc <- Window.document win
  target <- getElementById id (HTMLDocument.toNonElementParentNode doc)
  case target >>= fromElement of
    Nothing -> pure unit
    Just el -> focus el

-- | `moveFocusTo`, after the browser finishes the current task.
-- |
-- | Used where a focus move races something the same update did: toggling
-- | `inert` blurs an element in the subtree it covers, and that blur lands
-- | after the update. Running one task later means the later focus wins.
deferFocus :: String -> Effect Unit
deferFocus id = afterRender (moveFocusTo id)

-- | Run an `Effect` one task later. The runner is FFI because `web-*` has no
-- | timer package in this dependency set, and one function here is cheaper than
-- | a dependency for it.
foreign import afterRender :: Effect Unit -> Effect Unit

foreign import focusWhenItSticks :: String -> Effect Unit

-- | The theme buttons. `data-theme` on `<html>` is the only channel the CSS
-- | reads; the storage key keeps the choice across navigations and reloads,
-- | and is exactly what `Theme.themeInitScript` reads back before paint.
applyTheme :: ThemeMode -> Effect Unit
applyTheme mode = do
  win <- window
  doc <- Window.document win
  root <- HTMLDocument.documentElement doc
  case root of
    Nothing -> pure unit
    Just html -> do
      let
        theme = case mode of
          ThemeLight -> themeLightName
          ThemeDark -> themeDarkName
          ThemeSystem -> ""
        stored = case mode of
          ThemeLight -> "light"
          ThemeDark -> "dark"
          ThemeSystem -> "system"
      -- `system` removes the attribute so `prefers-color-scheme` in the
      -- stylesheet wins again; storing the literal keeps the pre-paint
      -- script's read unambiguous.
      if theme == "" then
        Element.removeAttribute "data-theme" (HTMLHtmlElement.toElement html)
      else
        Element.setAttribute "data-theme" theme (HTMLHtmlElement.toElement html)
      -- The preference, not the palette: `system` removes `data-theme` but is
      -- still a choice, and the theme trigger's glyph is drawn from this.
      Element.setAttribute themePrefAttribute stored (HTMLHtmlElement.toElement html)
      win2 <- window
      store <- Window.localStorage win2
      Storage.setItem themeStorageKey stored store

statusBanner :: Maybe { kind :: String, text :: String } -> JSX
statusBanner = case _ of
  Nothing -> H.div { class: "hidden" } []
  Just banner ->
    H.div { class: "px-4 pt-4 sm:px-6" }
      [ H.div
          { class: bannerClass banner.kind
          , role: "status"
          , "data-form-status": banner.kind
          }
          [ text banner.text ]
      ]

bannerClass :: String -> String
bannerClass kind = case kind of
  "error" -> "alert alert-error"
  _ -> "alert alert-success"

renderHeader
  :: ShellProps
  -> Labels
  -> Accessor Boolean
  -> Setter Boolean
  -> Accessor Boolean
  -> Setter Boolean
  -> Accessor ThemeMode
  -> Setter ThemeMode
  -> Accessor Boolean
  -> (KeyboardEvent.KeyboardEvent -> Effect Unit)
  -> JSX
renderHeader props labels themeOpen setThemeOpen langOpen setLangOpen _theme _setTheme drawerExpanded drawerKeyHandler =
  H.header
    { class: "sticky top-0 z-50 border-b border-base-300 bg-base-200/85 text-base-content shadow-sm backdrop-blur-lg"
    , "data-template": Contract.siteHeader
    }
    [ H.div { class: "container mx-auto px-4 max-w-6xl px-4 sm:px-6" }
        [ H.div { class: "navbar min-h-16 px-0" }
            [ H.div { class: "navbar-start" }
                [ H.a { href: routeUrl props.lang Home, class: wordmarkClass }
                    [ text labels.brand ]
                ]
            -- `xl`, not `md`. With the brand, the inline links and two menus
            -- the row does not fit between 768 and 1024px, and a centre block
            -- that does not fit pushes into the ends rather than shrinking.
            -- Below `xl` the drawer carries navigation.
            , H.nav
                { class: "navbar-center hidden gap-8 xl:flex"
                , "aria-label": labels.navAriaLabel
                }
                ( map (\entry -> navTextLink props.lang props.route entry.route entry.label) (navEntries labels)
                    <> [ contactNavLink props.lang labels ]
                )
            -- ONE `navbar-end`, not two.
            --
            -- DaisyUI's `.navbar` is a three-child flex row: `.navbar-start`
            -- and `.navbar-end` are each `flex: 0 1 auto` with a 50% basis, and
            -- `.navbar-center` is `flex: 0 0 auto`. A fourth child breaks that
            -- arithmetic: the two ends shrink to roughly 27% each, the leftover
            -- space lands after the last one, and `.navbar-center` — which is
            -- in flow, not absolutely centred — ends up left of true centre by
            -- half the brand block. That is what made the header look broken.
            --
            -- The language menu is the only control that may leave this row
            -- (the drawer carries it below `md`), so it gets its own
            -- `hidden md:flex` wrapper *inside* `navbar-end`. The theme menu
            -- and hamburger stay direct children, so a phone keeps a theme
            -- control and the header keeps exactly two `<details>`
            -- disclosures, which the layout contract asserts.
            , H.div { class: "navbar-end items-center gap-1" }
                [ H.div { class: "hidden items-center gap-1 md:flex" }
                    [ langMenu props.lang props.route labels langOpen setLangOpen
                    ]
                , themeMenu labels themeOpen setThemeOpen
                -- A `<label for>`, because that is what makes the drawer open
                -- with CSS alone: `:checked` reveals the panel, and no script
                -- is involved. But a bare label is not focusable and has no
                -- keyboard activation, so a keyboard user could not reach the
                -- menu at all. `tabIndex 0` and `role="button"` put it in the
                -- tab order with the right semantics, and `onKeyDown` supplies
                -- the Enter/Space activation the browser gives a real button.
                -- Without JS the label still works for pointer users, so
                -- nothing is traded away.
                , H.label
                    { for: siteDrawerId
                    , id: hamburgerId
                    , class: "btn btn-square btn-ghost drawer-button xl:hidden"
                    , tabIndex: 0
                    , role: "button"
                    , "aria-label": labels.menuLabel
                    , "aria-controls": siteDrawerId
                    , "aria-expanded": drawerExpanded
                    , onKeyDown: drawerKeyHandler
                    }
                    [ H.span { class: "sr-only" } [ text labels.menuLabel ]
                    , Attrs.menuIcon
                    ]
                ]
            ]
        ]
    ]

navTextLink :: Lang -> Route -> Route -> String -> JSX
navTextLink lang current target label =
  H.a
    { href: routeUrl lang target
    , class: activeNavClass (target == current)
    , "aria-current": if target == current then Aria.Page else Aria.NotCurrent
    }
    [ text label ]

-- | The routes the chrome offers, in reading order, with their labels.
-- |
-- | One list, read by the desktop navbar, the mobile menu and the footer, so a
-- | route added to the chrome appears in all three or in none. It is a plain
-- | value rather than three hand-maintained blocks because the previous shape
-- | let the footer advertise a route the navbar did not, which is how the old
-- | site ended up linking a page from the sitemap only.
navEntries :: Labels -> Array { route :: Route, label :: String }
navEntries labels =
  [ { route: Home, label: labels.homeLabel }
  , { route: About, label: labels.aboutLabel }
  , { route: Guarantees, label: labels.guaranteesLabel }
  , { route: Docs, label: labels.docsLabel }
  ]

contactNavLink :: Lang -> Labels -> JSX
contactNavLink _lang labels =
  H.a
    { href: contactHref
    , target: "_blank"
    , rel: "noopener noreferrer"
    , class: activeNavClass false
    }
    [ text labels.contactLabel ]

-- | One dropdown: a `<details>` so it opens with no script, bound to the same
-- | signal the shell's outside-click and Escape effects read.
-- |
-- | Neither half is optional. Without `open` on the element, the signal and the
-- | `:open` state are two unrelated facts: the dismissal effect would fire,
-- | clear a signal nothing listened to, and the panel would stay open — which
-- | is exactly what happened. Without the `toggle` handler, the signal would
-- | never learn the browser opened it, so the effect would never attach its
-- | listeners. Each direction has one writer, so they cannot disagree.
dropdown :: String -> Accessor Boolean -> Setter Boolean -> Array JSX -> JSX
dropdown menuId isOpen setOpen body =
  Attrs.dropdown
    { id: menuId
    , isOpen
    , onToggle: \event -> Attrs.isOpen event >>= \open -> set setOpen open
    }
    body

-- | The trigger is an icon, not a word: the three SVGs sit in the DOM together
-- | and CSS reveals the one matching the selected preference, so there is no
-- | control text to localise and no client-side branch to get wrong. The
-- | `aria-label` still names the control for anyone who cannot see it.
themeMenu :: Labels -> Accessor Boolean -> Setter Boolean -> JSX
themeMenu labels isOpen setOpen =
  dropdown themeMenuId isOpen setOpen
    [ H.summary
        { class: dropdownTriggerClass
        , "aria-label": labels.themeLabel
        , "aria-haspopup": Aria.Menu
        }
        [ themeIcon ThemeLight sunPath
        , themeIcon ThemeDark moonPath
        , themeIcon ThemeSystem monitorPath
        ]
    , H.ul { class: dropdownPanelClass }
        [ H.li {} [ themeButton ThemeLight labels.themeLight ]
        , H.li {} [ themeButton ThemeDark labels.themeDark ]
        , H.li {} [ themeButton ThemeSystem labels.themeSystem ]
        ]
    ]

-- | One trigger glyph. The three are all rendered and CSS reveals the one for
-- | the selected preference, so the icon is right from the first paint with no
-- | layout shift and nothing for the trigger to recompute.
themeIcon :: ThemeMode -> String -> JSX
themeIcon mode d = Attrs.themeIcon (themeName mode) d

themeName :: ThemeMode -> String
themeName = case _ of
  ThemeLight -> "light"
  ThemeDark -> "dark"
  ThemeSystem -> "system"

sunPath :: String
sunPath =
  "M12 3v1m0 16v1m9-9h-1M4 12H3m15.364-6.364l-.707.707M6.343 17.657l-.707.707m12.728 0l-.707-.707M6.343 6.343l-.707-.707M16 12a4 4 0 11-8 0 4 4 0 018 0"

moonPath :: String
moonPath = "M21 12.79A9 9 0 1111.21 3 7 7 0 0021 12.79z"

monitorPath :: String
monitorPath =
  "M3 5h18v11H3zM8 21h8M12 16v5"

themeButton :: ThemeMode -> String -> JSX
themeButton mode label =
  H.button
    { type: ButtonButton
    , class: dropdownItemClass
    , onClick: \_ -> applyTheme mode
    }
    [ text label ]

langMenu :: Lang -> Route -> Labels -> Accessor Boolean -> Setter Boolean -> JSX
langMenu currentLang route labels isOpen setOpen =
  dropdown langMenuId isOpen setOpen
    [ H.summary
        { class: dropdownTriggerClass
        , "aria-label": labels.langToggleLabel
        , "aria-haspopup": Aria.Menu
        }
        [ text (toUpper (langTag currentLang)) ]
    , H.ul { class: dropdownPanelClass }
        [ H.li {} [ langLink currentLang route Pt labels.langPt ]
        , H.li {} [ langLink currentLang route En labels.langEn ]
        , H.li {} [ langLink currentLang route Fr labels.langFr ]
        ]
    ]

langLink :: Lang -> Route -> Lang -> String -> JSX
langLink current route target label =
  H.a
    { href: routeUrl target route
    , class: dropdownItemClass <> (if target == current then " font-semibold" else "")
    , "aria-current": if target == current then Aria.Page else Aria.NotCurrent
    , hrefLang: langTag target
    }
    [ text label ]

renderDrawerSide
  :: ShellProps
  -> Labels
  -> Accessor ThemeMode
  -> Setter ThemeMode
  -> Effect Unit
  -> Accessor Boolean
  -> (KeyboardEvent.KeyboardEvent -> Effect Unit)
  -> JSX
renderDrawerSide props labels _theme _setTheme _closeMenus expanded drawerKeyHandler =
  H.div { class: "drawer-side z-50 xl:hidden" }
    -- The overlay dismisses the drawer, so it is labelled for what it does,
    -- not "Open menu": a screen reader user should not be told a control that
    -- closes is one that opens.
    [ H.label { for: siteDrawerId, class: "drawer-overlay", "aria-label": labels.closeSidebarLabel } []
    , H.div
        { class: "flex min-h-full w-80 flex-col border-l border-base-300 bg-base-200 p-6 text-base-content"
        }
        [ H.div { class: "flex items-center justify-between" }
            [ H.span { class: wordmarkClass } [ text labels.brand ]
            -- Same shape as the hamburger: a `<label for>` for the no-JS CSS
            -- path, made focusable and key-activatable for keyboard users.
            -- The hamburger's mirror, down to the class list.
            --
            -- This shipped as a `px-3` text button whose child was the literal
            -- string "Close menu", so the drawer header read as the wordmark
            -- plus a second piece of prose while the control that opened it was
            -- a square glyph. Same `<label for>` mechanism for the no-JS CSS
            -- path, same `btn-square` box, same `sr-only` span carrying the
            -- name for assistive tech, same icon as an `aria-hidden` graphic.
            , H.label
                { for: siteDrawerId
                , class: "btn btn-square btn-ghost"
                , tabIndex: 0
                , role: "button"
                , "aria-label": labels.closeMenuLabel
                , "aria-controls": siteDrawerId
                , "aria-expanded": expanded
                , onKeyDown: drawerKeyHandler
                }
                [ H.span { class: "sr-only" } [ text labels.closeMenuLabel ]
                , Attrs.closeIcon
                ]
            ]
        -- Focus goes to the panel when it opens, and back to the hamburger
        -- when it closes. DaisyUI's checkbox moves focus to the *checkbox*,
        -- which is `sr-only` — so a keyboard user opened the drawer and landed
        -- on nothing, with no way back once Escape closed it. `tabindex -1`
        -- makes the panel itself the landing spot (it is a container, not a
        -- control, so it is not in the tab order the rest of the time), and
        -- `autofocus` is the one attribute a `<label for>` click will honour.
        , H.nav
            { class: "menu mt-8 w-full p-0"
            , id: drawerPanelId
            , tabIndex: -1
            , "aria-label": labels.navAriaLabel
            }
            ( map (\entry -> H.li {} [ navTextLink props.lang props.route entry.route entry.label ]) (navEntries labels)
                <> [ H.li {} [ contactNavLink props.lang labels ] ]
            )
        , H.nav { class: "menu mt-8 w-full p-0" }
            [ H.li { class: "menu-title" } [ text labels.themeLabel ]
            , H.li {} [ themeButton ThemeLight labels.themeLight ]
            , H.li {} [ themeButton ThemeDark labels.themeDark ]
            , H.li {} [ themeButton ThemeSystem labels.themeSystem ]
            , H.li { class: "menu-title mt-4" } [ text labels.langToggleLabel ]
            , H.li {} [ langLink props.lang props.route Pt labels.langPt ]
            , H.li {} [ langLink props.lang props.route En labels.langEn ]
            , H.li {} [ langLink props.lang props.route Fr labels.langFr ]
            ]
        ]
    ]

renderFooter :: ShellProps -> Labels -> JSX
renderFooter props labels =
  H.footer
    { class: "border-t border-base-300 bg-base-200 text-base-content"
    , "data-template": Contract.siteFooter
    }
    [ H.div { class: "container mx-auto px-4 max-w-6xl px-4 py-10 sm:px-6" }
        [ H.div { class: "footer sm:footer-horizontal" }
            [ H.aside {}
                [ H.p { class: wordmarkClass } [ text labels.brand ]
                , H.p { class: "mt-2 text-sm opacity-70" } [ text labels.copyright ]
                , H.p { class: "mt-2 max-w-sm text-sm opacity-70" } [ text labels.disclaimer ]
                ]
            , H.nav {}
                ( [ H.p { class: TextTone.footerTitleClass } [ text labels.siteTitle ] ]
                    <> map (\entry -> footerLink props.lang entry.route entry.label) (navEntries labels)
                )
            , H.nav {}
                [ H.p { class: TextTone.footerTitleClass } [ text labels.footerInquiryTitle ]
                , H.a
                    { href: contactHref
                    , target: "_blank"
                    , rel: "noopener noreferrer"
                    , class: "link link-hover hover:text-primary"
                    }
                    [ text labels.contactLabel ]
                ]
            ]
        ]
    ]

footerLink :: Lang -> Route -> String -> JSX
footerLink lang target label =
  H.a
    { href: routeUrl lang target
    , class: "link link-hover hover:text-primary"
    }
    [ text label ]
