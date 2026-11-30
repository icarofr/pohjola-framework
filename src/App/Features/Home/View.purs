-- | Home page view — fills Landing template slots only.
module App.Features.Home.View where

import App.Ui.Templates.Render (renderPage)
import App.Ui.Templates.Types
  ( ActionTarget(..)
  , FeatureTriple
  , LandingSlots
  , PageTemplate(..)
  , landingFeatures
  , landingSlots
  )
import Data.Content (bookingUrl, services)
import Data.I18n (Lang, dict)
import Data.Route (Route(..))
import Solid.JSX (JSX)

renderHome :: Lang -> JSX
renderHome lang =
  renderPage lang Home (Landing (homeSlots lang))

homeSlots :: Lang -> LandingSlots
homeSlots lang =
  let
    d = dict lang
    features = serviceFeatureTriple lang
  in
    landingSlots
      { eyebrow: d.hero.eyebrow
      , headline: d.hero.headline
      , body: d.hero.body
      , ctaLabel: d.hero.ctaLabel
      , secondaryLabel: d.hero.secondaryLabel
      , primaryTarget: Internal { lang, route: Guarantees }
      , secondaryTarget: External { href: bookingUrl }
      }
      ( landingFeatures
          d.services.sectionEyebrow
          d.services.sectionHeadline
          d.services.sectionIntro
          features
      )
      { heading: d.cta.heading
      , body: d.cta.body
      , ctaLabel: d.cta.ctaLabel
      , target: External { href: bookingUrl }
      }

serviceFeatureTriple :: Lang -> FeatureTriple
serviceFeatureTriple lang =
  let
    copy = (dict lang).services.serviceCopy
    toFeature service =
      let
        c = copy service.id
      in
        { title: c.title
        , description: c.description
        , imageUrl: service.imageUrl
        , imageAlt: c.imageAlt
        , imageWidth: service.imageWidth
        , imageHeight: service.imageHeight
        }
  in
    { one: toFeature services.one
    , two: toFeature services.two
    , three: toFeature services.three
    }
