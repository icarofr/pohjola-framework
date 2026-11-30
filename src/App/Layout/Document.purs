-- | The document shell, rendered by `purs-solid` (ADR-017).
-- |
-- | One `<head>`, one `<body>`, one hydration root.
-- |
-- | ## Why the body content is a separate render root
-- |
-- | Solid allocates hydration keys (`_hk`) from a per-owner counter. Two
-- | renders agree only if they allocate the **same ids in the same order from
-- | the same root**, so the string the server sends and the tree the client
-- | hydrates must be the same subtree, rooted at the same place.
-- |
-- | Rendering `<html><head>…</head><body>…</body></html>` in one pass does not
-- | satisfy that: `<html>`, `<head>` and `<body>` each consume a root id, so
-- | `#content` starts at id 3 on the server and at 0 on the client. Measured
-- | symptom: every key resolved — no mismatch error — but to the *wrong* node;
-- | click handlers landed on a paragraph, a `picture`, the eighth slide, and
-- | nowhere near the pager.
-- |
-- | So the server renders the shell as its own root and splices it into a
-- | documented skeleton, and the client hydrates `<body>` with that same shell.
-- | Both roots are `""`, both allocate `0, 1, 2…` over the same tree, and the
-- | nodes are adopted rather than re-created.
-- |
-- | The head is rendered in a third pass that is marked `noHydration`: it is
-- | per-request data (nonce, canonical URL, the inlined sheet) the client never
-- | renders, and keeping it out of the body's counter is what makes the body
-- | ids line up.
-- |
-- | ## What is a string here, and why
-- |
-- | The doctype, `<html lang>`, `<body class>` and the closing tags are the
-- | skeleton: fixed structure with no substitution except values this module
-- | owns. Everything inside them is `JSX`. No user-controlled data reaches this
-- | module — it takes strings that `App.Layout.Seo` derives from `Lang` and
-- | `Route` — and the two values it does interpolate are escaped anyway.
module App.Layout.Document
  ( DocumentOptions
  , documentHtml
  , langAttribute
  ) where

import Prelude

import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Data.String (Pattern(..), Replacement(..), drop, indexOf, replace, take)
import Effect (Effect)
import Effect.Exception (Error, message)
import Solid.Control (noHydration)
import Solid.DOM.HTML as H
import Solid.JSX (JSX)
import Solid.Web.SSR (hydrationScript, renderToString)

-- | Everything the document needs, already resolved by the caller. No `Lang`,
-- | `Route` or `Config` reaches this module: it takes strings, so route-aware
-- | logic stays in one place and this stays renderable by any entry point
-- | (server, static export, test).
type DocumentOptions =
  { lang :: String
  , nonce :: String
  , head :: Array JSX
  , bodyClass :: String
  , content :: JSX
  , scripts :: Array JSX
  }

-- | Server-render the complete document: doctype, `<html>`, head, body with the
-- | shell inside it, and the hydration bootstrap.
-- |
-- | `Either` so a render failure is a value the caller must handle, never a
-- | silent empty page.
documentHtml :: DocumentOptions -> Effect (Either String String)
documentHtml options = do
  headMarkup <- renderToString (noHydration (H.head {} (options.head <> options.scripts)))
  bodyMarkup <- renderToString options.content
  boot <- hydrationScript
  pure do
    headHtml <- first headMarkup
    bodyHtml <- first bodyMarkup
    script <- first boot
    pure
      ( doctype
          <> "<html lang=\""
          <> escapeAttribute options.lang
          <> "\">"
          <> insertBootstrap (nonceScript options.nonce script) headHtml
          <> "<body class=\""
          <> escapeAttribute options.bodyClass
          <> "\">"
          <> bodyHtml
          <> "</body></html>"
      )

-- | `renderToString` fails with the same `Either String` shape this module
-- | returns, so the three failures compose in one `Either` chain.
first :: forall a. Either Error a -> Either String a
first = case _ of
  Left err -> Left (message err)
  Right value -> Right value

-- | The `<html lang>` value. A token from `Data.I18n`, escaped anyway: the
-- | skeleton is concatenated, so a stray quote would end the attribute rather
-- | than the page.
langAttribute :: String -> String
langAttribute = escapeAttribute

escapeAttribute :: String -> String
escapeAttribute =
  replace (Pattern "&") (Replacement "&amp;")
    <<< replace (Pattern "\"") (Replacement "&quot;")
    <<< replace (Pattern "<") (Replacement "&lt;")

doctype :: String
doctype = "<!doctype html>"

-- | Nonce the bootstrap, so a CSP that allows only `nonce-…` scripts still
-- | hydrates.
-- |
-- | `hydrationScript` emits a bare `<script>` constant. Rewriting its opening
-- | tag is an edit on a string this module just produced, not surgery on
-- | rendered content — the alternative is a second, hand-maintained copy of the
-- | bootstrap, which is exactly the drift the nonce is meant to prevent.
-- |
-- | A nonce that is not a valid attribute value would break the tag instead of
-- | the policy, so it is rejected rather than escaped.
nonceScript :: String -> String -> String
nonceScript nonce script =
  if nonceOk nonce then
    replace (Pattern "<script>") (Replacement ("<script nonce=\"" <> nonce <> "\">")) script
  else
    script
  where
  nonceOk value =
    value /= ""
      && indexOf (Pattern "\"") value == Nothing
      && indexOf (Pattern "'") value == Nothing
      && indexOf (Pattern "<") value == Nothing
      && indexOf (Pattern ">") value == Nothing

-- | Put the bootstrap just before `</head>`.
-- |
-- | It cannot go in the body: the client hydrates `<body>` with exactly one
-- | child (the shell), so a `<script>` there would be a child the client tree
-- | never renders.
insertBootstrap :: String -> String -> String
insertBootstrap script headMarkup =
  case indexOf (Pattern "</head>") headMarkup of
    Nothing -> script <> headMarkup
    Just at -> (take at headMarkup <> script) <> drop at headMarkup
