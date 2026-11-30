-- | Hub page — DaisyUI card grid with primary actions.
module App.Ui.Templates.Hub
  ( renderHub
  ) where

import Prelude

import App.Ui.Button as Button
import App.Ui.Button (Size(..))
import App.Ui.Card as Card
import App.Ui.Container as Container
import App.Ui.Templates.ActionLink as ActionLink
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (HubCard, HubSlots, hubCards)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderHub :: Lang -> Route -> HubSlots -> JSX
renderHub lang route slots =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.hubPage
    }
    [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
        [ PageHeader.render lang route
            ( PageHeader.pageHeaderSlots slots.title (Just slots.subtitle) slots.breadcrumbs
            )
        , H.p
            { class: "mt-6 max-w-2xl text-lg opacity-80"
            , "data-template": Contract.hubLead
            }
            [ text slots.lead ]
        , H.div
            { class: "mt-12 grid gap-6 md:grid-cols-3"
            , "data-template": Contract.hubCards
            }
            (map renderCard (hubCards slots.cards))
        ]
    ]

renderCard :: HubCard -> JSX
renderCard card =
  H.div { "data-template": Contract.hubCard }
    [ Card.card Card.defaultCardOptions
        [ Card.cardBody
            [ Card.cardTitle card.title
            , H.p { class: "flex-auto opacity-70" } [ text card.description ]
            , Card.cardActions Card.ActionsEnd
                [ ActionLink.actionTarget Button.ButtonPrimary Md card.target card.buttonLabel ]
            ]
        ]
    ]
