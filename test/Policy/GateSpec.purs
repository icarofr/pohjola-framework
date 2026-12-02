-- | Structural policy gate — Law catalog needles + Contract scans (make gate).
module Test.Policy.GateSpec (gateSpec) where

import Prelude

import App.Bun (readTextFile)
import App.Theme (themeInitScript, themeDarkName, themeLightName)
import Data.Array (concat, filter)
import Data.Either (Either(..))
import Data.Route (allRoutes, isStaticRoute)
import Data.String as String
import Data.String.Pattern (Pattern(..))
import Data.Foldable (for_)
import Data.Traversable (for)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)
import Policy.Contract as Policy
import Policy.Law as Law
import Test.Policy.Scan (containsSubstring)
import Test.Policy.Scan as Scan
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldSatisfy)
import Test.Spec.Assertions.String as StrAssert

gateSpec :: Spec Unit
gateSpec =
  describe "Policy gate (Law catalog + Contract scans)" do
    it "no raw/Raw words in src/" do
      offenders <- Scan.findRawInSrc "src"
      offenders `shouldEqual` []

    it "no banned substrings in src/" do
      offenders <- Scan.findBannedInSrc Policy.bannedSubstrings "src"
      Scan.withoutPolicyExclusions Policy.policyScanExclusions offenders `shouldEqual` []

    it "no foreign import outside allowlist" do
      offenders <- Scan.findForeignImportsOutsideAllowlist Policy.ffiAllowlist "src"
      offenders `shouldEqual` []

    -- The allowlist's other direction: an entry is a claim that a module is a
    -- JS boundary. A module that was deleted, or stopped importing JS, must not
    -- keep its permission — that is how `App.Ui.Sdk` stayed "the FFI seam" for
    -- a whole release after its only caller was gone (ADR-023).
    it "every allowlisted FFI module exists and still imports JS" do
      offenders <- Scan.findAllowlistedModulesMissingForeignImport Policy.ffiAllowlist
      offenders `shouldEqual` []

    -- The probe: the check has to *report* a dead entry, not merely pass on a
    -- list that happens to be healthy. A path that does not exist and a real
    -- module with no foreign import are the two shapes an orphaned entry takes.
    it "the dead-entry probe reports both a missing module and a JS-free one" do
      offenders <- Scan.findAllowlistedModulesMissingForeignImport
        [ "src/App/NoSuchModule.purs"
        , "src/App/Ui/TextTone.purs"
        ]
      offenders `shouldEqual`
        [ "src/App/NoSuchModule.purs (missing)"
        , "src/App/Ui/TextTone.purs (no foreign import)"
        ]

    -- uiPrimitiveModules is what makes the feature-view import ban mean
    -- something, so an entry naming a file that was never written is a rule
    -- about nothing. Every other check walks real files, so a list that names
    -- files from another repo would pass forever.
    it "every uiPrimitiveModules entry resolves to a real file" do
      absent <- Scan.findMissingContractFiles Policy.uiPrimitiveModules
      absent `shouldEqual` []

    it "the dead-entry probe reports a file that was never written" do
      absent <- Scan.findMissingContractFiles
        [ "src/App/Ui/NoSuchPrimitive.purs"
        , "src/App/Ui/TextTone.purs"
        ]
      absent `shouldEqual` [ "src/App/Ui/NoSuchPrimitive.purs" ]

    -- The compiled tree ships in both bundles, so an export nothing reads is
    -- dead weight in every byte served. enora-chartier carried `dialog` and
    -- `collapsible` readers-less; nothing noticed because no check looked at
    -- the tree's contents.
    it "every ui-sdk tree export has a reader in the adapter" do
      orphans <- Scan.findTreeExportsWithoutReader
      orphans `shouldEqual` []

    -- The regression that shipped in the framework and was inherited by both
    -- forks: slides handed to `CarouselContent` as raw children, which emits
    -- no `role="group"` and no `aria-roledescription="slide"`. Unfixable by a
    -- render test here because a bare primitive throws outside a page root.
    -- The immutable-cache failure that looks like a broken app: a stale
    -- manifest names a bundle that was rebuilt away, so the browser 404s the
    -- script once and never re-fetches it for a year. Server markup renders,
    -- nothing hydrates, and every interactive behaviour silently stops.
    it "the client bundle the HTML references exists on disk" do
      dangling <- Scan.findDanglingClientAsset
      dangling `shouldEqual` []

    it "the carousel adapter wraps every slide in ui-sdk's item part" do
      offenders <- Scan.findCarouselWithoutItems
      offenders `shouldEqual` []

    it "no hand-rolled interactive behavior (ui-sdk owns it)" do
      files <- liftGlob Policy.featureViewGlobPatterns
      let allFiles = files <> [ "src/App/Layout/Shell.purs" ]
      offenders <- Scan.findForbiddenInCode Policy.handRolledBehaviorPatterns allFiles
      offenders `shouldEqual` []

    -- The adoption is "every primitive that can be one", and the exceptions are
    -- enumerated in docs/audits/2026-12-02-ui-sdk-surface-audit.md with the
    -- measurement that justifies each. This asserts the audit still describes
    -- the tree: form fields are the one control family that stays native, so a
    -- form widget appearing in the seam means the audit is now stale and must
    -- be rewritten rather than quietly contradicted.
    it "the ui-sdk surface audit still describes the tree" do
      audit <- readTextFile "docs/audits/2026-12-02-ui-sdk-surface-audit.md"
      case audit of
        Left err -> err `shouldEqual` ""
        Right text -> do
          text `StrAssert.shouldContain` "no form route"
          -- The audit must keep the corrected measurement: this claim was once
          -- the opposite, and it was wrong. Asserting the correction keeps a
          -- future edit from silently restoring the false version.
          text `StrAssert.shouldContain` "That was wrong"
          -- The sweep is the difference between auditing the catalog and
          -- auditing the ticket's guesses. Nine rows had no surface; that has
          -- to stay written down or the next reader re-opens the question.
          text `StrAssert.shouldContain` "The catalog sweep, not just the guessed rows"
          -- The adapter comparison is where the framework's own defect was
          -- found. Losing it would leave the next reader re-deriving it.
          text `StrAssert.shouldContain` "The carousel adapter, compared across the three"
          -- The two invariants a scan cannot reach. Both are measured now, and
          -- the doc has to keep saying so or the next reader assumes they are
          -- still open.
          text `StrAssert.shouldContain` "two invariants a manifest scan cannot reach"
      seam <- readTextFile "src/App/Ui/Sdk.purs"
      case seam of
        Left err -> err `shouldEqual` ""
        Right text ->
          -- A form control in the seam would be the audit's first contradiction.
          (containsSubstring text "Control" || containsSubstring text "Field")
            `shouldEqual` false
    it "no script elements outside allowlist" do
      offenders <- Scan.findScriptsOutsideAllowlist Policy.scriptAllowlist "src"
      offenders `shouldEqual` []

    -- The scan has to see *both* constructors, or the allowlist is a claim
    -- about the retired builder only. This pins the second one with a probe:
    -- a module that reaches for `Solid.DOM.element "script"` outside
    -- `App.Layout.Head` must be reported, not compiled into a page.
    it "solid's untyped element \"script\" is caught too" do
      Scan.containsScriptElement "D.element \"script\" { nonce } [ text body ]"
        `shouldEqual` true
      Scan.containsScriptElement "el \"script\" [] []"
        `shouldEqual` true
      Scan.containsScriptElement "H.div { class: \"x\" } [ text \"script\" ]"
        `shouldEqual` false

    it "no untyped Solid element outside allowlist" do
      offenders <- Scan.findUntypedElementsOutsideAllowlist Policy.untypedElementAllowlist "src"
      offenders `shouldEqual` []

    -- The allowlist is only a count if the matcher ignores the constructors
    -- that merely share a prefix. A `createElement` helper or a record field
    -- called `element` must not be reported as using the untyped hole.
    it "untyped element matcher is not a substring trap" do
      Scan.containsUntypedElement "D.element \"path\" { d } []"
        `shouldEqual` true
      Scan.containsUntypedElement "H.div { class: \"x\" } []"
        `shouldEqual` false
      Scan.containsUntypedElement "browserCreateElement \"div\""
        `shouldEqual` false

    it "no env read outside allowlist" do
      offenders <- Scan.findEnvReadsOutsideAllowlist Policy.envReadAllowlist "src"
      offenders `shouldEqual` []

    it "no hardcoded copy in feature views or shared templates" do
      files <- liftGlob Policy.contentFirewallGlobPatterns
      offenders <- Scan.findHardcodedTextInFiles Policy.contentFirewallPattern files
      offenders `shouldEqual` []

    it "no forbidden patterns in feature views" do
      files <- liftGlob Policy.featureViewGlobPatterns
      offenders <- Scan.findForbiddenInFiles Policy.forbiddenInFeatureViews files
      offenders `shouldEqual` []

    it "no forbidden imports in feature views" do
      files <- liftGlob Policy.featureViewGlobPatterns
      offenders <- Scan.findForbiddenImportsInFiles Policy.forbiddenImportsInFeatureViews files
      offenders `shouldEqual` []

    it "feature views only import allowlisted prefixes" do
      files <- liftGlob Policy.featureViewImportGlobPatterns
      offenders <- Scan.findDisallowedImportsInFiles Policy.featureViewImportAllowlist files
      offenders `shouldEqual` []

    it "a body-reading Main POST calls sameOriginOk" do
      offenders <- Scan.findMutatingPostMissingOriginGate "src/App/Main.purs"
      offenders `shouldEqual` []

    it "every Law appears in GUARANTEES.md" do
      md <- readTextFile "docs/GUARANTEES.md"
      case md of
        Left err -> err `shouldEqual` ""
        Right text ->
          for_ Law.allLaws \law ->
            text `StrAssert.shouldContain` (Law.catalogNeedle law)

    it "no forbidden calls in feature views" do
      files <- liftGlob Policy.featureViewGlobPatterns
      offenders <- Scan.findForbiddenInFiles Policy.forbiddenCallsInFeatureViews files
      offenders `shouldEqual` []

    it "feature views do not concatenate el tags" do
      files <- liftGlob Policy.featureViewGlobPatterns
      offenders <- Scan.findConcatenatedEl files
      offenders `shouldEqual` []

    it "the retired transport has not come back" do
      offenders <- Scan.findRetiredTransportInSrc "src"
      offenders `shouldEqual` []

    it "no cross-feature imports" do
      offenders <- Scan.findCrossFeatureImports "src/App/Features"
      offenders `shouldEqual` []

    it "every feature Page has a sibling View.purs" do
      missing <- Scan.findFeaturesMissingView "src/App/Features"
      missing `shouldEqual` []

    -- App.Cli.ExportStatic renders every isStatic:true route with a
    -- placeholder Config (real values aren't available at export time),
    -- on the invariant that no static route's render path actually reads
    -- it. Derived from the real Data.Route.isStaticRoute, not a
    -- hand-maintained list of feature names -- if that invariant is ever
    -- violated, every static export would otherwise silently bake in
    -- placeholder Config values with no error at all.
    it "static-route features do not import App.Config" do
      let staticFeatureGlobs = map (\route -> "src/App/Features/" <> show route <> "/*.purs") (filter isStaticRoute allRoutes)
      files <- liftGlob staticFeatureGlobs
      offenders <- Scan.findForbiddenImportsInFiles [ "App.Config" ] files
      offenders `shouldEqual` []

    it "every feature View imports App.Ui.Templates.Render" do
      missing <- Scan.findFeatureViewsMissingTemplateRender "src/App/Features"
      missing `shouldEqual` []

    it "no extra App.Ui.Templates modules" do
      extras <- Scan.findExtraFiles Policy.uiTemplateModules "src/App/Ui/Templates/*.purs"
      extras `shouldEqual` []

    it "no extra App.Ui primitive modules" do
      extras <- Scan.findExtraFiles Policy.uiPrimitiveModules "src/App/Ui/*.purs"
      extras `shouldEqual` []

    it "text tone seam only in App.Ui.TextTone" do
      offenders <- Scan.findTextToneViolations Policy.textTonePattern Policy.textToneAllowlist "src"
      Scan.withoutPolicyExclusions Policy.policyScanExclusions offenders `shouldEqual` []

    it "forbidden theme literals absent from src/App" do
      files <- liftEffect $ Scan.findFilesMatching "src/App/**/*.purs"
      offenders <- Scan.findForbiddenInFiles Policy.forbiddenThemeLiterals files
      offenders `shouldEqual` []

    it "themeInitScript applies data-theme without html.dark" do
      themeInitScript `StrAssert.shouldContain` "setAttribute('data-theme'"
      themeInitScript `StrAssert.shouldContain` themeLightName
      themeInitScript `StrAssert.shouldContain` themeDarkName
      themeInitScript `shouldSatisfy` (\s -> not (String.contains (Pattern "classList") s))

liftGlob :: Array String -> Aff (Array String)
liftGlob patterns = do
  batches <- for patterns (\pattern -> liftEffect $ Scan.findFilesMatching pattern)
  pure (concat batches)
