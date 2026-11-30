-- | DaisyUI empty state — frozen centered card recipe (no hero slab)
module App.Ui.EmptyState
  ( EmptyStateProps
  , emptyState
  , emptyStateCardClass
  , emptyStateSectionClass
  ) where

import Prelude

import App.Ui.TextTone (TextTone(..), toneClass)
import Data.Maybe (Maybe(..))
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

type EmptyStateProps =
  { title :: String
  , description :: String
  , action :: Maybe JSX
  }

-- | Frozen class recipes — do not vary per feature.
emptyStateSectionClass :: String
emptyStateSectionClass = "py-16 sm:py-20"

emptyStateCardClass :: String
emptyStateCardClass = "card bg-base-100 card-border max-w-lg mx-auto text-center"

emptyStateTitleClass :: String
emptyStateTitleClass = "card-title justify-center text-2xl"

emptyState :: EmptyStateProps -> JSX
emptyState props =
  H.section { class: emptyStateSectionClass }
    [ H.div { class: emptyStateCardClass }
        [ H.div { class: "card-body items-center" }
            [ H.h3 { class: emptyStateTitleClass } [ text props.title ]
            , H.p { class: ("text-base " <> toneClass Copy) } [ text props.description ]
            , case props.action of
                Just act -> H.div { class: "card-actions justify-center" } [ act ]
                Nothing -> H.div { class: "hidden" } []
            ]
        ]
    ]
