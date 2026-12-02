-- | Scan-config lists for `make gate` (ADR-013).
-- |
-- | Allowlists, forbidden patterns, and closed module sets live here.
-- | `Policy.Law` names which laws exist; this module does not. No JSON manifest.
-- | Extend this module when the closed surface grows; agents cannot bypass by
-- | editing a config file.
module Policy.Contract
  ( bannedSubstrings
  , contentFirewallGlobPatterns
  , contentFirewallPattern
  , envReadAllowlist
  , featureViewGlobPatterns
  , featureViewImportAllowlist
  , featureViewImportGlobPatterns
  , forbiddenCallsInFeatureViews
  , forbiddenImportsInFeatureViews
  , forbiddenInAppUi
  , forbiddenInFeatureViews
  , handRolledBehaviorPatterns
  , forbiddenThemeLiterals
  , ffiAllowlist
  , moduleNameFromPath
  , policyScanExclusions
  , scriptAllowlist
  , textToneAllowlist
  , textTonePattern
  , uiPrimitiveModules
  , uiTemplateModules
  , untypedElementAllowlist
  ) where

import Prelude

import Data.Array (mapMaybe)
import Data.Maybe (Maybe)
import Data.String (Pattern(..), Replacement(..), stripPrefix, stripSuffix)
import Data.String.Common (replaceAll)

-- | Modules that quote policy literals — excluded from content scans.
policyScanExclusions :: Array String
policyScanExclusions =
  [ "src/Policy/Contract.purs"
  , "src/Policy/Law.purs"
  ]

-- | Foreign import is allowed only in these modules (ADR-003).
ffiAllowlist :: Array String
ffiAllowlist =
  [ -- The ui-sdk seam (ADR-026). Foreign data types for the opaque controllers
    -- and one import per primitive family; behavior lives in the primitive, and
    -- this module only marshals props in and callbacks out.
    "src/App/Ui/Sdk.purs"
  -- The server adapters: request/response marshalling, HTTP calls, the OS and
  -- filesystem seams the CLI needs, and Bun's SQL client.
  , "src/App/ServerBun.purs"
  , "src/App/FetchBun.purs"
  , "src/App/Bun.purs"
  , "src/App/Data/SQL.purs"
  ]

-- | The only modules allowed to emit an unescaped `<script>` body. Since
-- | ADR-017 every inline script is generated here, from a constant in this
-- | repo, with a per-request nonce.
scriptAllowlist :: Array String
scriptAllowlist =
  [ "src/App/Layout/Head.purs" ]

-- | `Solid.DOM.element` is the one untyped constructor in the view layer: it
-- | takes any tag name and any attribute record, so it can reach props no typed
-- | element exposes. It is not banned outright because three seams genuinely
-- | need it — the SVG/`details`/`img` attribute helpers, the head's script and
-- | style emitters, and the browser-side font-face injector — and no fourth
-- | does. Every other module has to go through those, which is what keeps the
-- | untyped surface countable.
untypedElementAllowlist :: Array String
untypedElementAllowlist =
  [ "src/App/Layout/Attrs.purs"
  , "src/App/Layout/Head.purs"
  ]

envReadAllowlist :: Array String
envReadAllowlist =
  [ "src/App/Env.purs"
  ]

bannedSubstrings :: Array String
bannedSubstrings =
  [ -- `purs-solid`'s one unescaped-string constructor, documented as "pass only
    -- trusted or sanitized HTML". Banning it here is what keeps ADR-001's
    -- property ("no unescaped string constructor") true under the view layer
    -- that the templates now render through. See ADR-017.
    "innerHTML"
  , "unsafeCoerce"
  , "unsafePerformEffect"
  , "unsafePartial"
  , "unsafeCompare"
  , "unsafeIndex"
  , "Data.Maybe.Unsafe"
  , "Data.Array.Unsafe"
  , "Data.String.CodePoint.Unsafe"
  , "Data.String.Unsafe"
  , "Data.Unsafe"
  , "fromJust"
  , "throwException"
  , "catchException"
  , "Effect.Unsafe"
  , "Partial"
  ]

featureViewGlobPatterns :: Array String
featureViewGlobPatterns =
  [ "src/App/Features/*/Page.purs"
  , "src/App/Features/*/View.purs"
  , "src/App/Features/*/Components/*.purs"
  ]

-- | Slot-filling seam only — Page.purs is allowed to import handlers.
featureViewImportGlobPatterns :: Array String
featureViewImportGlobPatterns =
  [ "src/App/Features/*/View.purs"
  , "src/App/Features/*/Components/*.purs"
  ]

-- | Positive allowlist: a View may import these prefixes (exact or dotted).
featureViewImportAllowlist :: Array String
featureViewImportAllowlist =
  [ "Prelude"
  , "App.Form"
  , "App.Ui.Templates"
  -- `Solid.JSX` is the view algebra itself: `render :: Lang -> JSX` is this
  -- layer's signature, so the type has to be nameable here. It carries no
  -- styling surface — `class` is a prop on an element, not something this
  -- import hands a view.
  , "Solid.JSX"
  , "Data"
  ]

contentFirewallGlobPatterns :: Array String
contentFirewallGlobPatterns =
  [ "src/App/Features/*/Page.purs"
  , "src/App/Features/*/View.purs"
  , "src/App/Ui/Templates/*.purs"
  ]

-- | Feature views fill template slots only — no styling or primitive soup (ADR-012).
forbiddenInFeatureViews :: Array String
forbiddenInFeatureViews =
  [ "class_"
  , "class:"
  , "mx-auto max-w-"
  , "text-base-content/"
  ]

-- | Interactive behaviors that must come from `App.Ui.Sdk`, not from a
-- | hand-written reimplementation (ADR-024).
-- |
-- | Every string here is a shape this tree used to contain, and each one had a
-- | bug only because it was hand-written: the DaisyUI `drawer-toggle` checkbox
-- | with its focus dance, and the `<details>` readers whose `toggle` event is
-- | queued a task behind the signal they mirror.
-- |
-- | A gate, not a convention, because the failures are invisible in review: all
-- | of these look reasonable and are only wrong in a race or at a viewport the
-- | reviewer is not looking at. The reflected forms are matched too, because
-- | `class: "drawer-toggle"` is a PureScript record field and `class="..."` is
-- | markup — a needle that only knew one of them was a hole.
handRolledBehaviorPatterns :: Array String
handRolledBehaviorPatterns =
  [ "drawer-toggle"
  -- Leading space: the id `site-drawer-button` is the ui-sdk trigger and must
  -- not trip a needle aimed at the DaisyUI *class*.
  , " drawer-button"
  , "closeDropdownElement"
  , "elementOpen"
  , "detailsOpen"
  ]

forbiddenCallsInFeatureViews :: Array String
forbiddenCallsInFeatureViews =
  [ "Ui.page"
  , "Ui.hero"
  , "Ui.container"
  , "Ui.stack"
  , "Ui.sectionTitle"
  , "Ui.prose"
  , "Ui.proseLg"
  , "Ui.alert"
  , "Ui.badge"
  , "Ui.card"
  , "cardBody"
  , "cardTitle"
  , "cardText"
  , "cardActions"
  , "pageLayout"
  , "pageHeader"
  , "pageSection"
  , "conversionSection"
  , "sectionHeader"
  , "innerPageHeader"
  ]

forbiddenInAppUi :: Array String
forbiddenInAppUi = []

contentFirewallPattern :: String
contentFirewallPattern = "text \"[A-Za-z0-9]"

textTonePattern :: String
textTonePattern = "text-base-content/"

textToneAllowlist :: Array String
textToneAllowlist =
  [ "src/App/Ui/TextTone.purs"
  ]

forbiddenThemeLiterals :: Array String
forbiddenThemeLiterals =
  [ "setAttribute('data-theme', 'light')"
  , "setAttribute('data-theme', 'dark')"
  ]

-- | Closed set — new page templates require extending Policy.Contract + ADR.
uiTemplateModules :: Array String
uiTemplateModules =
  [ "src/App/Ui/Templates/ActionLink.purs"
  , "src/App/Ui/Templates/Article.purs"
  , "src/App/Ui/Templates/Contract.purs"
  , "src/App/Ui/Templates/Editorial.purs"
  , "src/App/Ui/Templates/Feed.purs"
  , "src/App/Ui/Templates/Form.purs"
  , "src/App/Ui/Templates/Hub.purs"
  , "src/App/Ui/Templates/Landing.purs"
  , "src/App/Ui/Templates/Notice.purs"
  , "src/App/Ui/Templates/PageHeader.purs"
  , "src/App/Ui/Templates/Render.purs"
  , "src/App/Ui/Templates/Schedule.purs"
  , "src/App/Ui/Templates/Types.purs"
  ]

-- | DaisyUI primitives — styling lives here, not in new ad-hoc Ui modules.
-- | `make new-ui-primitive NAME=X` appends here automatically; adding one by
-- | hand needs no other edit (forbiddenImportsInFeatureViews derives from
-- | this list, not a second hand-typed one — see the note there for why).
uiPrimitiveModules :: Array String
uiPrimitiveModules =
  [ "src/App/Ui/Alert.purs"
  , "src/App/Ui/Avatar.purs"
  , "src/App/Ui/Badge.purs"
  , "src/App/Ui/Breadcrumbs.purs"
  , "src/App/Ui/Button.purs"
  , "src/App/Ui/Card.purs"
  , "src/App/Ui/Container.purs"
  , "src/App/Ui/Divider.purs"
  , "src/App/Ui/EmptyState.purs"
  , "src/App/Ui/Form.purs"
  , "src/App/Ui/Picture.purs"
  , "src/App/Ui/Prose.purs"
  , "src/App/Ui/Sdk.purs"
  , "src/App/Ui/Stat.purs"
  , "src/App/Ui/TextTone.purs"
  ]

-- | Derive an App.* module name from its source path
-- | (e.g. "src/App/Ui/Card.purs" -> "App.Ui.Card").
moduleNameFromPath :: String -> Maybe String
moduleNameFromPath path = do
  withoutSrc <- stripPrefix (Pattern "src/") path
  withoutExt <- stripSuffix (Pattern ".purs") withoutSrc
  pure (replaceAll (Pattern "/") (Replacement ".") withoutExt)

-- | Derived from uiPrimitiveModules, not a second hand-typed list. It used
-- | to be one, and it had already drifted: App.Ui.TextTone was in
-- | uiPrimitiveModules but missing here, so nothing stopped a feature view
-- | from importing it directly — found in a whole-codebase idiom audit,
-- | the same "same fact, two lists, no cross-check" class of bug as the
-- | Route dispatch consolidation elsewhere in this repo's history.
forbiddenImportsInFeatureViews :: Array String
forbiddenImportsInFeatureViews = mapMaybe moduleNameFromPath uiPrimitiveModules
