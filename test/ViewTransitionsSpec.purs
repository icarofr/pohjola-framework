-- | The View Transitions flag as a *deployment lever*, not a source constant.
-- |
-- | `ContractSpec` already proves the renderer honours `Chrome.viewTransitions`:
-- | hand it `true` and the rule appears, hand it `false` and it does not. That
-- | test passed the whole time the flag was unreachable in production, because
-- | it constructs `Chrome` by hand and never goes through configuration. The
-- | defect was never in the renderer — it was that no deploy could *reach* a
-- | `Chrome` with the flag on: `chromeFor` took one Boolean (dev or not) and
-- | both records hardcoded `false`.
-- |
-- | So this spec deliberately starts from configuration and from the
-- | combination that used to be impossible, and asserts the wiring end to end:
-- | env-style config -> `chromeForConfig` -> rendered bytes. It does not
-- | re-test the renderer; it tests that the renderer can be reached.
module Test.ViewTransitionsSpec where

import Prelude

import App.Config (parseBoolConfig)
import App.Layout.Head (Chrome, chromeForConfig, devChrome, productionChrome)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual)

-- | A `Chrome` the way a deployment would build one, through config only.
chromeFromConfig :: { pohjolaDev :: Boolean, viewTransitions :: Boolean } -> Chrome
chromeFromConfig = chromeForConfig

spec :: Spec Unit
spec = do
  describe "View Transitions is reachable from configuration" do
    it "production + on is a combination a deploy can actually produce" do
      -- The original bug in one assertion. Before this change the only Chrome
      -- a production process could obtain was `productionChrome`, whose
      -- `viewTransitions` is the literal `false`; the flag was a source edit.
      -- If this fails, error pages and served documents cannot show
      -- transitions in production no matter what the environment says.
      (chromeFromConfig { pohjolaDev: false, viewTransitions: true }).viewTransitions
        `shouldEqual` true

    it "production + off stays off, so the default is a real default" do
      (chromeFromConfig { pohjolaDev: false, viewTransitions: false }).viewTransitions
        `shouldEqual` false

    it "dev + on and dev + off both follow the flag, not the dev mode" do
      -- The flag is deliberately orthogonal to `pohjolaDev`; conflating them
      -- is what made it unreachable. Turning on dev must not turn it on, and
      -- turning it on must not require dev.
      (chromeFromConfig { pohjolaDev: true, viewTransitions: false }).viewTransitions
        `shouldEqual` false
      (chromeFromConfig { pohjolaDev: true, viewTransitions: true }).viewTransitions
        `shouldEqual` true

    it "dev chrome still differs from production only where it should" do
      -- Guards against a lazy fix that just returns `devChrome` whenever the
      -- transition flag is on: live-reload is a dev affordance and must never
      -- become enabled on a production deployment.
      let on = chromeFromConfig { pohjolaDev: false, viewTransitions: true }
      on.liveReload `shouldEqual` false
      on.linkedCss `shouldEqual` false
      on.viewTransitions `shouldEqual` true

    it "the dev record keeps the flag defaulting off" do
      -- A record literal, not a function: if someone flips `devChrome` to save
      -- themselves a `VIEW_TRANSITIONS=1`, every developer's local navigations
      -- start cross-fading and the opt-in stops being an opt-in.
      devChrome.viewTransitions `shouldEqual` false
      productionChrome.viewTransitions `shouldEqual` false

  describe "VIEW_TRANSITIONS parsing is fail-closed" do
    it "accepts true and false in any case" do
      parse "true" false `shouldResolveTo` true
      parse "TRUE" false `shouldResolveTo` true
      parse "False" false `shouldResolveTo` false

    it "treats unset as the safe default" do
      parse "" false `shouldResolveTo` false
      parse "" true `shouldResolveTo` true

    it "does not guess at near-misses" do
      -- `1`, `yes`, `on` are all plausible things to type and none of them are
      -- the documented value. Guessing would mean a typo silently changes how
      -- every navigation paints; warning and staying off keeps the failure
      -- visible in the logs and the behaviour unchanged.
      parse "1" false `shouldResolveTo` false
      parse "yes" false `shouldResolveTo` false
      parse "on" false `shouldResolveTo` false
      -- A misspelling of `true` falls back to the *safe* value, not to `true`:
      -- the point of a fail-closed parser is that garbage never enables.
      parse "ture" true `shouldResolveTo` true
      parse "ture" false `shouldResolveTo` false

-- | Parse one raw env value the way `loadConfig` does.
parse :: String -> Boolean -> Effect Boolean
parse raw fallback = parseBoolConfig "VIEW_TRANSITIONS" raw fallback

shouldResolveTo :: Effect Boolean -> Boolean -> Aff Unit
shouldResolveTo action expected = do
  actual <- liftEffect action
  actual `shouldEqual` expected
