-- | Editorial page — unified page header, mission copy, values grid.
module App.Ui.Templates.Editorial
  ( renderEditorial
  ) where

import Prelude

import App.Ui.Container as Container
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types
  ( EditorialSlots
  , ValueItem
  , ValuesSlots
  , valueItems
  )
import Data.I18n (Lang)
import Data.Route (Route)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderEditorial :: Lang -> Route -> EditorialSlots -> JSX
renderEditorial lang route slots =
  H.div {}
    [ H.section
        { class: "py-16 sm:py-20"
        , "data-template": Contract.editorialMission
        }
        [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
            [ PageHeader.render lang route
                ( PageHeader.pageHeaderSlots slots.heading slots.subtitle slots.breadcrumbs
                )
            , H.div { class: "mt-12 max-w-3xl" }
                [ H.h2 { class: "text-3xl font-bold tracking-tight sm:text-4xl" } [ text slots.mission.heading ]
                , H.p { class: "mt-6 text-xl opacity-80" } [ text slots.mission.lead ]
                , H.p { class: "mt-6 text-base opacity-70" } [ text slots.mission.body ]
                ]
            ]
        ]
    , renderValues slots.values
    ]

renderValues :: ValuesSlots -> JSX
renderValues values =
  H.section
    { class: "border-t border-base-200 py-16 sm:py-20"
    , "data-template": Contract.editorialValues
    }
    [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
        [ H.div { class: "max-w-2xl" }
            [ H.h2 { class: "text-3xl font-bold tracking-tight sm:text-4xl" } [ text values.heading ]
            , H.p { class: "mt-4 opacity-70" } [ text values.intro ]
            ]
        , H.dl { class: "mt-12 grid gap-10 sm:grid-cols-2 lg:grid-cols-3" }
            (map renderValueItem (valueItems values.items))
        ]
    ]

renderValueItem :: ValueItem -> JSX
renderValueItem item =
  H.div {}
    [ H.dt { class: "font-semibold" } [ text item.title ]
    , H.dd { class: "mt-2 text-sm opacity-70" } [ text item.description ]
    ]
