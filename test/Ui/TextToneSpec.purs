-- | Three semantic roles, three opacities that cannot collapse into each other.
-- |
-- | The gate (`text tone seam only in App.Ui.TextTone`) proves nothing outside
-- | this module emits a `text-base-content/` opacity. It cannot prove the
-- | module emits *different* ones: `Copy` and `Meta` returning the same string
-- | passes the scan and looks correct to a compiler, while the seam it is
-- | supposed to provide has quietly become one role with two names. That is the
-- | deletion test below, and it is the reason this spec exists.
module Test.Ui.TextToneSpec where

import Prelude

import App.Bun (readTextFile)
import App.Ui.TextTone (TextTone(..), footerTitleClass, toneClass)
import Data.Array (nub)
import Data.Either (Either(..))
import Data.Foldable (for_, length)
import Data.Maybe (Maybe(..))
import Data.Number.Format (fixed, toStringWith)
import Effect.Aff (throwError)
import Effect.Exception (error)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)
import Test.Support.Contrast (aaFloor, alphaOf, contrastRatio, over, tokenIn)

allTones :: Array TextTone
allTones = [ Ink, Copy, Meta ]

spec :: Spec Unit
spec = do
  describe "App.Ui.TextTone" do
    it "Ink is the full base-content token, not an opacity" do
      toneClass Ink `shouldEqual` "text-base-content"

    it "Copy and Meta are supporting tones, both distinct from Ink" do
      toneClass Copy `shouldEqual` "text-base-content/70"
      toneClass Meta `shouldEqual` "text-base-content/67"

    -- `/50` shipped here and measured 3.68:1 on #ffffff — an AA failure at any
    -- size, and it is the tone small tracked labels use. The floor used to be
    -- asserted as an *alpha* (`>= 67`) with the ratio in a comment; those are
    -- not the same claim, because the ratio is fixed by the palette. This
    -- computes it from `css/input.css` so a retune fails here instead of
    -- shipping. Measured 6.88:1 light / 8.57:1 dark at the lowest tone.
    it "every tone clears 4.5:1 against the surface it ships on" do
      css <- readTextFile "css/input.css" >>= case _ of
        Right body -> pure body
        Left err -> throwError (error ("css/input.css: " <> err))
      let
        need nm = case tokenIn nm css of
          Just c -> pure c
          Nothing -> throwError (error ("no --color-" <> nm <> " in css/input.css"))
      surface <- need "base-100"
      ink <- need "base-content"
      for_ allTones \tone ->
        let
          cls = toneClass tone
          ratio = contrastRatio (over (alphaOf cls) ink surface) surface
        in
          if ratio < aaFloor then
            throwError
              ( error
                  ( cls <> " reads " <> showRatio ratio
                      <> ":1 over base-100, under the "
                      <> showRatio aaFloor
                      <> ":1 AA floor"
                  )
              )
          else pure unit

    it "every role has its own opacity (the deletion test)" do
      let
        distinct :: Int
        distinct = length (nub (map toneClass allTones))

        total :: Int
        total = length allTones
      distinct `shouldEqual` total

    it "footer column labels are full-contrast, never Daisy's 60% mute" do
      -- `footer-title` sets `opacity: .6` itself. Leaving it there makes the
      -- one label a reader scans by the least legible text in the column, so
      -- the seam keeps the recipe's spacing and overwrites the mute.
      footerTitleClass `shouldEqual` "footer-title opacity-100 text-base-content"

-- | Two decimal places, so a ratio prints as `4.77` and not `4.771234`.
showRatio :: Number -> String
showRatio n = toStringWith (fixed 2) n
