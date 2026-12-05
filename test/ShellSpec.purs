-- | Frozen site chrome — the DaisyUI navbar/footer/drawer markers the shell
-- | emits, asserted against the *real document* rather than a page body.
-- |
-- | The shell moved from `App.DatastarShell` (an attribute-protocol renderer)
-- | to `App.Layout.Shell.siteShell` (a Solid component, ADR-017), and from a
-- | page-body wrapper to document chrome (`App.Layout.Page`). These assertions
-- | follow it: they render the document for a route, so what they pin is what a
-- | request actually returns.
module Test.ShellSpec (spec) where

import Prelude

import App.Layout.Page (renderDocumentWith)
import App.Page (renderRoute)
import Data.I18n (Lang(..))
import Data.Maybe (Maybe(..))
import Data.Route (Route(..))
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions.String (shouldContain, shouldNotContain)

document :: Lang -> Aff String
document lang =
  liftEffect
    ( renderDocumentWith { linkedCss: false, liveReload: false, viewTransitions: false } Nothing
        "https://example.com"
        "test-nonce-123"
        lang
        Home
        (renderRoute Home lang)
    )

spec :: Spec Unit
spec = do
  describe "App.Layout.Shell" do
    it "uses a sticky header, a main, and a footer" do
      html <- document En
      html `shouldContain` "sticky top-0 z-50"
      html `shouldContain` "data-template=\"site-header\""
      html `shouldContain` "data-template=\"site-footer\""
      html `shouldContain` "id=\"content\""
      html `shouldContain` "<main"

    it "footer column titles are not headings" do
      -- DaisyUI samples use `h6.footer-title`, which skips heading levels.
      html <- document En
      html `shouldNotContain` "<h6"

    it "the drawer toggle has an accessible name" do
      -- Two `<label for>` elements point at the checkbox now, so without an
      -- explicit name the accessible name would be both labels concatenated.
      html <- document En
      html `shouldContain` "drawer-toggle"
      html `shouldContain` "aria-label="

    it "the current route is marked with aria-current" do
      html <- document En
      html `shouldContain` "aria-current=\"page\""

    it "the page declares its language and title for the client" do
      html <- document En
      html `shouldContain` "data-page-lang=\"en\""
      html `shouldContain` "data-page-title="

    it "the shell carries no retired attribute protocol" do
      html <- document En
      html `shouldNotContain` "data-signals"
      html `shouldNotContain` "data-on:"
      html `shouldNotContain` "data-bind="
