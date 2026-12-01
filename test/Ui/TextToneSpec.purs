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

import App.Ui.TextTone (TextTone(..), footerTitleClass, toneClass)
import Data.Array (last, nub)
import Data.Foldable (length, minimum)
import Data.Int (fromString)
import Data.Maybe (Maybe(..), fromMaybe)
import Data.String (Pattern(..), split)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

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

    it "no tone drops below the measured AA floor" do
      -- `/50` shipped here and measured 3.68:1 on #ffffff — an AA failure for
      -- any size, and it is the tone small tracked labels use. 67% is the
      -- lowest opacity that holds 4.5:1 across this palette and its two
      -- siblings, so the floor is asserted rather than only commented.
      let
        alphaOf :: String -> Int
        alphaOf cls = case last (split (Pattern "/") cls) of
          Just n -> fromMaybe 100 (fromString n)
          Nothing -> 100

        lowest = fromMaybe 100 (minimum (map (alphaOf <<< toneClass) allTones))
      (lowest >= 67) `shouldEqual` true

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
