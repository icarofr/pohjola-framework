-- | Notice page — one centered announcement and an ordered roadmap list.
-- |
-- | Deliberately not a card grid: a "this doesn't exist yet" page shouldn't
-- | look as fully built as a features or values page. Distinct in shape
-- | from both Editorial (two-column mission + values grid) and Hub (bordered
-- | card grid) — see App.Ui.Templates.Types.NoticeSlots. Still shares every
-- | other full-page template's ContainerW6xl outer width (Article, Editorial,
-- | Hub, Landing, Feed, and the shell itself all use it) — a lighter page
-- | means less content, not a narrower page than its siblings.
module App.Ui.Templates.Notice
  ( renderNotice
  ) where

import Prelude

import App.Ui.Container as Container
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Types (NoticeItem, NoticeSlots)
import Data.Array (mapWithIndex)
import Data.I18n (Lang)
import Data.Maybe (Maybe(..))
import Data.Route (Route)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderNotice :: Lang -> Route -> NoticeSlots -> JSX
renderNotice lang route slots =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.noticePage
    }
    [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
        [ PageHeader.render lang route
            ( PageHeader.pageHeaderSlots slots.heading (Just slots.subtitle) slots.breadcrumbs
            )
        , H.div { class: "max-w-3xl" }
            [ H.p
                { class: "mt-6 text-xl opacity-80"
                , "data-template": Contract.noticeLead
                }
                [ text slots.lead ]
            , H.div { class: "mt-16" }
                [ H.h2 { class: "text-2xl font-bold" } [ text slots.itemsHeading ]
                , H.p { class: "mt-3 opacity-70" } [ text slots.itemsIntro ]
                , H.ol
                    { class: "mt-10 space-y-8"
                    , "data-template": Contract.noticeItems
                    }
                    (mapWithIndex renderItem slots.items)
                ]
            ]
        ]
    ]

renderItem :: Int -> NoticeItem -> JSX
renderItem index item =
  H.li
    { class: "flex gap-4"
    , "data-template": Contract.noticeItem
    }
    [ H.span
        { class: "badge badge-outline badge-lg shrink-0 font-mono" }
        [ text (show (index + 1)) ]
    , H.div {}
        [ H.p { class: "font-semibold" } [ text item.title ]
        , H.p { class: "mt-1 text-sm opacity-70" } [ text item.description ]
        ]
    ]
