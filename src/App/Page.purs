-- | The route → view dispatch, shared by the server and the browser (ADR-017).
-- |
-- | Both renderers need the *same* answer for a route: the server renders it
-- | into the document, and the browser hydrates the tree the server produced. If
-- | each had its own `case route of`, a route wired into one and not the other
-- | would hydrate against a different tree — the failure mode
-- | `App.Browser.Entry` documents (keys resolving to the wrong node, handlers
-- | landing on a `picture`).
-- |
-- | So the dispatch is one module, matched once per route, imported by both.
-- | `App.Main` cannot be that module: it imports Bun FFI and a server, which has
-- | no business in the browser bundle, and this module has to run in both.
-- |
-- | ## Why this is not in a feature
-- |
-- | A feature may not import a sibling (Policy.Contract), and a route's view
-- | belongs to the feature that owns the route. The dispatch therefore lives
-- | above them, and every arm names one owner. Adding a `Route` constructor
-- | without adding an arm here is a compile error, which is what keeps a
-- | generated feature from shipping unreachable.
-- |
-- | ## Two matches, on purpose
-- |
-- | `renderRoute` is pure: it is the tree the browser hydrates, so it cannot
-- | fetch. `pageRenderer` is the effectful half the server calls, and it is the
-- | one place a data-backed route may fetch. A static route's arm resolves
-- | immediately (`pure <<< Right`), so the two answer with the same tree and
-- | hydration stays byte-identical to the response body.
module App.Page
  ( RenderCtx
  , pageRenderer
  , renderRoute
  ) where

import App.Config (Config)
import App.Error (AppError)
import App.Features.About.Page as AboutPage
import App.Features.About.View as AboutView
import App.Features.Docs.Page as DocsPage
import App.Features.Docs.View as DocsView
import App.Features.Guarantees.Page as GuaranteesPage
import App.Features.Guarantees.View as GuaranteesView
import App.Features.Home.Page as HomePage
import App.Features.Home.View as HomeView
import App.Form (FormStatus)
import App.Html (Html)
import Data.Either (Either)
import Data.I18n (Lang)
import Data.Maybe (Maybe)
import Data.Route (Route(..))
import Effect.Aff (Aff)

-- | The page body for a route, with no effects. Total over `Route`, because
-- | the browser must be able to render any route the server serves.
renderRoute :: Route -> Lang -> Html
renderRoute route lang = case route of
  Home -> HomeView.renderHome lang
  About -> AboutView.renderAbout lang
  Guarantees -> GuaranteesView.renderGuarantees lang
  Docs -> DocsView.renderDocs lang

-- | The shared per-request seam between the server and the environment.
-- |
-- | This is not a bare `Maybe FormStatus`: the banner is the *shell's*
-- | concern, not a page's, and `App.Main` already has the value in hand when it
-- | builds the document. Naming it as a record means the next request-scoped
-- | concern (a preview flag, a session per ADR-002) is a field rather than a
-- | second positional argument at every call site.
type RenderCtx =
  { status :: Maybe FormStatus
  }

-- | The effectful half: fetch what the feature needs, or hand back the pure
-- | tree. Static routes resolve immediately; a data-backed feature returns
-- | `Left` for a fetch it could not complete.
-- |
-- | `_ctx` is read by no arm today, and `_cfg` is unused while every route is
-- | static — both are named so `make new-feature TYPE=data --wire` still finds
-- | this line and promotes `_cfg` to `cfg` the moment a route needs config.
pageRenderer :: Config -> RenderCtx -> Route -> Lang -> Aff (Either AppError Html)
pageRenderer _cfg _ctx route lang = case route of
  Home -> HomePage.render lang
  About -> AboutPage.render lang
  Guarantees -> GuaranteesPage.render lang
  Docs -> DocsPage.render lang
