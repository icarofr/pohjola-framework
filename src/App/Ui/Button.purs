-- | DaisyUI button — vendor/daisyui/skills/daisyui/components/button.md
-- |
-- | Owns the closed variant/size sets and the class recipe. The two link
-- | helpers emit real `<a href>` elements: navigation is a document request
-- | (ADR-021), so there is nothing to intercept and no marker to attach.
module App.Ui.Button
  ( ButtonVariant(..)
  , Size(..)
  , btnClass
  , buttonLink
  , buttonLinkExternal
  ) where

import Prelude

import Data.I18n (Lang)
import Data.Route (Route, routeUrl)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

data ButtonVariant
  = ButtonPrimary
  | ButtonNeutral
  | ButtonOutline
  | ButtonGhost
  | ButtonLink

data Size = Sm | Md | Lg

renderVariant :: ButtonVariant -> String
renderVariant = case _ of
  ButtonPrimary -> "btn-primary"
  ButtonNeutral -> "btn-neutral"
  ButtonOutline -> "btn-outline"
  ButtonGhost -> "btn-ghost"
  ButtonLink -> "btn-link"

renderSize :: Size -> String
renderSize = case _ of
  Sm -> "btn-sm"
  Md -> "btn-md"
  Lg -> "btn-lg"

btnClass :: ButtonVariant -> Size -> String
btnClass v s = "btn " <> renderVariant v <> " " <> renderSize s

-- | A styled anchor to a route.
-- |
-- | The href is derived from the same `routeUrl` the sitemap and canonical
-- | links use, so a link cannot point somewhere the router would not accept.
buttonLink :: { variant :: ButtonVariant, size :: Size, lang :: Lang, route :: Route } -> String -> JSX
buttonLink props label =
  H.a
    { href: routeUrl props.lang props.route
    , class: btnClass props.variant props.size
    }
    [ text label ]

buttonLinkExternal :: { variant :: ButtonVariant, size :: Size, href :: String } -> String -> JSX
buttonLinkExternal props label =
  H.a
    { href: props.href
    , target: "_blank"
    , rel: "noopener noreferrer"
    , class: btnClass props.variant props.size
    }
    [ text label ]
