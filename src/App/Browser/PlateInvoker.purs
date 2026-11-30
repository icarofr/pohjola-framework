-- | Open the lightbox on the photo whose tile was clicked (ADR-017).
-- |
-- | A mosaic tile is an Invoker Command button: `command="show-modal"` with
-- | `commandfor` pointing at the lightbox. That is what makes the lightbox
-- | open on the very first click with no script at all. What the native
-- | command cannot express is *which* photo: it opens the dialog, and the
-- | carousel inside starts at page one. Clicking the fourth tile used to show
-- | the first photo.
-- |
-- | The tile carries its index as the command's **value**, which is the
-- | argument the command never had, and not a `data-*` marker for a mounter to
-- | find — that mounter is retired. This module reads the value back when the
-- | dialog opens and scrolls the carousel to that plate.
-- |
-- | Scrolling the viewport is deliberate: `ui-sdk` reads the scroll position it
-- | already listens to, so the page, the pager, `aria-selected` and the live
-- | region all follow from one write. Pressing the matching indicator would
-- | also work, but it animates, and an animation is a window in which the next
-- | arrow key is dropped.
-- |
-- | Document-scoped, like `App.Browser.BodyFace`: installed after `load`,
-- | idempotent, and independent of whether a route hydrated.
module App.Browser.PlateInvoker
  ( install
  , plateSelector
  ) where

import Prelude

import Effect (Effect)

-- | A control that opens the lightbox on a particular plate.
plateSelector :: String
plateSelector = "[command='show-modal'][value]"

-- | Remember which plate each invoking click asked for, and apply it when the
-- | dialog opens. One listener for the whole document: the tiles are server
-- | markup with no per-element wiring, and a delegation point is the only
-- | thing that survives a page that hydrates late or not at all.
foreign import installPlateInvokerImpl :: String -> Effect Unit

install :: Effect Unit
install =
  installPlateInvokerImpl plateSelector
