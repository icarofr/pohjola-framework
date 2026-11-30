-- | Shared in-page headers — DaisyUI breadcrumbs + divider, left-aligned title stack.
-- | Hero is reserved for Landing only (vendor/daisyui/.../hero.md).
module App.Ui.Templates.PageHeader
  ( PageHeaderSlots
  , breadcrumbHere
  , breadcrumbHome
  , breadcrumbLink
  , pageHeaderSlots
  , render
  , renderDetail
  ) where

import Prelude

import App.Ui.Breadcrumbs as Breadcrumbs
import App.Ui.Divider as Divider
import App.Ui.TextTone as TextTone
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.Types (ActionTarget(..), BreadcrumbItem)
import Data.Array (length)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..), maybe)
import Data.Route (Route(..))
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

type PageHeaderSlots =
  { title :: String
  , subtitle :: Maybe String
  , breadcrumbs :: Array BreadcrumbItem
  }

pageHeaderSlots :: String -> Maybe String -> Array BreadcrumbItem -> PageHeaderSlots
pageHeaderSlots title subtitle breadcrumbs =
  { title, subtitle, breadcrumbs }

breadcrumbHome :: Lang -> String -> BreadcrumbItem
breadcrumbHome lang homeLabel =
  { label: homeLabel
  , target: Just (Internal { lang, route: Home })
  }

breadcrumbHere :: String -> BreadcrumbItem
breadcrumbHere label =
  { label, target: Nothing }

breadcrumbLink :: Lang -> Route -> String -> BreadcrumbItem
breadcrumbLink lang route label =
  { label, target: Just (Internal { lang, route }) }

render :: Lang -> Route -> PageHeaderSlots -> JSX
render lang route slots =
  renderShell
    [ renderBreadcrumbs lang route slots.breadcrumbs
    , renderBody [] slots
    ]

-- | A header with leading content in the same title block — the article plate,
-- | the eyebrow badge.
-- |
-- | Distinct from `renderBody` by marker, not by shape: this block is
-- | `page-header-body` plus a prefix, so it carries `page-header-detail` and a
-- | test can tell an article header from a plain one without reading its
-- | children. Emitting both markers would make the difference depend on
-- | attribute order, which is not a property worth testing.
renderDetail :: Lang -> Route -> Array JSX -> PageHeaderSlots -> JSX
renderDetail lang route prefix slots =
  renderShell
    [ renderBreadcrumbs lang route slots.breadcrumbs
    , H.div
        { class: "max-w-3xl"
        , "data-template": Contract.pageHeaderDetail
        }
        ( prefix
            <>
              [ H.h1 { class: titleClass } [ text slots.title ]
              , renderSubtitle slots.subtitle
              ]
        )
    ]

renderShell :: Array JSX -> JSX
renderShell children =
  H.header { "data-template": Contract.pageHeader }
    (children <> [ H.div { class: "mt-8" } [ Divider.divider ] ])

renderBody :: Array JSX -> PageHeaderSlots -> JSX
renderBody prefix slots =
  H.div
    { class: "max-w-3xl"
    , "data-template": Contract.pageHeaderBody
    }
    ( prefix
        <>
          [ H.h1 { class: titleClass } [ text slots.title ]
          , renderSubtitle slots.subtitle
          ]
    )

titleClass :: String
titleClass = "text-3xl font-bold tracking-tight sm:text-4xl"

renderBreadcrumbs :: Lang -> Route -> Array BreadcrumbItem -> JSX
renderBreadcrumbs lang route items =
  if length items == 0 then
    H.span {} []
  else
    H.div
      { class: "mb-4 max-w-full overflow-x-auto"
      , "data-template": Contract.pageHeaderBreadcrumbs
      }
      [ Breadcrumbs.breadcrumbs lang route items ]

renderSubtitle :: Maybe String -> JSX
renderSubtitle = maybe (H.span {} []) renderSubtitleText

renderSubtitleText :: String -> JSX
renderSubtitleText subtitle =
  H.p { class: ("mt-3 text-lg " <> TextTone.toneClass TextTone.Copy) }
    [ text subtitle ]
