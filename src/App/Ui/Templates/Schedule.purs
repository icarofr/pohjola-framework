-- | Schedule page — DaisyUI match rows with crests (fixtures, calendars).
module App.Ui.Templates.Schedule
  ( renderSchedule
  ) where

import Prelude

import App.Ui.Badge as Badge
import App.Ui.Card as Card
import App.Ui.Container as Container
import App.Ui.Templates.ActionLink as ActionLink
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (ScheduleMatch, ScheduleSlots)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderSchedule :: Lang -> Route -> ScheduleSlots -> JSX
renderSchedule lang route slots =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.schedulePage
    }
    [ Container.container Container.ContainerW4xl "px-4 sm:px-6"
        [ PageHeader.render lang route
            ( PageHeader.pageHeaderSlots slots.title (Just slots.subtitle) slots.breadcrumbs
            )
        , H.div
            { class: "mt-12 flex flex-col gap-4"
            , "data-template": Contract.scheduleList
            }
            (map renderMatchRow slots.matches)
        ]
    ]

renderMatchRow :: ScheduleMatch -> JSX
renderMatchRow match =
  H.article { "data-template": Contract.scheduleRow }
    [ Card.card Card.defaultCardOptions
        [ Card.cardBody
            [ H.div { class: "flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between" }
                [ H.div { class: "flex items-center justify-center gap-4 sm:justify-start" }
                    [ crest match.home
                    , H.span { class: "text-sm font-semibold uppercase tracking-wide opacity-50" }
                        [ text match.vsLabel ]
                    , crest match.away
                    ]
                , H.div { class: "flex flex-1 flex-col gap-2 text-center sm:text-left" }
                    [ H.div { class: "flex flex-wrap items-center justify-center gap-2 sm:justify-start" }
                        [ Badge.badge Badge.BadgeSecondary match.competition
                        , H.span { class: "text-sm opacity-60" } [ text match.kickoff ]
                        ]
                    , H.h2 { class: "text-lg font-semibold" }
                        [ ActionLink.titleLink match.target match.title ]
                    , H.p { class: "text-sm opacity-70" } [ text match.detail ]
                    ]
                ]
            ]
        ]
    ]

crest :: { src :: String, alt :: String } -> JSX
crest { src, alt } =
  Card.cardFigure
    ( Card.cardImage
        { src
        , alt
        , width: 48
        , height: 48
        }
    )
