-- | Shared source scanners for policy enforcement (PolicySpec).
module Test.Policy.Scan
  ( containsBanned
  , containsForeignImport
  , containsRetiredTransport
  , containsScriptElement
  , containsUntypedElement
  , containsRawWord
  , containsSubstring
  , featureOfModule
  , featureOfPath
  , findBannedInSrc
  , findCrossFeatureImports
  , findEnvReadsOutsideAllowlist
  , findExtraFiles
  , findFeatureViewsMissingTemplateRender
  , findFeaturesMissingView
  , findFilesMatching
  , findForbiddenImportsInFiles
  , findDisallowedImportsInFiles
  , findMutatingPostMissingOriginGate
  , findConcatenatedEl
  , findForbiddenInCode
  , findForbiddenInFiles
  , findMissingContractFiles
  , findTreeExportsWithoutReader
  , findCarouselWithoutItems
  , findDanglingClientAsset
  , findForeignImportsOutsideAllowlist
  , findAllowlistedModulesMissingForeignImport
  , findHardcodedTextInFiles
  , findRetiredTransportInSrc
  , findRawInSrc
  , findScriptsOutsideAllowlist
  , findUntypedElementsOutsideAllowlist
  , findTextToneViolations
  , pursFilesUnder
  , withoutPolicyExclusions
  ) where

import Prelude

import App.Bun (exists, glob, readTextFile)
import Data.Array (concat, elem, filter, last, length, mapMaybe, uncons)
import Data.Char (toCharCode)
import Data.Either (Either(..))
import Data.Foldable (any)
import Data.Maybe (Maybe(..), fromMaybe, isJust)
import Data.String (joinWith, trim)
import Data.String.CodeUnits (fromCharArray, stripPrefix, stripSuffix, toCharArray) as CodeUnits
import Data.String.Common (split) as Common
import Data.String.Pattern (Pattern(..))
import Data.Traversable (for)
import Effect (Effect)
import Effect.Aff (Aff)
import Effect.Class (liftEffect)

pursFilesUnder :: String -> Effect (Array String)
pursFilesUnder dir = glob (dir <> "/**/*.purs")

findFilesMatching :: String -> Effect (Array String)
findFilesMatching pattern = glob pattern

withoutPolicyExclusions :: Array String -> Array String -> Array String
withoutPolicyExclusions exclusions files =
  filter (\f -> not (elem f exclusions)) files

containsSubstring :: String -> String -> Boolean
containsSubstring needle haystack =
  length (Common.split (Pattern needle) haystack) > 1

containsRawWord :: String -> Boolean
containsRawWord str =
  let
    spaced = CodeUnits.fromCharArray (map spaceOut (CodeUnits.toCharArray str))
  in
    any (\w -> w == "raw" || w == "Raw") (Common.split (Pattern " ") spaced)
  where
  spaceOut c = if isWordChar c then c else ' '

isWordChar :: Char -> Boolean
isWordChar c =
  let
    n = toCharCode c
  in
    (n >= 48 && n <= 57)
      || (n >= 65 && n <= 90)
      || (n >= 97 && n <= 122)
      || n == 95

containsBanned :: Array String -> String -> Boolean
containsBanned patterns str =
  any (\b -> containsSubstring b str) patterns

-- | The Datastar surface that ADR-017 deleted: its attribute constructors, its
-- | request header, and the module names. Any occurrence means the retirement
-- | is incomplete, so the gate fails rather than silently carrying both models.
-- |
-- | Deliberately NOT a blanket "datastar" ban: `src/` may legitimately explain
-- | the history in a comment. The matchers below are the concrete shapes a
-- | resurrected seam has to take — an attribute builder, the header literal, or
-- | the module reference — so a comment saying "Datastar was retired" passes and
-- | `import App.Datastar` does not.
containsRetiredTransport :: String -> Boolean
containsRetiredTransport str =
  any (\b -> containsSubstring b str) banned
  where
  banned =
    [ "App.Datastar"
    , "dsShellRouterScript"
    , "datastar-request"
    , "datastar-patch-elements"
    , "data-signals"
    , "data-on:"
    , "\"datastar\""
    ]

containsForeignImport :: String -> Boolean
containsForeignImport str =
  containsSubstring "foreign import" str

-- | The allowlist's other direction. `findForeignImportsOutsideAllowlist`
-- | catches a module that imports JS without permission; this catches a
-- | *permission* with no import behind it. That is how a deleted module leaves
-- | its entry behind: the gate still lists `App.Ui.Sdk` as an FFI boundary
-- | long after the module and its only caller are gone (ADR-023), and every
-- | later reader counts a seam that does not exist. A listed module must exist
-- | *and* still declare a foreign import.
-- | Report every path in a contract list that does not exist on disk.
-- |
-- | `uiPrimitiveModules` is what makes the feature-view import ban mean
-- | something, so an entry naming a file that was never written is a rule about
-- | nothing. This is the check that walks the list instead of the tree.
-- | Every name a ui-sdk tree exports must have a reader in the adapter.
-- |
-- | The tree is bundled into *both* server and browser output, so an export
-- | with no reader is not free: enora-chartier once exported `dialog` and
-- | `collapsible` that `App.Ui.Sdk` never imported, putting two compiled trees
-- | — including the largest primitive in the package — into every bundle.
-- | The carousel adapter must wrap each slide in ui-sdk's own item part.
-- |
-- | `CarouselItem` is what emits `role="group"` and
-- | `aria-roledescription="slide"` per slide. Handing the slide nodes straight
-- | to `CarouselContent` paints identical pixels and announces the whole set as
-- | one block, and nothing fails: the carousel scrolls, the suites stay green.
-- | The framework shipped exactly that, and every fork inherited it.
-- |
-- | A source check rather than a render check: a bare primitive cannot be
-- | server-rendered outside a page root (`Cannot get child id from owner
-- | without an id`), and the framework has no page that renders a carousel at
-- | all, so the composition invariant is the only thing that can be asserted
-- | from the tree.
-- | The served client bundle must exist on disk under the name the HTML uses.
-- |
-- | `assetCachePolicy` is `public, max-age=31536000, immutable`, so a wrong name
-- | is not a slow page — it is a 404 the browser will not re-fetch for a year.
-- | The symptom is a site that renders its server markup and then never
-- | hydrates: the drawer opens with no focus management, the carousel does not
-- | page, and nothing throws. That is indistinguishable from "the behaviour is
-- | broken" in a bug report, which is exactly how it was reported.
-- |
-- | `ContractSpec` only asserted the HTML mentions `clientAssetPath`. A test
-- | that checks a reference exists somewhere is not a test that the reference
-- | resolves.
findDanglingClientAsset :: Aff (Array String)
findDanglingClientAsset = do
  declared <- readTextFile "src/App/Layout/ClientAsset.purs"
  case declared of
    Left _ -> pure [ "src/App/Layout/ClientAsset.purs unreadable" ]
    Right text -> case nameIn text of
      Nothing -> pure [ "ClientAsset.purs declares no client-<hash>.js path" ]
      Just file -> do
        present <- liftEffect (exists ("static/assets/js/" <> file))
        pure if present then [] else [ "the served bundle " <> file <> " is not in static/assets/js" ]
  where
  -- The single quoted literal in the generated module.
  nameIn text = case uncons (mapMaybe quoted (Common.split (Pattern "\n") text)) of
    Just { head } -> Just head
    Nothing -> Nothing

  -- The generated module holds one quoted string, `/assets/js/client-<hash>.js`.
  -- Take the basename: the check is about `static/assets/js/`, and comparing
  -- against the served path would always miss.
  quoted line = case uncons (Common.split (Pattern "\"") line) of
    Just { tail } -> case uncons tail of
      Just { head } ->
        case last (Common.split (Pattern "/") head) of
          Just file ->
            if isJust (CodeUnits.stripSuffix (Pattern ".js") file) then Just file
            else Nothing
          Nothing -> Nothing
      Nothing -> Nothing
    Nothing -> Nothing

findCarouselWithoutItems :: Aff (Array String)
findCarouselWithoutItems = do
  adapter <- readTextFile "src/App/Ui/Sdk.js"
  case adapter of
    Left _ -> pure [ "src/App/Ui/Sdk.js unreadable" ]
    Right text ->
      pure
        ( if
            containsSubstring "carousel.CarouselContent" text
              && not (containsSubstring "carousel.CarouselItem" text) then [ "App.Ui.Sdk renders CarouselContent children without CarouselItem" ]
          else []
        )

findTreeExportsWithoutReader :: Aff (Array String)
findTreeExportsWithoutReader = do
  ssr <- readTextFile "ui-sdk-trees/tree.js"
  dom <- readTextFile "ui-sdk-trees/tree.dom.js"
  adapter <- readTextFile "src/App/Ui/Sdk.js"
  case ssr, dom, adapter of
    Right s, Right d, Right a ->
      pure (mapMaybe identity (map check (namesIn s)))
      where
      check name =
        if
          not (containsSubstring ("tree." <> name) a)
            || not (containsSubstring ("as " <> name <> " ") d) then Just name
        else Nothing
    _, _, _ -> pure [ "ui-sdk-trees or App/Ui/Sdk.js unreadable" ]

-- | Export names from a tree's `export * as name from "…"` lines.
namesIn :: String -> Array String
namesIn source =
  mapMaybe extract (Common.split (Pattern "\n") source)
  where
  extract line = do
    rest <- CodeUnits.stripPrefix (Pattern "export * as ") (trim line)
    case uncons (Common.split (Pattern " ") rest) of
      Just { head } -> Just head
      Nothing -> Nothing

findMissingContractFiles :: Array String -> Aff (Array String)
findMissingContractFiles paths = do
  results <- for paths \path -> do
    present <- liftEffect (exists path)
    pure if present then Nothing else Just path
  pure (mapMaybe identity results)

findAllowlistedModulesMissingForeignImport :: Array String -> Aff (Array String)
findAllowlistedModulesMissingForeignImport allowlist = do
  results <- for allowlist \file -> do
    content <- readTextFile file
    pure case content of
      Left _ -> Just (file <> " (missing)")
      Right c -> if containsForeignImport c then Nothing else Just (file <> " (no foreign import)")
  pure (mapMaybe identity results)

findRawInSrc :: String -> Aff (Array String)
findRawInSrc root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c -> if containsRawWord c then Just file else Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

findBannedInSrc :: Array String -> String -> Aff (Array String)
findBannedInSrc patterns root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c -> if containsBanned patterns c then Just file else Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

findForeignImportsOutsideAllowlist :: Array String -> String -> Aff (Array String)
findForeignImportsOutsideAllowlist allowlist root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    if any (_ == file) allowlist then pure Nothing
    else do
      content <- readTextFile file
      pure case content of
        Right c -> if containsForeignImport c then Just file else Nothing
        Left _ -> Nothing
  pure (mapMaybe identity results)

-- | A `<script>` element is constructible two ways: as a typed element
-- | (`H.script`) and through `purs-solid`'s untyped constructor
-- | (`Solid.DOM.element "script"`, usually imported as `D.element` or
-- | unqualified). Both are scanned: the allowlist's whole point is that every
-- | inline script body comes from `App.Layout.Head` with this repo's nonce, so
-- | a second construction path would be a silent hole.
findScriptsOutsideAllowlist :: Array String -> String -> Aff (Array String)
findScriptsOutsideAllowlist allowlist root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    if any (_ == file) allowlist then pure Nothing
    else do
      content <- readTextFile file
      pure case content of
        Right c ->
          if containsScriptElement c then Just file else Nothing
        Left _ -> Nothing
  pure (mapMaybe identity results)

-- | `Solid.DOM.element` reaches any tag and any attribute name unchecked, so
-- | it is an untyped hole in an otherwise typed tree. It is allowlisted rather
-- | than banned because the typed wrappers have to be built out of it somewhere
-- | (SVG paths, `details`' open state, the head's script emitter). The claim
-- | this backs is a count, not a prohibition: "the untyped surface is these
-- | three modules", which is checkable and stops growing quietly.
findUntypedElementsOutsideAllowlist :: Array String -> String -> Aff (Array String)
findUntypedElementsOutsideAllowlist allowlist root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    if any (_ == file) allowlist then pure Nothing
    else do
      content <- readTextFile file
      pure case content of
        Right c -> if containsUntypedElement c then Just file else Nothing
        Left _ -> Nothing
  pure (mapMaybe identity results)

-- | Matches `element "tag"`, `element "tag" 0`, and `D.element "tag"`, but not
-- | an identifier that merely ends in `element` (`createElement`, a record
-- | field named `element`). The distinguishing byte is the space before the
-- | quote, so require one.
containsUntypedElement :: String -> Boolean
containsUntypedElement c =
  any (\needle -> containsSubstring needle c)
    [ "element \""
    , "element  \""
    ]

containsScriptElement :: String -> Boolean
containsScriptElement c =
  any (\needle -> containsSubstring needle c)
    [ "H.script"
    , "el \"script\""
    , "element \"script\""
    ]

-- | The retired hypermedia transport (ADR-017). Datastar is deleted, so the
-- | check is no longer "only construct these attributes in one module" — it is
-- | "the seam has not come back", which is a different and stronger claim:
-- | any mention at all in `src/` is either a stale call site or a
-- | half-finished revert, and both should fail loudly rather than compile.
-- |
-- | `docs/` and `README.md` are deliberately not scanned: they *should* name
-- | Datastar when explaining why it is gone.
findRetiredTransportInSrc :: String -> Aff (Array String)
findRetiredTransportInSrc root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c -> if containsRetiredTransport c then Just file else Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

findEnvReadsOutsideAllowlist :: Array String -> String -> Aff (Array String)
findEnvReadsOutsideAllowlist allowlist root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    if any (_ == file) allowlist then pure Nothing
    else do
      content <- readTextFile file
      pure case content of
        Right c ->
          if containsSubstring "Node.Process" c || containsSubstring "lookupEnv" c then
            Just file
          else
            Nothing
        Left _ -> Nothing
  pure (mapMaybe identity results)

findExtraFiles :: Array String -> String -> Aff (Array String)
findExtraFiles allowed pattern = do
  files <- liftEffect $ findFilesMatching pattern
  pure (filter (\f -> not (elem f allowed)) files)

findHardcodedTextInFiles :: String -> Array String -> Aff (Array String)
findHardcodedTextInFiles needle files = do
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        let
          lines = Common.split (Pattern "\n") c
          hits = filter (containsSubstring needle) lines
        in
          if length hits > 0 then Just file else Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

findForbiddenImportsInFiles :: Array String -> Array String -> Aff (Array String)
findForbiddenImportsInFiles modules files = do
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        if any (\mod -> containsSubstring ("import " <> mod) c) modules then
          Just file
        else
          Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

-- | Feature View imports must start with an allowlisted prefix (exact or dotted).
findDisallowedImportsInFiles :: Array String -> Array String -> Aff (Array String)
findDisallowedImportsInFiles prefixes files = do
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        if any (not <<< allowedImport prefixes) (importModules c) then
          Just file
        else
          Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

importModules :: String -> Array String
importModules content =
  mapMaybe importModuleName (Common.split (Pattern "\n") content)

importModuleName :: String -> Maybe String
importModuleName line = do
  rest <- CodeUnits.stripPrefix (Pattern "import ") (trim line)
  map (_.head) (uncons (Common.split (Pattern " ") rest))

allowedImport :: Array String -> String -> Boolean
allowedImport prefixes modName =
  any (\p -> modName == p || isJust (CodeUnits.stripPrefix (Pattern (p <> ".")) modName)) prefixes

-- | A Main that reads the POST body must call sameOriginOk (ADR-005).
findMutatingPostMissingOriginGate :: String -> Aff (Array String)
findMutatingPostMissingOriginGate file = do
  content <- readTextFile file
  pure case content of
    Right c ->
      if containsSubstring "req.body" c && not (containsSubstring "sameOriginOk" c) then
        [ file ]
      else
        []
    Left _ -> []

findTextToneViolations :: String -> Array String -> String -> Aff (Array String)
findTextToneViolations pattern allowlist root = do
  files <- liftEffect $ pursFilesUnder root
  results <- for files \file -> do
    if any (_ == file) allowlist then pure Nothing
    else do
      content <- readTextFile file
      pure case content of
        Right c -> if containsSubstring pattern c then Just file else Nothing
        Left _ -> Nothing
  pure (mapMaybe identity results)

-- | Strip PureScript line comments so a needle matches *code*, not prose.
-- |
-- | A policy docstring that explains why a shape was removed must be free to
-- | name that shape. Without this, the scanner punishes the one place a future
-- | reader would learn the cost of bringing it back.
stripLineComments :: String -> String
stripLineComments source =
  joinWith "\n" (map strip (Common.split (Pattern "\n") source))
  where
  strip line =
    case CodeUnits.stripPrefix (Pattern "--") (trim line) of
      Just _ -> ""
      Nothing -> line

findForbiddenInCode :: Array String -> Array String -> Aff (Array String)
findForbiddenInCode patterns files = do
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        if any (\p -> containsSubstring p (stripLineComments c)) patterns then
          Just file
        else
          Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

findForbiddenInFiles :: Array String -> Array String -> Aff (Array String)
findForbiddenInFiles patterns files = do
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        if any (\p -> containsSubstring p c) patterns then
          Just file
        else
          Nothing
      Left _ -> Nothing
  pure (mapMaybe identity results)

-- | Feature views must not assemble a tag name from a sub-expression. The
-- | builder whose call shape this recognises (`el (…)`) is deleted, so the
-- | check now guards the shape rather than the import: reintroducing a
-- | concatenated-tag path in a view is exactly the move that let a script be
-- | built one fragment at a time, and it should fail here instead of in review.
findConcatenatedEl :: Array String -> Aff (Array String)
findConcatenatedEl = findForbiddenInFiles [ "el (" ]

featureOfModule :: String -> Maybe String
featureOfModule modName = do
  rest <- CodeUnits.stripPrefix (Pattern "App.Features.") modName
  map (_.head) (uncons (Common.split (Pattern ".") rest))

featureOfPath :: String -> Maybe String
featureOfPath path = do
  rest <- CodeUnits.stripPrefix (Pattern "src/App/Features/") path
  map (_.head) (uncons (Common.split (Pattern "/") rest))

findCrossFeatureImports :: String -> Aff (Array String)
findCrossFeatureImports featuresRoot = do
  files <- liftEffect $ pursFilesUnder featuresRoot
  offenders <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Left _ -> []
      Right c -> map (\imp -> file <> ": " <> imp) (crossFeatureImports file c)
  pure (concat offenders)
  where
  crossFeatureImports :: String -> String -> Array String
  crossFeatureImports file content =
    case featureOfPath file of
      Nothing -> []
      Just ownFeature ->
        mapMaybe (siblingImport ownFeature) (Common.split (Pattern "\n") content)

  siblingImport :: String -> String -> Maybe String
  siblingImport ownFeature line =
    case CodeUnits.stripPrefix (Pattern "import App.Features.") line of
      Nothing -> Nothing
      Just rest ->
        if featureOfModule ("App.Features." <> rest) == Just ownFeature then Nothing
        else Just line

findFeatureViewsMissingTemplateRender :: String -> Aff (Array String)
findFeatureViewsMissingTemplateRender featuresRoot = do
  files <- liftEffect $ findFilesMatching (featuresRoot <> "/*/View.purs")
  results <- for files \file -> do
    content <- readTextFile file
    pure case content of
      Right c ->
        if containsSubstring "App.Ui.Templates.Render" c then Nothing
        else Just file
      Left _ -> Just file
  pure (mapMaybe identity results)

findFeaturesMissingView :: String -> Aff (Array String)
findFeaturesMissingView featuresRoot = do
  pages <- liftEffect $ findFilesMatching (featuresRoot <> "/*/Page.purs")
  results <- for pages \pagePath -> do
    let viewPath = (fromMaybe pagePath (CodeUnits.stripSuffix (Pattern "Page.purs") pagePath)) <> "View.purs"
    present <- liftEffect $ exists viewPath
    pure if present then Nothing else Just pagePath
  pure (mapMaybe identity results)
