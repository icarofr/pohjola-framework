-- | Article page — DaisyUI prose body and meta card.
module App.Ui.Templates.Article
  ( renderArticle
  ) where

import App.Ui.Badge as Badge
import App.Ui.Card as Card
import App.Ui.Container as Container
import App.Ui.Prose as Prose
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (ArticleSlots)
import Data.I18n (Lang, dict)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderArticle :: Lang -> Route -> ArticleSlots -> JSX
renderArticle lang route slots =
  let
    d = (dict lang).common
  in
    H.article
      { class: "py-12 sm:py-16"
      , "data-template": Contract.articlePage
      }
      [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
          [ PageHeader.renderDetail lang route
              [ Badge.badge Badge.BadgeSecondary slots.metaTag ]
              ( PageHeader.pageHeaderSlots slots.title Nothing slots.breadcrumbs
              )
          , H.div { class: "mt-8 grid gap-10 lg:grid-cols-[minmax(0,1fr)_280px]" }
              [ H.div {}
                  [ H.div
                      { "data-template": Contract.articleBody
                      , class: "max-w-3xl"
                      }
                      [ Prose.proseLg [ H.p {} [ text slots.body ] ] ]
                  ]
              , H.aside { "data-template": Contract.articleMeta }
                  [ Card.card Card.defaultCardOptions
                      [ Card.cardBody
                          [ Card.cardTitle d.authorLabel
                          , H.p { class: "font-medium" } [ text slots.authorName ]
                          , H.div { class: "divider my-4" } []
                          , H.p { class: "font-medium" } [ text d.publishedLabel ]
                          , H.p { class: "text-sm opacity-70" } [ text slots.date ]
                          ]
                      ]
                  ]
              ]
          ]
      ]
