-- | Feed page — DaisyUI card grid for post teasers.
module App.Ui.Templates.Feed
  ( renderFeed
  ) where

import Prelude

import App.Ui.Avatar as Avatar
import App.Ui.Badge as Badge
import App.Ui.Card as Card
import App.Ui.Container as Container
import App.Ui.Templates.ActionLink as ActionLink
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (FeedCard, FeedSlots)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Data.String as String
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderFeed :: Lang -> Route -> FeedSlots -> JSX
renderFeed lang route slots =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.feedPage
    }
    [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
        [ PageHeader.render lang route
            ( PageHeader.pageHeaderSlots slots.title (Just slots.subtitle) slots.breadcrumbs
            )
        , H.div
            { class: "mt-12 grid gap-6 md:grid-cols-2 lg:grid-cols-3"
            , "data-template": Contract.feedGrid
            }
            (map renderPostCard slots.posts)
        ]
    ]

renderPostCard :: FeedCard -> JSX
renderPostCard card =
  H.article { "data-template": Contract.feedCard }
    [ Card.card Card.defaultCardOptions
        ( cardFigure card
            <>
              [ Card.cardBody
                  [ H.div { class: "flex items-center gap-2 text-xs" }
                      [ Badge.badge Badge.BadgeSecondary card.category
                      , H.span { class: "opacity-60" } [ text card.date ]
                      ]
                  , H.h3 { class: "card-title line-clamp-2" }
                      [ ActionLink.titleLink card.target card.title ]
                  , H.p { class: "line-clamp-3 opacity-70" } [ text card.excerpt ]
                  , H.div { class: "mt-auto flex items-center gap-3 pt-6" }
                      [ Avatar.avatarPlaceholder Avatar.Avatar8 (String.take 1 card.authorName)
                      , H.div { class: "text-sm" }
                          [ H.p { class: "font-medium" } [ text card.authorName ]
                          ]
                      ]
                  ]
              ]
        )
    ]

cardFigure :: FeedCard -> Array JSX
cardFigure card =
  if String.trim card.imageUrl == "" then
    []
  else
    [ Card.cardFigure
        ( Card.cardImage
            { src: card.imageUrl
            , alt: card.title
            , width: 400
            , height: 200
            }
        )
    ]
