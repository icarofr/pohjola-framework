-- | DaisyUI breadcrumbs — vendor/daisyui/skills/daisyui/components/breadcrumbs.md
module App.Ui.Breadcrumbs
  ( breadcrumbs
  ) where

import Prelude

import App.Ui.Templates.Types (ActionTarget(..), BreadcrumbItem)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route, routeUrl)
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

breadcrumbs :: Lang -> Route -> Array BreadcrumbItem -> JSX
breadcrumbs _ _ [] = H.span {} []
breadcrumbs _ current items =
  H.nav { class: "breadcrumbs text-sm" }
    [ H.ul { class: "flex-nowrap" } (map (renderItem current) items) ]

renderItem :: Route -> BreadcrumbItem -> JSX
renderItem current { label, target } =
  H.li { class: (itemClass target) } case target of
    Nothing ->
      [ text label ]
    Just (Internal { lang: linkLang, route })
      | route == current ->
          [ H.a
              { href: routeUrl linkLang route
              , class: "link link-hover"
              , "aria-current": Aria.Page
              }
              [ text label ]
          ]
      | otherwise ->
          [ H.a
              { href: routeUrl linkLang route
              , class: "link link-hover"
              }
              [ text label ]
          ]
    Just (External { href: url }) ->
      [ H.a { href: url, class: "link link-hover" } [ text label ] ]

itemClass :: Maybe ActionTarget -> String
itemClass Nothing = "max-w-[9rem] truncate sm:max-w-[12rem]"
itemClass _ = "shrink-0"
