-- | The browser entry point (ADR-017).
-- |
-- | It does one thing: hydrate the shell the server rendered. There is no
-- | router here — every link is a real anchor with a real `href`, so
-- | navigation is the browser's job, and `Solid.Router`'s path grammar (a
-- | second one beside `Data.Route`) never enters the tree.
-- |
-- | The route comes from `location.pathname` through `Data.Route.parseRoute`,
-- | the *same* total function the server uses, so the two sides cannot
-- | disagree about what a URL means. An unknown path hydrates nothing, which
-- | is visible immediately instead of being a silent client-side fallback.
-- |
-- | The hydration root is `<body>`, and the shell is its only child.
-- |
-- | That is a requirement, not a convenience: Solid hydrates a *container's
-- | children*, not the container. Passing `#content` would make the client
-- | compare the shell against `#content`'s own children (the drawer toggle
-- | first), so the shell div would be re-created inside itself and the server's
-- | nodes — with their `_hk` keys — would never be adopted. Measured: identical
-- | markup, zero `$$click` handlers on the pager.
-- |
-- | Which is why the client script is a `defer` in the `<head>`: a `<script>`
-- | in the body would be one more child than the tree describes.
module App.Browser.Entry
  ( main
  ) where

import Prelude

import App.Html (toJSX)

import App.Browser.BodyFace as BodyFace
import App.Browser.PlateInvoker as PlateInvoker
import App.Form (FormStatus(..), parseFormStatus, statusText)
import App.Page as Page
import App.Layout.Shell (siteShell)
import Data.Array (filter)
import Data.Either (Either(..))
import Data.I18n (Lang)
import Data.Map as Map
import Data.Tuple (Tuple(..))
import Data.Maybe (Maybe(..))

import Data.Route (parseRoute)
import Data.String (Pattern(..), joinWith, split)
import Data.String.Common (null)
import Effect (Effect)
import Effect.Console as Console
import Effect.Exception (message)
import Solid.Component as Component
import Solid.Web as Web
import Web.HTML.Location (pathname, search)
import Web.HTML (window)
import Web.HTML.Window as Window

main :: Effect Unit
main = do
  -- Document-scoped, not navigation-scoped: installs after `load` and is
  -- idempotent. Runs whether or not a route matched, because it is a property
  -- of the page rather than of the hydrated tree.
  BodyFace.install
  PlateInvoker.install
  segments <- locationSegments
  case parseRoute segments of
    Nothing -> Console.error ("client: no route for /" <> joinWith "/" segments)
    Just { lang, route } -> do
      root <- Web.requireBody
      banner <- currentBanner lang
      case root of
        Left err -> Console.error ("client: " <> message err)
        Right container -> do
          result <- Web.hydrate
            ( Component.element siteShell
                { lang, route, status: banner, content: toJSX (Page.renderRoute route lang) }
            )
            container
          case result of
            Left err -> Console.error ("hydration failed: " <> message err)
            Right _ -> Console.info "hydration-ok"

-- | The banner the server rendered, re-derived from the URL so both sides agree.
-- |
-- | Hydration compares the client's tree against the server's; a hardcoded
-- | `Nothing` here only worked while the server also always passed `Nothing`.
-- | Reading the same query parameter through the same parser is what keeps the
-- | two sides equal once the server can actually render a banner.
currentBanner :: Lang -> Effect (Maybe { kind :: String, text :: String })
currentBanner lang = do
  win <- window
  loc <- Window.location win
  searchStr <- search loc
  pure $ map (bannerFor lang) (statusFromSearch searchStr)

statusFromSearch :: String -> Maybe FormStatus
statusFromSearch search =
  Map.lookup "status" (queryPairs search) >>= parseFormStatus

-- | `?a=1&b=2` → a map. Small and local: the browser needs only this one key,
-- | and a full URL-parsing dependency for one parameter would be the tail
-- | wagging the dog.
queryPairs :: String -> Map.Map String String
queryPairs search = Map.fromFoldable do
  pair <- filter (not <<< null) (split (Pattern "&") (dropQuestion search))
  case split (Pattern "=") pair of
    [ k, v ] -> [ Tuple k v ]
    [ k ] -> [ Tuple k "" ]
    _ -> []
  where
  dropQuestion s = case s of
    "" -> ""
    _ -> case split (Pattern "?") s of
      [ _, rest ] -> rest
      _ -> s

bannerFor :: Lang -> FormStatus -> { kind :: String, text :: String }
bannerFor lang status =
  { kind: case status of
      FormError -> "error"
      _ -> "success"
  , text: statusText lang status
  }

locationSegments :: Effect (Array String)
locationSegments = do
  win <- window
  loc <- Window.location win
  path <- pathname loc
  pure (filter (not <<< null) (split (Pattern "/") path))
