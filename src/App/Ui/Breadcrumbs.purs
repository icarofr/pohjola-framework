-- | DaisyUI breadcrumbs — vendor/daisyui/skills/daisyui/components/breadcrumbs.md
module App.Ui.Breadcrumbs
  ( breadcrumbs
  ) where

import Prelude

import App.Html (Html, attr, class_, el, href, text)
import App.Ui.Templates.Types (ActionTarget(..), BreadcrumbItem)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route, routeUrl)

breadcrumbs :: Lang -> Route -> Array BreadcrumbItem -> Html
breadcrumbs _ _ [] = el "span" [] []
breadcrumbs _ current items =
  el "nav" [ class_ "breadcrumbs text-sm" ]
    [ el "ul" [ class_ "flex-nowrap" ] (map (renderItem current) items) ]

renderItem :: Route -> BreadcrumbItem -> Html
renderItem current { label, target } =
  el "li" [ class_ (itemClass target) ] case target of
    Nothing ->
      [ text label ]
    Just (Internal { lang: linkLang, route }) ->
      [ el "a"
          ( [ href (routeUrl linkLang route), class_ "link link-hover" ]
              <> if route == current then [ attr "aria-current" "page" ] else []
          )
          [ text label ]
      ]
    Just (External { href: url }) ->
      [ el "a" [ href url, class_ "link link-hover" ] [ text label ] ]

itemClass :: Maybe ActionTarget -> String
itemClass Nothing = "max-w-[9rem] truncate sm:max-w-[12rem]"
itemClass _ = "shrink-0"
