-- | DaisyUI stats — vendor/daisyui/skills/daisyui/components/stat.md
module App.Ui.Stat where

import Prelude

import Data.Maybe (Maybe(..))
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

type StatItem =
  { label :: String
  , value :: String
  , description :: Maybe String
  }

statCard :: StatItem -> JSX
statCard props =
  H.div { class: "stat" }
    [ H.div { class: "stat-title" } [ text props.label ]
    , H.div { class: "stat-value text-primary" } [ text props.value ]
    , case props.description of
        Just desc -> H.div { class: "stat-desc" } [ text desc ]
        Nothing -> H.div { class: "stat-desc" } []
    ]

statGrid :: Array StatItem -> JSX
statGrid items =
  H.div { class: "stats stats-vertical bg-base-100 lg:stats-horizontal w-full" }
    (map statCard items)
