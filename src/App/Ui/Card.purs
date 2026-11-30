-- | DaisyUI card — vendor/daisyui/skills/daisyui/components/card.md
module App.Ui.Card
  ( CardSize(..)
  , CardOptions
  , CardActionsAlign(..)
  , defaultCardOptions
  , card
  , cardBody
  , cardTitle
  , cardHeading
  , cardText
  , cardActions
  , cardFigure
  , cardImage
  ) where

import Prelude

import App.Layout.Attrs as Attrs
import Data.Maybe (Maybe(..))
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

data CardSize = CardXs | CardSm | CardMd | CardLg | CardXl

type CardOptions =
  { border :: Boolean
  , shadow :: Boolean
  , size :: Maybe CardSize
  , fullHeight :: Boolean
  }

defaultCardOptions :: CardOptions
defaultCardOptions =
  { border: true
  , shadow: false
  , size: Nothing
  , fullHeight: true
  }

cardClass :: CardOptions -> String
cardClass opts =
  let
    base = "card bg-base-100"
    border = if opts.border then " card-border" else ""
    shadow = if opts.shadow then " shadow-sm" else ""
    size =
      case opts.size of
        Just CardXs -> " card-xs"
        Just CardSm -> " card-sm"
        Just CardMd -> " card-md"
        Just CardLg -> " card-lg"
        Just CardXl -> " card-xl"
        Nothing -> ""
    height = if opts.fullHeight then " h-full" else ""
  in
    base <> border <> shadow <> size <> height

-- | DaisyUI card wrapper
card :: CardOptions -> Array JSX -> JSX
card opts children =
  H.div { class: cardClass opts } children

-- | DaisyUI card-body (flex col, gap, padding via CSS vars)
cardBody :: Array JSX -> JSX
cardBody children =
  H.div { class: "card-body" } children

-- | DaisyUI card-title (h2)
cardTitle :: String -> JSX
cardTitle title =
  H.h2 { class: "card-title" } [ text title ]

-- | Article/detail heading with card-title styling
cardHeading :: String -> JSX
cardHeading title =
  H.h1 { class: "card-title" } [ text title ]

-- | Body copy — card-body styles paragraphs
cardText :: String -> JSX
cardText copy =
  H.p {} [ text copy ]

-- | DaisyUI card-actions
data CardActionsAlign = ActionsStart | ActionsEnd

cardActions :: CardActionsAlign -> Array JSX -> JSX
cardActions align actions =
  let
    justify = case align of
      ActionsEnd -> " justify-end"
      ActionsStart -> ""
  in
    H.div { class: ("card-actions" <> justify) } actions

-- | DaisyUI card figure slot
cardFigure :: JSX -> JSX
cardFigure inner =
  H.figure {} [ inner ]

cardImage :: { src :: String, alt :: String, width :: Int, height :: Int } -> JSX
cardImage props =
  Attrs.imgWithLoading
    { src: props.src
    , alt: props.alt
    , class: ""
    , box: Just { width: props.width, height: props.height }
    , loading: "lazy"
    , decoding: "async"
    , fetchPriority: Nothing
    }
