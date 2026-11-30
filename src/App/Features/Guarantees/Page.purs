-- | Guarantees page — entry point (ADR-017).
-- |
-- | The page body for this route and nothing else: the document chrome is
-- | `App.Layout.Page`'s, so this returns the content the shell wraps. `App.Page`
-- | is the only caller, and it matches the route once for the server tree and
-- | the browser tree alike.
-- |
-- | `Aff (Either AppError Html)` is deliberate while this route is static: the
-- | signature is the shape every data-backed feature has, so `App.Page` keeps
-- | one arm per route and a feature that starts fetching does not change the
-- | dispatch's type. The `Left` case is the fetch failing; a static route has
-- | nothing to fail at, so it resolves immediately.
module App.Features.Guarantees.Page (render) where

import Prelude

import App.Error (AppError)
import App.Features.Guarantees.View (renderGuarantees)
import App.Html (Html)
import Data.Either (Either(..))
import Data.I18n (Lang)
import Effect.Aff (Aff)

render :: Lang -> Aff (Either AppError Html)
render lang = pure (Right (renderGuarantees lang))
