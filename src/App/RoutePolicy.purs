-- | How the router serves each route — caching, streaming, and the stream
-- | wiring — expressed as data rather than as control flow.
-- |
-- | Before this module, per-route serving policy lived as nested `case`/`if`
-- | branches in `App.Main.handleRoute`: PostList streamed, PostDetail cached
-- | under a hand-built key, everything else fell through to a static-cache
-- | branch guarded by `isStatic && not hasStatus`. None of that was
-- | compiler-checked, because branching on cache and stream policy is not the
-- | same thing as pattern-matching a sum type — adding a route could silently
-- | inherit whatever the fallthrough happened to do.
-- |
-- | Now `policyFor` is total over `Route`. Adding a route constructor breaks
-- | the build here until its serving policy is declared, and `App.Main` reads
-- | as one interpreter over four cases instead of a growing dispatch tree.
-- |
-- | This module may import feature `Page` modules — it is not itself under
-- | `App/Features/`, so the cross-feature import ban (ContractSpec) does not
-- | apply. Feature modules must still never import each other.
module App.RoutePolicy
  ( RoutePolicy(..)
  , StreamSpec
  , policyFor
  , cacheKeyFor
  ) where

import Prelude

import App.Cache (defaultTtlMs)
import App.Config (Config)
import App.FetchBun (FetchResult)
import App.Features.Posts.Page as Posts
import App.ServerBun (StreamContent)
import Data.I18n (Lang, langTag)
import Data.Route (Route(..))

-- | Everything the router needs to stream a route: where the upstream data
-- | comes from, and the pure renderer that turns the fetch result into the
-- | content chunk. Carrying the wiring in the policy keeps the interpreter
-- | generic — without it, `streamPage` would have to re-match on `Route` and
-- | would need a catch-all branch for routes with no stream wiring, which is
-- | precisely the silent-fallthrough this module exists to remove.
type StreamSpec =
  { url :: Config -> String
  , content :: Lang -> FetchResult -> StreamContent
  }

-- | The serving policy for a route.
-- |
-- | - `StaticCached` — pure page, cached per (route, lang) for the process
-- |   lifetime. Bypassed when a form-status banner must render.
-- | - `DynamicCached ttl` — data-backed page, cached under `cacheKeyFor` with
-- |   a TTL in milliseconds.
-- | - `Streamed spec` — shell first, content when upstream data resolves.
-- |   Commits a 200 at shell time, so it cannot be used by a route that needs
-- |   to answer 404 (see `PostDetail`).
-- | - `Uncached` — rendered fresh on every request.
data RoutePolicy
  = StaticCached
  | DynamicCached Number
  | Streamed StreamSpec
  | Uncached

-- | Serving policy per route. Exhaustive — a new route constructor cannot
-- | reach production without an explicit caching/streaming decision.
policyFor :: Route -> RoutePolicy
policyFor = case _ of
  Home -> StaticCached
  About -> StaticCached
  Contact -> StaticCached
  Legal -> StaticCached
  -- Streams: the shell (nav, CSS) reaches the browser before the upstream
  -- posts fetch resolves. Safe here because the list page has no 404 path —
  -- an upstream failure renders an in-page error at 200 by design.
  PostList -> Streamed { url: Posts.streamListUrl, content: Posts.renderListContent }
  -- Cannot stream: a missing post must answer 404, and streaming commits the
  -- status at shell time, before the fetch result is known.
  PostDetail _ -> DynamicCached defaultTtlMs

-- | Dynamic-cache key for a (lang, route) pair.
-- |
-- | Derived from the `Show Route` instance rather than hand-built per feature.
-- | The previous inline `"post:" <> show id <> ":" <> show lang` was correct but
-- | unenforced: a second dynamic route could pick a colliding prefix and silently
-- | serve one route's HTML for another. `Show Route` is injective over the sum
-- | type, so distinct routes cannot collide here.
cacheKeyFor :: Lang -> Route -> String
cacheKeyFor lang route = show route <> ":" <> langTag lang
