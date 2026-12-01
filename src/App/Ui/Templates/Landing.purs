-- | Landing page — DaisyUI hero, card grid, primary CTA band.
module App.Ui.Templates.Landing
  ( renderLanding
  ) where

import Prelude

import App.Ui.Badge as Badge
import App.Ui.Button as Button
import App.Ui.Button (Size(..))
import App.Ui.Card as Card
import App.Ui.Container as Container
import App.Ui.Templates.ActionLink as ActionLink
import App.Ui.Templates.Contract as Contract
import App.Ui.Templates.Types
  ( LandingCtaSlots
  , LandingFeatureSlots
  , LandingHeroSlots
  , LandingSlots
  , ServiceFeature
  , featureItems
  )
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

renderLanding :: LandingSlots -> JSX
renderLanding slots =
  H.div {}
    [ renderHero slots.hero
    , renderFeatureSection slots.features
    , renderFinalCta slots.cta
    ]

renderHero :: LandingHeroSlots -> JSX
renderHero hero =
  -- DESIGN.md's frozen hero recipe, restored: white band under the navbar,
  -- centred 3xl column, Inter 800 at the top of the ramp with the tight lead
  -- the doc specifies. The port had swapped the band for `bg-base-200`, which
  -- is what put a grey slab under a white navbar.
  H.section
    { class: "hero min-h-0 border-b border-base-300 bg-base-100 py-20 sm:py-28"
    , "data-template": Contract.landingHero
    }
    [ H.div { class: "hero-content text-center" }
        [ H.div { class: "max-w-3xl" }
            [ Badge.badge Badge.BadgeSecondary hero.eyebrow
            , H.h1 { class: "mt-6 text-4xl font-extrabold leading-tight tracking-tight sm:text-5xl" }
                [ text hero.headline ]
            , H.p { class: "mt-6 text-lg opacity-80" } [ text hero.body ]
            , H.div { class: "mt-10 flex flex-wrap justify-center gap-3" }
                [ ActionLink.actionTarget Button.ButtonPrimary Md hero.primaryTarget hero.ctaLabel
                , ActionLink.actionTarget Button.ButtonOutline Md hero.secondaryTarget hero.secondaryLabel
                ]
            ]
        ]
    ]

renderFeatureSection :: LandingFeatureSlots -> JSX
renderFeatureSection section =
  H.section
    { class: "py-16 sm:py-20"
    , "data-template": Contract.landingFeatures
    }
    [ Container.container Container.ContainerW6xl "px-4 sm:px-6"
        [ H.div { class: "mx-auto max-w-2xl text-center" }
            [ Badge.badge Badge.BadgePrimary section.eyebrow
            , H.h2 { class: "mt-4 text-3xl font-bold sm:text-4xl" }
                [ text section.headline ]
            , H.p { class: "mt-4 opacity-70" } [ text section.body ]
            ]
        , H.div { class: "mt-12 grid gap-6 md:grid-cols-3" }
            (map renderFeatureItem (featureItems section.items))
        ]
    ]

renderFeatureItem :: ServiceFeature -> JSX
renderFeatureItem feature =
  H.div { "data-template": Contract.landingFeatureItem }
    [ Card.card Card.defaultCardOptions
        [ Card.cardFigure
            ( Card.cardImage
                { src: feature.imageUrl
                , alt: feature.imageAlt
                , width: feature.imageWidth
                , height: feature.imageHeight
                }
            )
        , Card.cardBody
            [ Card.cardTitle feature.title
            , Card.cardText feature.description
            ]
        ]
    ]

renderFinalCta :: LandingCtaSlots -> JSX
renderFinalCta cta =
  -- The pre-port conversion section (PageSection.conversionSection) was a
  -- `bg-base-200` page band with a centred header and a primary button. The
  -- port replaced it with a full-bleed `bg-primary` slab, which read as a
  -- different, louder site. Banded, not inverted.
  H.section
    { class: "bg-base-200 py-16 sm:py-24"
    , "data-template": Contract.landingCta
    }
    [ Container.container Container.ContainerW3xl "px-4 text-center sm:px-6"
        [ H.h2 { class: "text-3xl font-bold tracking-tight sm:text-4xl" } [ text cta.heading ]
        , H.p { class: "mx-auto mt-4 max-w-2xl text-lg opacity-80" } [ text cta.body ]
        , H.div { class: "mt-8 flex justify-center" }
            [ ActionLink.actionTarget Button.ButtonPrimary Lg cta.target cta.ctaLabel ]
        ]
    ]
