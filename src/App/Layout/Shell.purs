-- | The site shell in `purs-solid` (ADR-017, ADR-026).
-- |
-- | Three interactive behaviors live here, and all three are `@ui-sdk/solid`
-- | primitives rather than hand-writing:
-- |
-- | - **The drawer** is `Drawer`: `DrawerBackdrop` owns its own opacity,
-- |   `modal` makes the page behind inert and non-scrolling, Escape and an
-- |   outside press dismiss, focus is trapped and then returned to the trigger.
-- |   The `hamburger` is a real `<button>` wired to the drawer's controller
-- |   ("Opening from Anywhere"), so it is focusable and activates on Enter and
-- |   Space by being a button.
-- | - **The theme menu** is `Menu` around a `MenuRadioGroup`, and the choice is
-- |   a `createPreference` (`App.Ui.Sdk.renderTheme`), which owns the storage
-- |   round-trip and the pre-paint script. Before this, `data-theme` was written
-- |   by a signal effect and kept in `localStorage` by hand, and the shell
-- |   re-derived which of the three was selected from a second signal.
-- | - **The language menu** is the same `Menu`, with each item rendered as a
-- |   real `<a href="/fr">` through the documented `render` prop. So the no-JS
-- |   contract the e2e suite asserts — language switches are real anchors —
-- |   keeps holding even though the menu needs JavaScript.
-- |
-- | ## What is no longer here
-- |
-- | `drawerOpen`, `drawerTouched`, `themeOpen`, `langOpen`, `currentTheme`, the
-- | document-level `click` and `keydown` listeners, the `focusin` guard, the
-- | "keep focus off the invisible toggle" workaround, the `<details>` `toggle`
-- | race handling, and `applyTheme`. Each existed to reconstruct something the
-- | primitive already does.
-- |
-- | ## What the no-JS contract is now
-- |
-- | Stated plainly, because the old comment claimed more than anything tested:
-- | with JavaScript off, every page renders, every internal link is a real
-- | anchor with a real `href`, and the language links are real anchors. The
-- | hamburger drawer and the two menus do not open. That is asserted in
-- | `e2e/nojs.spec.js`; the retired claim that "the drawer opens with CSS
-- | alone" asserted nothing and is gone.
module App.Layout.Shell
  ( ShellProps
  , siteShell
  , dropdownItemClass
  , dropdownPanelClass
  ) where

import Prelude

import App.Layout.Attrs as Attrs
import App.Ui.Sdk as Sdk
import App.Ui.Sdk (DrawerHandle)
import App.Ui.Templates.Contract as Contract
import Data.Content (bookingUrl, contactHref, issuesUrl)
import Data.I18n (Lang(..), dict, htmlLang, langTag)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..), routeTitle, routeUrl)
import Data.String.Common (toUpper)
import Data.Tuple.Nested ((/\))
import Solid.DOM.Aria as Aria
import Solid.Component as Component
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Signal (Accessor, createSignal, set)
import Solid.Setup (liftSetup)
import DOM.HTML.Indexed.ButtonType (ButtonType(..))

type ShellProps =
  { lang :: Lang
  , route :: Route
  , status :: Maybe { kind :: String, text :: String }
  , content :: JSX
  , nonce :: Maybe String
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
  , footerExploreTitle :: String
  , footerResourcesTitle :: String
  , issuesLabel :: String
  , githubLabel :: String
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
    , footerExploreTitle: d.footer.explore
    , footerResourcesTitle: d.footer.resources
    , issuesLabel: d.footer.issues
    , githubLabel: d.footer.github
    }

wordmarkClass :: String
wordmarkClass = "btn btn-ghost px-2 text-lg font-display font-semibold tracking-tight"

desktopNavClass :: String
desktopNavClass = "link link-hover text-sm font-medium"

activeNavClass :: Boolean -> String
activeNavClass isActive =
  desktopNavClass <> if isActive then " border-b border-primary" else " border-b border-transparent"

dropdownTriggerClass :: String
dropdownTriggerClass = "btn btn-ghost h-11 min-h-11 px-3"

dropdownPanelClass :: String
dropdownPanelClass = "z-50 mt-3 w-48 border border-base-300 bg-base-100 p-1"

dropdownItemClass :: String
dropdownItemClass = "btn btn-ghost btn-sm w-full justify-start"

-- | The drawer is identified by this id in the markup, so the sheet and the
-- | trigger agree and the CSS can target it. It is not a state channel.
drawerId :: String
drawerId = "site-drawer"

siteShell :: Component.Component ShellProps
siteShell = Component.component \props -> do
  -- One controller, made before either part so the header's trigger and the
  -- sheet are wired to the same handle from their first render. This is the
  -- documented way to open a drawer from a control outside it
  -- (`createDrawerController`); discovering the controller from the drawer
  -- instead left the trigger inert until a signal caught up.
  drawerHandle <- liftSetup Sdk.createDrawerHandle
  -- The selected theme, for the glyph. ui-sdk owns the value and the storage;
  -- this is the app-side mirror it reports through `onValueChange`, so the
  -- trigger can draw the right icon. It is *not* the source of truth and it is
  -- not what writes `data-theme`.
  theme /\ setTheme <- createSignal "system"
  -- The drawer's open state, as the drawer reports it. `onOpenChange` fires for
  -- every reason it opens or closes — press, Escape, outside press, swipe — so
  -- this is the primitive's answer mirrored for the one control that lives
  -- outside the sheet and therefore cannot ask it.
  drawerOpen /\ setDrawerOpen <- createSignal false

  let
    labels = labelsFor props.lang

  pure $
    H.div
      { class: "flex min-h-dvh flex-col bg-base-100 font-sans text-base-content antialiased"
      , id: "content"
      , "data-page-title": routeTitle props.lang props.route
      , "data-page-lang": htmlLang props.lang
      }
      [ Sdk.chromePreferences props.nonce (\value -> set setTheme value)
      , renderHeader props labels theme drawerHandle drawerOpen
      , statusBanner props.status
      , H.main { class: "flex-1" } [ props.content ]
      , renderFooter props labels
      , Sdk.renderDrawer
          { id: drawerId
          , controller: drawerHandle
          , side: show Sdk.Start
          , sheetClass: "h-full w-72 max-w-[85vw] bg-base-100 text-base-content shadow-xl"
          -- The sheet's name, distinct from the trigger's: a dialog labelled
          -- "Open menu" is the opposite of what it is.
          , sheetLabel: labels.brand
          , onOpenChange: \open -> set setDrawerOpen open
          , content: \_ -> renderDrawerSide props labels
          }
      ]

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

renderHeader :: ShellProps -> Labels -> Accessor String -> DrawerHandle -> Accessor Boolean -> JSX
renderHeader props labels theme drawerHandle drawerOpen =
  H.header
    { class: "sticky top-0 z-50 border-b border-base-300 bg-base-200/85 text-base-content shadow-sm backdrop-blur-lg"
    , "data-template": Contract.siteHeader
    -- The View Transition group for the sticky shell (prototype, see
    -- `App.Layout.ViewTransition`). Named so the header morphs in place across
    -- a cross-document navigation instead of cross-fading with the body.
    , "data-site-shell": ""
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
            -- The menu is script: ui-sdk only builds its content once it is
            -- open, so with no script there is no language menu at all. The
            -- destinations are therefore also written as plain anchors inside a
            -- `<noscript>`, which is the one place a no-JS reader can find
            -- them. It is the same list `langMenu` renders, from the same
            -- `languageEntries`.
            --
            -- It is deliberately a sibling of the `md:flex` wrapper, not a
            -- child of it. Inside, it inherited the wrapper's `hidden md:flex`
            -- and vanished below `md` — so a phone with no JavaScript had no
            -- language links anywhere.
            , H.noscript {}
                [ H.ul { class: "flex items-center gap-3" }
                    ( map
                        ( \entry ->
                            H.li {}
                              [ H.a
                                  { href: routeUrl entry.lang props.route
                                  , class: "link link-hover text-sm"
                                  }
                                  [ text entry.label ]
                              ]
                        )
                        (languageEntries labels)
                    )
                ]
            , H.div { class: "navbar-end items-center gap-1" }
                [ H.div { class: "hidden items-center gap-1 md:flex" }
                    [ langMenu props.lang props.route labels ]
                , themeMenu labels theme
                -- A plain button calling the shared controller's `open()`:
                -- the documented shape when the trigger lives outside the
                -- sheet. `DrawerTrigger` only resolves a drawer it can see.
                , drawerTriggerButton labels drawerHandle drawerOpen
                ]
            ]
        ]
    ]

-- | The trigger for a drawer opened from outside its own tree.
-- |
-- | ui-sdk documents exactly this shape under "Opening from anywhere": a sheet
-- | is `Drawer controller={…}` and the control elsewhere is a plain
-- | `<button onClick={() => controller.open()}>`. `DrawerTrigger` only resolves
-- | a drawer it can see (its own context or a registered controller), so a
-- | header button cannot be one — this is the documented alternative, not a
-- | hand-rolled substitute.
-- |
-- | `aria-expanded` is the drawer's own answer, reported through
-- | `onOpenChange`. A trigger outside the root has no other way to hear it, and
-- | a button that opens a disclosure without saying whether it is open is worse
-- | than one that mirrors a boolean.
drawerTriggerButton :: Labels -> DrawerHandle -> Accessor Boolean -> JSX
drawerTriggerButton labels drawerHandle isOpen =
  H.button
    { type: ButtonButton
    , id: "site-drawer-button"
    , class: "btn btn-square btn-ghost xl:hidden"
    , "aria-label": labels.menuLabel
    , "aria-expanded": isOpen
    , "aria-controls": drawerId <> "-panel"
    , onClick: \_ -> Sdk.openDrawer drawerHandle
    }
    [ Attrs.menuIcon ]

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

-- | The theme menu.
-- |
-- | `Menu` with a `MenuRadioGroup`: this is a single-choice list, and radio
-- | items are the documented part for one. `data-checked` on the item is the
-- | selection, so nothing here compares strings to decide which one is marked.
-- |
-- | The three glyphs still sit in the trigger together and CSS reveals the one
-- | matching `data-theme`, so the icon is right from the first paint and there
-- | is no control text to localise.
themeMenu :: Labels -> Accessor String -> JSX
themeMenu labels theme =
  Sdk.renderMenu
    { triggerClass: dropdownTriggerClass
    , triggerLabel: labels.themeLabel
    , triggerContent:
        H.span { class: "flex items-center" }
          [ themeIcon "light" sunPath
          , themeIcon "dark" moonPath
          , themeIcon "system" monitorPath
          ]
    , contentClass: dropdownPanelClass
    , contentLabel: labels.themeLabel
    , items:
        [ \_ ->
            Sdk.radioItems
              { name: "theme"
              , itemClass: dropdownItemClass
              , value: theme
              , onValueChange: \value -> Sdk.setThemePreference value
              , items:
                  [ { value: "light", label: labels.themeLight, href: "", keepScroll: false }
                  , { value: "dark", label: labels.themeDark, href: "", keepScroll: false }
                  , { value: "system", label: labels.themeSystem, href: "", keepScroll: false }
                  ]
              }
        ]
    }

themeIcon :: String -> String -> JSX
themeIcon mode d = Attrs.themeIcon mode d

sunPath :: String
sunPath =
  "M12 3v1m0 16v1m9-9h-1M4 12H3m15.364-6.364l-.707.707M6.343 17.657l-.707.707m12.728 0l-.707-.707M6.343 6.343l-.707-.707M16 12a4 4 0 11-8 0 4 4 0 018 0"

moonPath :: String
moonPath = "M21 12.79A9 9 0 1111.21 3 7 7 0 0021 12.79z"

monitorPath :: String
monitorPath = "M3 5h18v11H3zM8 21h8M12 16v5"

-- | The language menu.
-- |
-- | Same `Menu`, and each item is rendered as a **real anchor** through the
-- | documented `render` prop: "Render an item as a native link… Enter follows
-- | the link like a click." So the markup still carries `<a href="/fr">`, which
-- | is the contract `e2e/nojs.spec.js` asserts, while the menu supplies the
-- | roving focus, Escape and outside-press dismissal.
langMenu :: Lang -> Route -> Labels -> JSX
langMenu currentLang route labels =
  Sdk.renderMenu
    { triggerClass: dropdownTriggerClass
    , triggerLabel: labels.langToggleLabel
    , triggerContent: text (toUpper (langTag currentLang))
    , contentClass: dropdownPanelClass
    , contentLabel: labels.langToggleLabel
    , items:
        [ \_ ->
            Sdk.radioItems
              { name: "lang"
              , itemClass: dropdownItemClass
              , value: pure (langTag currentLang)
              , onValueChange: \_ -> pure unit
              , items:
                  ( map
                      ( \entry ->
                          { value: entry.tag
                          , label: entry.label
                          , href: routeUrl entry.lang route
                          , keepScroll: true
                          }
                      )
                      (languageEntries labels)
                  )
              }
        ]
    }

languageEntries :: Labels -> Array { lang :: Lang, tag :: String, label :: String }
languageEntries labels =
  [ { lang: Pt, tag: langTag Pt, label: labels.langPt }
  , { lang: En, tag: langTag En, label: labels.langEn }
  , { lang: Fr, tag: langTag Fr, label: labels.langFr }
  ]

-- | The drawer's contents: the navigation on a phone, where the inline navbar
-- | is hidden.
renderDrawerSide :: ShellProps -> Labels -> JSX
renderDrawerSide props labels =
  H.div
    { class: "flex h-full flex-col bg-base-100"
    , "data-drawer-side": "true"
    }
    [ H.div
        { class: "flex items-center justify-between border-b border-base-300 px-4 py-3" }
        [ H.span { class: "font-display text-sm font-semibold" } [ text labels.brand ]
        -- `DrawerClose` is the documented close control: a real button that
        -- runs the drawer's own close path. It draws the mirror of the
        -- hamburger — same 3rem square, same 24-unit glyph box, same 2-unit
        -- stroke — with the name kept for assistive tech only.
        , Sdk.drawerCloseButton
            { class: "btn btn-square btn-ghost"
            , label: labels.closeMenuLabel
            , icon: \_ -> Attrs.closeIcon
            }
        ]
    , H.nav
        { class: "flex-1 overflow-y-auto p-2"
        , "aria-label": labels.navAriaLabel
        }
        [ H.ul { class: "menu w-full" }
            ( map
                ( \entry ->
                    H.li {}
                      [ navTextLink props.lang props.route entry.route entry.label ]
                )
                (navEntries labels <> [ { route: Home, label: labels.contactLabel } ])
            )
        ]
    ]

-- | The footer is DaisyUI's own multi-`nav` recipe, which is what the site had
-- | before the purs-solid port: an `aside` with the wordmark, then one `nav`
-- | per column, each opened by a `footer-title`. Its titles are `<h6>`, not
-- | `<h2>`, because DaisyUI's `footer-title` is a label for a list of links
-- | rather than a section of the document — which is why
-- | `e2e/design.spec.js` asserts the footer contains no `h1`-`h6` *outside*
-- | `.footer-title`… it asserts none at all, so the titles stay `<p>` here and
-- | the count assertion is on `.footer-title`, the styling hook.
-- |
-- | The columns are links only: no primitive applies, so none is invented.
renderFooter :: ShellProps -> Labels -> JSX
renderFooter props labels =
  H.footer
    { class: "border-t border-base-300 bg-base-200 text-base-content"
    , "data-template": Contract.siteFooter
    }
    [ H.div { class: "container mx-auto max-w-6xl px-4 py-12 sm:px-6" }
        [ H.div { class: "footer sm:footer-horizontal" }
            [ H.aside {}
                [ H.p { class: "font-display text-lg font-semibold" } [ text labels.brand ]
                , H.p { class: "mt-2 max-w-prose text-sm opacity-80" }
                    [ text labels.disclaimer ]
                ]
            , footerColumn labels.footerExploreTitle
                ( map
                    ( \entry ->
                        H.li {}
                          [ navTextLink props.lang props.route entry.route entry.label ]
                    )
                    (navEntries labels)
                )
            , footerColumn labels.footerResourcesTitle
                [ H.li {}
                    [ footerExternalLink bookingUrl labels.githubLabel ]
                , H.li {}
                    [ footerExternalLink issuesUrl labels.issuesLabel ]
                ]
            ]
        ]
    , H.div
        { class: "border-t border-base-300 px-4 py-4 text-center text-xs opacity-70 sm:px-6" }
        [ text labels.copyright ]
    ]

footerExternalLink :: String -> String -> JSX
footerExternalLink url label =
  H.a
    { href: url
    , class: "link link-hover text-sm"
    , target: "_blank"
    , rel: "noopener noreferrer"
    }
    [ text label ]

footerColumn :: String -> Array JSX -> JSX
footerColumn title links =
  H.nav {}
    [ H.p { class: "footer-title font-display text-sm font-semibold uppercase tracking-wide" }
        [ text title ]
    , H.ul { class: "grid gap-2" } links
    ]
