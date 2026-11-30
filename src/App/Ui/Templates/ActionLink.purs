-- | Route and external action links — DaisyUI btn recipes only.
module App.Ui.Templates.ActionLink
  ( actionTarget
  , titleLink
  ) where

import App.Ui.Button (ButtonVariant, Size, buttonLink, buttonLinkExternal)
import App.Ui.Templates.Types (ActionTarget(..))
import Data.Route (routeUrl)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

actionTarget :: ButtonVariant -> Size -> ActionTarget -> String -> JSX
actionTarget variant size target label = case target of
  Internal { lang, route } ->
    buttonLink { variant, size, lang, route } label
  External { href: url } ->
    buttonLinkExternal { variant, size, href: url } label

titleLink :: ActionTarget -> String -> JSX
titleLink target label = case target of
  Internal { lang, route } ->
    H.a { href: routeUrl lang route, class: "link link-hover" } [ text label ]
  External { href: url } ->
    H.a { href: url, class: "link link-hover" } [ text label ]
