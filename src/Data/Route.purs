-- | Route sum type with bidirectional routing via routing-duplex.
-- |
-- | One codec per language. `print` and `parse` both derive from the same
-- | codec — no duplicated path knowledge. Adding a constructor to `Route`
-- | but forgetting it in either codec = compile error (GRouteDuplex enforces
-- | the record row matches the Generic rep).
-- |
-- | This is the idiomatic PS solution to bidirectional routing, replacing
-- | hand-rolled parseRoute/routePath pairs where the parser's catch-all
-- | silently swallows forgotten routes.
-- |
-- | Rebuilt from zero for the clean-sheet rebuild (see
-- | .scratch/clean-sheet-homepage/, ticket 02): `Home` is the first route
-- | back after ticket 01's purge. `routing-duplex`'s `GRouteDuplex` class has
-- | no instance for a zero-constructor Generic rep, so this file — and
-- | `App.Main`/`Data.I18n`/`App.Layout.Head`/`App.Layout.Shell`, which all
-- | anchor their auto-wiring regexes on an existing route entry —
-- | had to be hand-wired for `Home` specifically; `make new-feature --wire`
-- | could not bootstrap the very first route from a genuinely empty file
-- | (confirmed by running it directly, not assumed). It wires the next
-- | routes (About, Guarantees, Docs) normally, now that a real entry exists
-- | to append after — also confirmed directly, after fixing two real bugs
-- | the empty-to-one transition surfaced in scripts/auto-scaffold.js: the
-- | `data Route` regex assumed a fixed multi-line shape (purs-tidy collapses
-- | a single constructor to `data Route = Home`), and the chrome wiring
-- | (now `App.Layout.Shell`) anchored on `copyright` as if it were always the
-- | last `Labels` field, which it never was.
module Data.Route where

import Prelude hiding ((/))

import Data.Array (concatMap, cons, filter, head)
import Data.Bounded.Generic (genericBottom, genericTop)
import Data.Either (Either(..))
import Data.Enum (class BoundedEnum, class Enum, succ)
import Data.Enum.Generic
  ( genericCardinality
  , genericFromEnum
  , genericPred
  , genericSucc
  , genericToEnum
  )
import Data.Generic.Rep (class Generic)
import Data.I18n (Lang(..), dict, parseLang)
import Data.I18n as I18n
import Data.Map (Map)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.String.Common (joinWith)
import Data.Tuple (Tuple(..))
import Routing.Duplex (RouteDuplex', parse, prefix, print, root)
import Routing.Duplex.Generic as G
import Routing.Duplex.Generic.Syntax ((/))

-- ============================================================================
-- Route sum type
-- ============================================================================

data Route
  = Home
  | About
  | Guarantees
  | Docs

derive instance genericRoute :: Generic Route _
derive instance eqRoute :: Eq Route
derive instance ordRoute :: Ord Route

-- | Total enumeration derived from the sum's `Generic` representation, so a new
-- | constructor cannot be left out of `allRoutes` by hand. This is the
-- | enforcement point the rest of the module reads from.
instance boundedRoute :: Bounded Route where
  top = genericTop
  bottom = genericBottom

instance enumRoute :: Enum Route where
  pred = genericPred
  succ = genericSucc

instance boundedEnumRoute :: BoundedEnum Route where
  cardinality = genericCardinality
  toEnum = genericToEnum
  fromEnum = genericFromEnum

instance showRoute :: Show Route where
  show = case _ of
    Home -> "Home"

    About -> "About"

    Guarantees -> "Guarantees"

    Docs -> "Docs"

-- ============================================================================
-- Bidirectional codec — one per language
-- ============================================================================

-- | Route codec for a given language. Print and parse derive from this.
-- | Adding a route constructor but forgetting it here = compile error.
routeCodec :: Lang -> RouteDuplex' Route
routeCodec En = root $ prefix "en" $ G.sum
  { "Home": G.noArgs
  , "About": "about" / G.noArgs
  , "Guarantees": "guarantees" / G.noArgs
  , "Docs": "docs" / G.noArgs
  }
routeCodec Fr = root $ prefix "fr" $ G.sum
  { "Home": G.noArgs
  , "About": "about" / G.noArgs
  , "Guarantees": "guarantees" / G.noArgs
  , "Docs": "docs" / G.noArgs
  }
routeCodec Pt = root $ prefix "pt" $ G.sum
  { "Home": G.noArgs
  , "About": "about" / G.noArgs
  , "Guarantees": "guarantees" / G.noArgs
  , "Docs": "docs" / G.noArgs
  }

-- ============================================================================
-- URL generation (derived from codec)
-- ============================================================================

-- | Full URL path: /en/about, /fr/about (the slug is unified across
-- | languages; only the page's own copy is translated)
routeUrl :: Lang -> Route -> String
routeUrl lang = print (routeCodec lang)

-- | Per-route facts that used to be independent exhaustive dispatches
-- | scattered across this module and App.Main — static-vs-dynamic caching.
-- | Two call sites once re-decided the static/dynamic split with their own
-- | 6-armed `case route of`; a route landing in the wrong branch of one but
-- | not the other compiled cleanly and silently misrouted caching. Deriving
-- | `isStaticRoute`/`staticRoutes` and both call sites from this one table
-- | closes that: there is now exactly one place to get it wrong.
-- |
-- | It used to also carry a `prefetch :: Array Route` field, rendered as
-- | `<link rel="prefetch">` at page load regardless of whether the visitor
-- | ever used the link. It was removed when hover prefetch arrived, because
-- | the two mechanisms fetched the same destination in two different,
-- | cache-incompatible shapes. Prefetch is now one head-level concern
-- | (`App.Layout.Prefetch`, ADR-021) and route facts carry none of it.
-- |
-- | Anything that still says "fragment" is describing history: since ADR-017
-- | there is no fragment path, and no route has a second HTML rendering.
type RouteMeta =
  { isStatic :: Boolean
  , inSitemap :: Boolean
  }

-- | Everything a route declares about itself, in one total match.
-- |
-- | The per-route facts used to live in four independent `case` expressions
-- | across three modules (`routeMeta` here, `routeTitle` here,
-- | `App.Layout.Head.seoDescription`, `Head.renderJsonLd`). Each was forced to
-- | be total but nothing forced them to *agree*, so a new constructor could be
-- | described correctly in one place and wrongly in another with a clean build.
-- | This record is the single declaration; the readers below are projections of
-- | it.
-- |
-- | It stays a `case` over `Route` rather than a data table, so ADR-013's
-- | compiler-first rule still holds: adding a constructor fails this match
-- | until every field is supplied.
type RouteFacts =
  { isStatic :: Boolean
  , inSitemap :: Boolean
  , title :: Lang -> String
  , description :: Lang -> String
  }

routeFacts :: Route -> RouteFacts
routeFacts = case _ of
  Home ->
    { isStatic: true
    , inSitemap: true
    , title: \lang -> (dict lang).common.siteTitle
    , description: \lang -> (dict lang).seo.homeDescription
    }
  About ->
    { isStatic: true
    , inSitemap: true
    , title: \lang -> (dict lang).nav.about <> " - " <> (dict lang).common.siteTitle
    , description: \lang -> (dict lang).seo.aboutDescription
    }
  Guarantees ->
    { isStatic: true
    , inSitemap: true
    , title: \lang -> (dict lang).nav.guarantees <> " - " <> (dict lang).common.siteTitle
    , description: \lang -> (dict lang).seo.guaranteesDescription
    }
  Docs ->
    { isStatic: true
    , inSitemap: true
    , title: \lang -> (dict lang).nav.docs <> " - " <> (dict lang).common.siteTitle
    , description: \lang -> (dict lang).seo.docsDescription
    }

-- | The caching/sitemap half, projected from `routeFacts`.
routeMeta :: Route -> RouteMeta
routeMeta r =
  let
    facts = routeFacts r
  in
    { isStatic: facts.isStatic, inSitemap: facts.inSitemap }

canonicalRoute :: Route -> Route
canonicalRoute Home = Home
canonicalRoute About = About
canonicalRoute Guarantees = Guarantees
canonicalRoute Docs = Docs

-- | True for routes served by the static cache/render path
-- | (`App.Main.cachedStaticPage`/`cachedInner`); false for data-backed routes.
isStaticRoute :: Route -> Boolean
isStaticRoute = _.isStatic <<< routeMeta

-- | True for routes that belong in `allRoutes`/the sitemap.
isInSitemap :: Route -> Boolean
isInSitemap = _.inSitemap <<< routeMeta

-- ============================================================================
-- Parsing (derived from codec)
-- ============================================================================

-- | Parse path segments into (Lang, Route).
-- | Returns Nothing if the path doesn't match any route.
parseRoute :: Array String -> Maybe { lang :: Lang, route :: Route }
parseRoute segments =
  let
    fullPath = "/" <> joinWith "/" segments
  in
    case Map.lookup fullPath routeTable of
      Just res -> Just res
      Nothing -> do
        tag <- head segments
        lang <- parseLang tag
        case parse (routeCodec lang) fullPath of
          Right route -> Just { lang, route }
          Left _ -> Nothing

routeTable :: Map String { lang :: Lang, route :: Route }
routeTable = Map.fromFoldable
  (concatMap (\l -> map (\r -> Tuple (routeUrl l r) { lang: l, route: r }) allRoutes) allLangs)

-- ============================================================================
-- Enumerations
-- ============================================================================

-- | Every route, derived from `BoundedEnum Route` rather than written out.
-- |
-- | The previous hand-written list was not a total match, so a constructor
-- | wired into `routeCodec` and `renderRoute` — both compiler-enforced — could
-- | still be missing here, leaving the route reachable by URL while absent from
-- | the sitemap and the static export. Deriving it closes that gap at the type
-- | level: adding a constructor changes the cardinality, and this list grows.
allRoutes :: Array Route
allRoutes = go bottom
  where
  go r = case succ r of
    Just next -> cons r (go next)
    Nothing -> [ r ]

-- | Derived from `routeMeta`, not hand-listed — see `RouteMeta` above.
staticRoutes :: Array Route
staticRoutes = filter isStaticRoute allRoutes

-- | Re-export of Data.I18n.allLangs (single source of truth).
allLangs :: Array Lang
allLangs = I18n.allLangs

-- | Page title for a route + language (for the `<title>` tag).
-- |
-- | A projection of `routeFacts`, not a second `case`: this used to be the one
-- | place that knew a title, and `App.Layout.Head` had its own copy.
routeTitle :: Lang -> Route -> String
routeTitle lang route = (routeFacts route).title lang
