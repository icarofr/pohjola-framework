-- | Responsive `<picture>` emission: one place that decides which rungs a slot
-- | may name. JPEG path in, derived stills on disk, `<picture>` here.
-- | Not a DaisyUI component. Stills come from `scripts/optimize-images.js`
-- | (sharp at build time — next/image's encoder, not its runtime `/_next/image`).
-- | Non-stay JPEGs render as a plain `<img>` so CaseStudy plates keep working.
-- |
-- | Callers name a PhotoSlot; the width ladder, rung cap and `sizes` stay in
-- | this module, so there is exactly one copy of each. `slotSizes` and
-- | `bleedPreloadAttrs` are also read by `App.Layout.HeadSolid`, which preloads
-- | the hero — that is why they are data rather than markup.
-- |
-- | Emits `JSX` (ADR-017). The ladder maths did not change when the emitter
-- | did; the `ActionTarget` link helpers that used to need a second module
-- | beside it live here now.
module App.Ui.Picture
  ( PhotoPriority(..)
  , PhotoSize(..)
  , PhotoSlot(..)
  , Photo
  , photo
  , eagerFirst
  , BleedPreload
  , bleedPreloadAttrs
  , slotSizes
  , actionHref
  , actionTargetButton
  ) where

import Prelude

import App.Layout.Attrs as Attrs
import App.Ui.Button (ButtonVariant, Size, btnClass)
import App.Ui.Templates.Types (ActionTarget(..))
import Data.Array (filter, null, uncons)
import Data.Foldable (foldl)
import Data.Maybe (Maybe(..))
import Data.PhotoLadder as Ladder
import Data.Route (routeUrl)
import Data.PhotoStills (Rung)
import Data.PhotoStills as PhotoStills
import Data.String.Common (joinWith)
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

data PhotoPriority = Lcp | Eager | Lazy

-- | Where the Photo sits in the page. Maps to a single `sizes` string so
-- | Landing / Stay / PlateStage do not invent viewport guesses. Card is one
-- | column under md. The destinations container is `px-4`, then `sm:px-6`
-- | (2rem, then 3rem). From md it is the desktop column, 540 CSS px at
-- | `max-w-6xl` (measured 538). The rung cap stays 720 so a phone DPR is
-- | not stuck on the 540 still.
data PhotoSlot
  = Bleed
  | Card
  | Mosaic
  | Thumb
  -- | The photo stage: one slide filling a full-viewport dialog. Distinct from
  -- | `Bleed` because a slide is capped — a dialog that is opened on demand
  -- | should not offer the hero-only rung, which is what `Bleed` does.
  | Stage

-- | How the still fills its box, and therefore what `width`/`height` may
-- | claim. Everything here is `object-cover`, which changes the *visible*
-- | ratio without changing the image's intrinsic one.
-- |
-- | - `Aspect` — the box is sized by the image (`<figure>` + `aspect-*`, or a
-- |   `<img>` with `h-auto`). Emit the real intrinsic pair and the browser
-- |   reserves the correct box before the bytes land.
-- | - `Cover` — the box is sized by the layout and the picture is cropped to
-- |   fill it (hero, mosaic tile, thumbnail). The intrinsic pair would be a
-- |   false aspect box, so emit none: `w-full h-full object-cover` already
-- |   pins both axes and there is nothing to shift.
data PhotoSize = Aspect | Cover

-- | The caller names the photo and where it sits. Everything else — which
-- | stills exist, the width ladder, the rung cap, the `sizes` string, the
-- | priority-derived attrs — stays behind this interface.
type Photo =
  { src :: String
  , alt :: String
  , className :: String
  , slot :: PhotoSlot
  , size :: PhotoSize
  , priority :: PhotoPriority
  }

slotSizes :: PhotoSlot -> String
slotSizes = case _ of
  Bleed -> "100vw"
  Stage -> "100vw"
  Card -> "(min-width: 768px) 540px, (min-width: 640px) calc(100vw - 3rem), calc(100vw - 2rem)"
  Mosaic -> "(min-width: 768px) 25vw, 50vw"
  Thumb -> "4.5rem"

-- | Widest still a slot may name. Caps come from Data.PhotoLadder, the
-- | same numbers the encoder writes. Bleed has no cap.
slotCap :: PhotoSlot -> Maybe Int
slotCap = case _ of
  Bleed -> Nothing
  Stage -> Just Ladder.stageCap
  Card -> Just Ladder.cardCap
  Mosaic -> Just Ladder.mosaicCap
  Thumb -> Just Ladder.thumbCap

slotSrcset :: PhotoSlot -> Array Rung -> String
slotSrcset slot rungs = joinWith ", "
  ( map formatRung
      ( case slotCap slot of
          Nothing -> rungs
          Just cap -> chooseRungs cap rungs
      )
  )

formatRung :: Rung -> String
formatRung rung = rung.url <> " " <> show rung.width <> "w"

chooseRungs :: Int -> Array Rung -> Array Rung
chooseRungs cap rungs =
  let
    kept = filter (\rung -> rung.width <= cap) rungs
  in
    if null kept then smallestRung rungs else kept

smallestRung :: Array Rung -> Array Rung
smallestRung rungs = case uncons rungs of
  Nothing -> []
  Just { head, tail } -> [ foldl (\acc rung -> if rung.width < acc.width then rung else acc) head tail ]

-- | The preload's attributes, as data. The `<link>` itself is built by
-- | `App.Layout.HeadSolid`, which owns the document head.
type BleedPreload =
  { href :: String
  , srcset :: String
  , sizes :: String
  , type :: String
  }

-- | Discover a Bleed Photo during HTML parse. `imagesrcset` is the ladder;
-- | `href` is the rung at or above `bleedPreloadMin` so a 412×1.75 viewport
-- | does not fall through to the intrinsic still.
bleedPreloadAttrs :: String -> Maybe BleedPreload
bleedPreloadAttrs jpeg = map attrs (PhotoStills.lookup jpeg)
  where
  attrs stills =
    { href: preloadHref stills.avif
    , srcset: slotSrcset Bleed stills.avif
    , sizes: slotSizes Bleed
    , type: "image/avif"
    }

preloadHref :: Array Rung -> String
preloadHref rungs = case uncons rungs of
  Nothing -> ""
  Just { head } -> (foldl pick head rungs).url

-- | Prefer the narrowest rung that still covers the Bleed floor.
-- | Below that, take the widest available.
pick :: Rung -> Rung -> Rung
pick acc rung
  | rung.width >= Ladder.bleedPreloadMin && (acc.width < Ladder.bleedPreloadMin || rung.width < acc.width) = rung
  | acc.width < Ladder.bleedPreloadMin && rung.width > acc.width = rung
  | otherwise = acc

eagerFirst :: Int -> PhotoPriority
eagerFirst 0 = Eager
eagerFirst _ = Lazy

photo :: Photo -> JSX
photo props =
  let
    bits = priorityBits props.priority
    intrinsic = do
      stills <- PhotoStills.lookup props.src
      pure stills
    box = case props.size, intrinsic of
      Cover, _ -> Nothing
      Aspect, Nothing -> Nothing
      Aspect, Just stills -> Just { width: stills.width, height: stills.height }
  in
    case intrinsic of
      Nothing ->
        Attrs.imgWithLoading
          { src: props.src
          , alt: props.alt
          , class: props.className
          , box
          , loading: bits.loading
          , decoding: bits.decoding
          , fetchPriority: bits.fetchPriority
          }
      Just stills ->
        let
          sizes = slotSizes props.slot
          avif = slotSrcset props.slot stills.avif
          webp = slotSrcset props.slot stills.webp
        in
          H.picture {}
            [ source "image/avif" avif sizes
            , source "image/webp" webp sizes
            , Attrs.imgWithLoading
                { src: stills.imgSrc
                , alt: props.alt
                , class: props.className
                , box
                , loading: bits.loading
                , decoding: bits.decoding
                , fetchPriority: bits.fetchPriority
                }
            ]

source :: String -> String -> String -> JSX
source mime srcset sizes =
  Attrs.sourceWithSizes { type: mime, srcset, sizes }

type PriorityBits =
  { loading :: String
  , decoding :: String
  , fetchPriority :: Maybe String
  }

priorityBits :: PhotoPriority -> PriorityBits
priorityBits = case _ of
  Lazy -> { loading: "lazy", decoding: "async", fetchPriority: Nothing }
  Eager -> { loading: "eager", decoding: "async", fetchPriority: Nothing }
  Lcp -> { loading: "eager", decoding: "sync", fetchPriority: Just "high" }

-- | The `href` an action target resolves to, so every template builds links
-- | from `Data.Route` rather than hand-writing paths.
actionHref :: ActionTarget -> String
actionHref = case _ of
  Internal { lang, route } -> routeUrl lang route
  External { href } -> href

-- | An action target as an anchor with the button recipe already applied.
actionTargetButton :: ButtonVariant -> Size -> ActionTarget -> String -> JSX
actionTargetButton variant size target label = case target of
  Internal { lang, route } ->
    H.a { href: routeUrl lang route, class: btnClass variant size } [ text label ]
  External { href } ->
    H.a
      { href
      , target: "_blank"
      , rel: "noopener noreferrer"
      , class: btnClass variant size
      }
      [ text label ]
