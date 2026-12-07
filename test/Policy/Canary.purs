-- | Policy canaries — proof that the gate's scanners still fire.
-- |
-- | `Test.Policy.GateSpec` asserts that the real `src/` tree is clean. That
-- | assertion is only worth anything if the scanner behind it can still
-- | detect a violation. A pattern that quietly stops matching and a scanner
-- | that correctly finds nothing produce the *same* empty array, and the gate
-- | cannot tell them apart.
-- |
-- | So for each scanner this plants a violation under `policy-canary/`,
-- | outside every glob the real gate scans (`src/` and `docs/`), runs the
-- | *real* scanner over that root, and asserts the scanner reports the
-- | planted file.
-- |
-- | This is the canary pattern `paris-spurs` uses (`scripts/canaries.ts` +
-- | `lint/canary/seams/`, 80 plants) and `cookout` uses (`scripts/canaries.ts`
-- | + `lint/canary/`): a planted violation that must be caught, asserted
-- | alongside the rules themselves.
-- |
-- | Planting happens at gate runtime rather than on disk because spago
-- | compiles `src/` and `test/` — a checked-in `raw` would fail `spago build`
-- | before any scanner could run. `make gate` removes `policy-canary/` before
-- | and after the run.
-- |
-- | ## What is deliberately not canaried
-- |
-- | `no cross-feature imports` cannot be canaried without changing it:
-- | `Scan.featureOfPath` matches the literal prefix `src/App/Features/`, so
-- | the scanner ignores every path outside `src/`. That is a real limitation
-- | of the scanner, recorded here rather than papered over with a canary that
-- | would pass by scanning nothing.
module Test.Policy.Canary
  ( canaryRoot
  , canarySpec
  ) where

import Prelude

import App.Bun (writeTextFile)
import Data.Either (Either(..))
import Effect.Aff (Aff)
import Policy.Contract (bannedSubstrings, textTonePattern)
import Test.Policy.Scan as Scan
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

-- | Outside every glob the gate scans. `make gate` removes this directory
-- | before and after the run.
canaryRoot :: String
canaryRoot = "policy-canary"

plant :: String -> String -> Aff Unit
plant name body = do
  result <- writeTextFile (canaryRoot <> "/" <> name) body
  case result of
    Left err -> err `shouldEqual` ""
    Right _ -> pure unit

-- | A parseable PureScript module carrying a violation.
planted :: String -> String
planted name =
  "module "
    <> name
    <> " where\n\n-- planted: must be caught by the gate\n"
    <> "value :: Int\nvalue = 0\n"

canarySpec :: Spec Unit
canarySpec =
  describe "Policy canaries (planted violations must be caught)" do
    it "no raw/Raw words in src/ catches a planted raw" do
      plant "CanaryRaw.purs" (planted "CanaryRaw" <> "\nraw :: forall a. a -> a\nraw x = x\n")
      offenders <- Scan.findRawInSrc canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryRaw.purs" ]

    it "no banned substrings in src/ catches fromJust" do
      plant "CanaryBanned.purs" (planted "CanaryBanned" <> "\nsafe :: Int -> Int\nsafe = fromJust >>> identity\n")
      offenders <- Scan.findBannedInSrc bannedSubstrings canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryBanned.purs" ]

    it "no foreign import outside allowlist catches a foreign import" do
      plant "CanaryFfi.purs" (planted "CanaryFfi" <> "\nforeign import evil :: Int -> Int\n")
      offenders <- Scan.findForeignImportsOutsideAllowlist [] canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryFfi.purs" ]

    it "no script elements outside allowlist catches an el script tag" do
      plant "CanaryScript.purs" (planted "CanaryScript" <> "\nsneaky :: String\nsneaky = \"el \"script\"\"\n")
      offenders <- Scan.findScriptsOutsideAllowlist [] canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryScript.purs" ]

    it "no env read outside allowlist catches Node.Process" do
      plant "CanaryEnv.purs" (planted "CanaryEnv" <> "\nleak :: String\nleak = \"Node.Process\"\n")
      offenders <- Scan.findEnvReadsOutsideAllowlist [] canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryEnv.purs" ]

    it "no raw Datastar strings outside App.Datastar catches data-show" do
      plant "CanaryDatastar.purs" (planted "CanaryDatastar" <> "\nshowIt :: String\nshowIt = \"attr \"data-show\"\"\n")
      offenders <- Scan.findRawDatastarOutsideDatastar canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryDatastar.purs" ]

    it "no forbidden imports in feature views catches a banned module" do
      let view = canaryRoot <> "/App/Features/CanaryC/View.purs"
      plant "App/Features/CanaryC/View.purs"
        "module App.Features.CanaryC.View where\n\nimport App.Config\n"
      offenders <- Scan.findForbiddenImportsInFiles [ "App.Config" ] [ view ]
      offenders `shouldEqual` [ view ]

    it "a body-reading Main POST calls sameOriginOk catches a missing gate" do
      let main' = canaryRoot <> "/App/Main.purs"
      plant "App/Main.purs" "module App.Main where\n\nunsafeRead body = body.req.body\n"
      offenders <- Scan.findMutatingPostMissingOriginGate main'
      offenders `shouldEqual` [ main' ]

    it "text tone seam catches a forbidden tone token" do
      plant "CanaryTone.purs" (planted "CanaryTone" <> "\ntone :: String\ntone = \"" <> textTonePattern <> "60\"\n")
      offenders <- Scan.findTextToneViolations textTonePattern [] canaryRoot
      offenders `shouldEqual` [ canaryRoot <> "/CanaryTone.purs" ]

    it "scanner reports nothing over a root with no plants (negative control)" do
      -- A scanner that reports every file would make the canaries above pass
      -- for the wrong reason. Over a directory with no plants, the same
      -- scanner must report nothing.
      offenders <- Scan.findRawInSrc (canaryRoot <> "/no-such-dir")
      offenders `shouldEqual` []
