-- | Plate stage — a Solid 2 component written against `purs-solid`.
-- |
-- | ## The carousel
-- |
-- | The scroll container **is** the carousel. CSS scroll-snap owns the layout
-- | and the physics; the reactive graph only mirrors where it has landed.
-- |
-- | - Every slide is `flex: 0 0 100%`, so `scrollLeft / clientWidth` is the
-- |   index exactly. No per-slide measurement, no layout read per frame.
-- | - Previous / next write `scrollLeft`. A button, an arrow key, a swipe and
-- |   a trackpad flick all end up in the same place: the browser scrolls, then
-- |   `onScroll` reads it back.
-- | - One `Accessor Int` feeds the pager. Solid updates `disabled` and the
-- |   status text in place; the list is never re-rendered.
-- |
-- | This replaces Splide plus ~500 lines of mounter: no fetch-on-demand, no
-- | `MutationObserver`, no `pointerGuard`, no destroy/remount. A native
-- | `<dialog>` + `showModal()` replaces the lightbox's focus trap.
-- |
-- | ## Why scroll-snap and not a transform
-- |
-- | A translate-based carousel owns the animation loop, so it must also own
-- | drag inertia, wheel, touch, keyboard, RTL, reduced motion, and
-- | `scrollIntoView` from the browser's own focus handling. Native scrolling
-- | already owns all of it. The only thing left is to report the index, which
-- | is one division.
-- |
-- | ## Where this sits
-- |
-- | Not an island. An island is a *separately* hydrated root: its own mount
-- | point, its own script, its own boundary against the server markup for
-- | everything around it. This component is none of those. It is a node in the
-- | one tree (ADR-017), which renders on the server through
-- | `Solid.Web.SSR.renderToString` and hydrates through `Solid.Web.hydrate`, so
-- | its escaping, its props and its reactive laws are the same on both sides.
-- | There is no `data-*` marker protocol and no second renderer to keep in
-- | agreement — the whole reason there is nothing here to isolate.
-- |
-- | `web-dom` exposes `scrollTop` and no horizontal offset; `web-html`'s
-- | `HTMLElement` has none at all. Reading and writing a scroll container is
-- | therefore the one operation the typed DOM bindings cannot express. It is
-- | three lines in `PlateStage.js` and the only FFI in the component.
module App.Browser.PlateStage
  ( Labels
  , Plate
  , PlateStageProps
  , plateStage
  , plateStageCss
  ) where

import Prelude

import App.Ui.Picture (PhotoPriority(..), PhotoSize(..), PhotoSlot(..), photo)
import App.Ui.Sdk as Sdk
import Data.Array (length, mapWithIndex)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.Tuple.Nested ((/\))
import Solid.Component as Component
import Solid.DOM.Aria as Aria
import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)
import Solid.Signal (createSignal, set)

-- | One plate. Deliberately does not carry `width`/`height`: the intrinsic
-- | pair belongs to the still the browser picks, and `Picture` owns that.
-- | A caller that wanted a *fake* ratio here is exactly the bug this type
-- | no longer permits.
type Plate =
  { src :: String
  , alt :: String
  , caption :: Maybe String
  }

type Labels =
  { region :: String
  , prev :: String
  , next :: String
  , kicker :: String
  , status :: Int -> Int -> String
  , index :: Int -> Int -> String
  }

type PlateStageProps =
  { plates :: Array Plate
  , labels :: Labels
  }

plateStage :: Component.Component PlateStageProps
plateStage = Component.component \props -> do
  -- Starts at the first plate on the server and in the browser so hydration
  -- agrees. The seam owns the scroll position; this signal is the app-side
  -- mirror it writes through `onPageChange`, so the page can respond without
  -- reaching into ui-sdk.
  page /\ setPage <- createSignal 0

  let
    plates :: Array Plate
    plates = props.plates

    labels :: Labels
    labels = props.labels

    total :: Int
    total = length plates

  -- The seam reports page changes; the key map, the scroll writes and the
  -- index division all live behind `App.Ui.Sdk`, so this module no longer
  -- imports `scrollLeft`, `clientWidth` or `KeyboardEvent`, and keeps no
  -- derived index of its own — the live region is the seam's.
  pure $
    Sdk.renderBehavior
      { behavior:
          { layer: Sdk.layerName Sdk.Carousel
          , open: true
          , label: labels.region
          , side: Sdk.End
          , prevLabel: labels.prev
          , nextLabel: labels.next
          , thumbs: if total < 2 then [] else mapWithIndex thumb plates
          , thumbClass: "plate-stage__thumbs"
          , thumbGroupLabel: labels.region
          , rootClass: "plate-stage"
          , viewportClass: "plate-stage__viewport"
          , prevClass: "plate-stage__step plate-stage__step--prev"
          , nextClass: "plate-stage__step plate-stage__step--next"
          , items: []
          , page: Nothing
          , onOpenChange: \_ -> pure unit
          , onPageChange: \next -> set setPage next
          }
      , slides:
          mapWithIndex
            ( \i plate ->
                H.figure
                  { class: "plate-stage__slide"
                  , "aria-roledescription": "slide"
                  , "aria-label": labels.index (i + 1) total
                  }
                  [ photo
                      { src: plate.src
                      , alt: plate.alt
                      , className: "plate-stage__image"
                      , slot: Stage
                      , size: Aspect
                      , priority: (if i == 0 then Eager else Lazy)
                      }
                  , H.figcaption { class: "plate-stage__caption" }
                      [ H.span { class: "plate-stage__caption-text" }
                          [ text (fromMaybe "" plate.caption) ]
                      , H.span { class: "plate-stage__index" }
                          [ text (labels.status (i + 1) total) ]
                      ]
                  ]
            )
            plates
      , chrome:
          [ H.div { class: "plate-stage__controls" }
              [ H.p { class: "plate-stage__kicker" } [ text labels.kicker ]
              , H.p
                  { class: "plate-stage__status"
                  , role: "status"
                  , "aria-live": Aria.Polite
                  , "aria-atomic": true
                  }
                  [ text (page <#> \p -> labels.status (p + 1) total) ]
              ]
          ]
      }

-- | One thumbnail. A `<button>` is what ui-sdk's indicator renders, so this is
-- | its contents: the photo, and a visually hidden page number for the tab's
-- | accessible name. The group supplies the roles.
-- |
-- | `Thumb` is the slot built for this strip: its `sizes` is the tab width and
-- | its rung cap is the encoder's thumb cap, so the strip stops downloading
-- | full-bleed stills.
thumb :: Int -> Plate -> JSX
thumb i plate =
  H.figure { class: "plate-stage__thumb" }
    [ photo
        { src: plate.src
        , alt: ""
        , className: "plate-stage__thumb-image"
        , slot: Thumb
        , size: Cover
        , priority: Lazy
        }
    , H.span { class: "sr-only" } [ text (show (i + 1)) ]
    ]

-- | The stylesheet the plate stage needs. The no-JavaScript render is already a
-- | working carousel: `overflow-x` plus `scroll-snap-type` is the mechanism
-- | (ui-sdk sets both inline), the slides are the snap items, and only the
-- | pager buttons need script.
-- |
-- | The selectors target BOTH the app's own classes and ui-sdk's `data-slot`
-- | attributes, because the markup now comes from two places: the app renders
-- | each `<figure class="plate-stage__slide">`, and the seam renders the
-- | viewport/content/item wrappers. Sizing the item — not just the figure —
-- | is what keeps `scrollLeft / clientWidth` a whole number.
plateStageCss :: String
plateStageCss =
  """
/* ## Layout is ui-sdk's; this sheet only skins

   `.plate-stage__viewport` used to set `scroll-snap-type`, `overscroll-behavior`
   and a 16/9 `aspect-ratio` of its own. ui-sdk already writes all of the first
   two inline and measures the viewport to compute pages, so the two disagreed:
   an extra `position: relative` on the wrapper made `offsetParent` the wrapper
   instead of the viewport, `layoutOrigin` double-counted offsets, and every
   page measured as two, so the pager jumped 1 to 3 to 4 instead of 1 to 2 to 3.

   The rule is the seam's own: it owns behavior AND the geometry that behavior
   reads. Override only what is purely visual (aspect ratio, scrollbar hiding),
   never the positioning or snapping ui-sdk measures.

   Note: this is emitted verbatim into a `<style>` element, so it must not
   contain an em dash. Every page ships it, and the copy contract forbids the
   character in rendered output. */
.plate-stage__viewport {
  aspect-ratio: 16 / 9;
  scrollbar-width: none;
}
.plate-stage__viewport::-webkit-scrollbar { display: none; }
/* The content row is as wide as the viewport, NOT `max-content`. Two earlier
   attempts got this wrong in opposite directions:
   
   - `width: max-content` made each `width: 100%` item resolve against the
     row's own intrinsic width, so on 12 slides every item measured ~8.5k px
     and `scrollLeft` never changed (the viewport had one page, not twelve).
   - leaving the row auto-sized let the flex line shrink to fit, so items
     collapsed below the viewport.
   
   `width: 100%` gives the row exactly one viewport, ui-sdk's inline
   `flex-shrink: 0` on each item keeps them from collapsing, and the overflow
   is what the viewport scrolls. `scrollLeft / clientWidth` is then a whole
   number, which is the property the pager depends on. */
.plate-stage [data-slot="carousel-content"] { height: 100%; width: 100%; }
/* `width: 100%` on the item is load-bearing for the same reason: it is the
   viewport width, so one snap step is exactly one page. */
.plate-stage [data-slot="carousel-item"] {
  display: flex;
  width: 100%;
  height: 100%;
  scroll-snap-align: start;
}
.plate-stage__slide {
  display: flex;
  flex-direction: column;
  width: 100%;
  min-width: 0;
  height: 100%;
  position: relative;
  margin: 0;
}
.plate-stage__image {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: contain;
}
/* The ladder's `<picture>` wrapper is an inline element by default, so it would
   collapse to its content width and the `width: 100%` on the image inside it
   would resolve against nothing. Give it the slide's box; the `img` then fills
   it exactly as the single `<img>` used to. */
.plate-stage__slide picture {
  display: block;
  width: 100%;
  height: 100%;
  min-height: 0;
}
.plate-stage__caption {
  position: absolute;
  inset-inline: 0;
  bottom: 0;
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 1.5rem;
  min-height: 2.75rem;
  padding: 0.75rem 1rem 0;
  background-color: var(--color-base-100);
}
.plate-stage__controls { display: flex; align-items: center; gap: 1rem; }
.plate-stage__pager { display: flex; align-items: center; gap: 0.5rem; margin-inline-start: auto; }
/* The step buttons are ui-sdk's nodes: the seam draws them, this sizes them.
   `position: absolute` against `.plate-stage` keeps them floating over the
   viewport rather than in flow, which is what makes them usable at every
   width without a separate layout for the rail. */
.plate-stage { position: relative; }
.plate-stage__step {
  position: absolute;
  top: 50%;
  translate: 0 -50%;
  z-index: 2;
  display: grid;
  place-items: center;
  width: 2.75rem;
  height: 2.75rem;
  border: 0;
  border-radius: 9999px;
  background-color: var(--color-base-100);
  color: var(--color-base-content);
  box-shadow: 0 1px 3px color-mix(in srgb, var(--color-base-content) 22%, transparent);
  cursor: pointer;
}
.plate-stage__step::before {
  content: "";
  width: 0.5rem;
  height: 0.5rem;
  border-block-start: 2px solid currentColor;
  border-inline-end: 2px solid currentColor;
  rotate: 45deg;
}
.plate-stage__step--prev { inset-inline-start: 0.75rem; }
.plate-stage__step--prev::before { rotate: -135deg; margin-inline-start: 0.15rem; }
.plate-stage__step--next { inset-inline-end: 0.75rem; }
.plate-stage__step[aria-disabled="true"] { opacity: 0.45; cursor: default; }
.plate-stage__step:focus-visible { outline: 2px solid var(--color-primary); outline-offset: 2px; }
/* The thumbnail strip is ui-sdk's indicator group: a `tablist` of `tab`s, one
   tab stop, `aria-selected` on the current page. So the selected state is
   `[aria-selected="true"]`, not an app class the library would have to be
   taught. `:focus-visible` is spelled out because the group moves the roving
   tab stop and a keyboard user has to see where it went.

   Two layout facts that are easy to get wrong here:

   - The strip must be centred. `justify-content: center` alone would make the
     first tabs unreachable once the tabs overflow, so the shipped value is
     `safe center`: centre when they fit, fall back to flex-start when they do
     not. The plain `center` above it is the fallback for engines without the
     `safe` keyword.
   - `position: relative; z-index: 3` lifts the strip over
     `.atelier-lightbox__sheet::after`, the dialog's bottom scrim. That scrim
     is sized for the caption, not the strip, so without this it paints a
     gradient across the thumbnails and they read as hazy. The opaque
     background stops the gradient bleeding through the gaps between tabs. */
.plate-stage__thumbs {
  position: relative;
  z-index: 3;
  display: flex;
  align-items: center;
  justify-content: center;
  justify-content: safe center;
  gap: 0.5rem;
  margin-block-start: 0.75rem;
  padding: 0.375rem 0.5rem;
  background-color: var(--color-base-100);
  overflow-x: auto;
  scrollbar-width: none;
}
.plate-stage__thumbs::-webkit-scrollbar { display: none; }
/* The 6px/8px padding is load-bearing: the selected tab's outline sits 2px
   outside its border, and the scroll container clips at the padding edge, so
   anything tighter would shave the ring off. */
.plate-stage__thumbs [role="tab"] {
  flex: 0 0 auto;
  width: 4.5rem;
  height: 2.75rem;
  padding: 0;
  overflow: hidden;
  border: 1px solid var(--color-base-300);
  border-radius: 0.375rem;
  background: var(--color-base-300);
  opacity: 0.55;
  cursor: pointer;
  transition: opacity 140ms ease, border-color 140ms ease, translate 140ms ease;
}
.plate-stage__thumbs [role="tab"]:hover { opacity: 0.85; translate: 0 -1px; }
/* On the server ui-sdk cannot know the page count, so every indicator renders
   `aria-selected="false"` and, with JavaScript off, nothing would ever look
   current. The fallback marks the first thumbnail while *no* tab claims
   selection; once the primitive has measured and exactly one tab is selected,
   `:has` stops matching and the two rules never apply at once. */
.plate-stage__thumbs [role="tab"][aria-selected="true"],
.plate-stage__thumbs:not(:has([role="tab"][aria-selected="true"])) [role="tab"]:first-child {
  opacity: 1;
  border-color: var(--color-primary);
  outline: 2px solid var(--color-primary);
  outline-offset: 2px;
}
.plate-stage__thumbs [role="tab"]:focus-visible {
  opacity: 1;
  outline: 2px solid var(--color-primary);
  outline-offset: 2px;
}
.plate-stage__thumb {
  display: block;
  width: 100%;
  height: 100%;
  margin: 0;
}
.plate-stage__thumb-image {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  pointer-events: none;
  -webkit-user-drag: none;
}
/* Same wrapper problem at thumb scale: the tab is a fixed 4.5rem × 2.75rem
   box, so the `<picture>` must claim the whole tab for the image to fill it. */
.plate-stage__thumb picture {
  display: block;
  width: 100%;
  height: 100%;
  min-height: 0;
}
@media (min-width: 640px) {
  .plate-stage__thumbs [role="tab"] { width: 5.5rem; height: 3.5rem; }
}
"""
