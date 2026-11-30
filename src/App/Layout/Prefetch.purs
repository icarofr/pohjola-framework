-- | One prefetch mechanism, expressed once (ADR-021).
-- |
-- | ## What this is
-- |
-- | A single nonced `<script type="speculationrules">` in the head. It tells the
-- | browser *when* to start a document request for a link the visitor is about
-- | to click, so the click finds the response already on its way. Navigation
-- | itself is untouched: it is still a plain `<a href>`, still a real request,
-- | still the browser replacing the document.
-- |
-- | ## Why not `link[rel=prefetch]`
-- |
-- | A `rel=prefetch` hint has no trigger — it fires the moment the head parses.
-- | On this site every page links to every other page in the nav, so that is a
-- | fetch of every route on load, for a visitor who may click none of them.
-- | Speculation Rules carry `eagerness`, which is exactly the trigger that was
-- | missing: `"moderate"` means "on hover or pointerdown", i.e. intent.
-- |
-- | ## Why the rules are not enumerated
-- |
-- | The obvious generation is one rule per `allRoutes × allLangs` URL. Two
-- | reasons not to:
-- |
-- | 1. It is O(routes × languages) of JSON in *every* head, growing with the
-- |    site, for links that may not be on the page.
-- | 2. `allRoutes` is the sitemap's list, not the page's. Cross-document
-- |    prefetch of a page the visitor is looking at is pure waste.
-- |
-- | So the rule is a **pattern**, scoped to same-origin documents. `where` can
-- | be extended with `href_matches` later if a route ever needs excluding; it
-- | is one string, not a table, and the pattern is a compile-time constant.
-- |
-- | ## `document` and not `prerender`
-- |
-- | Prerendering would run the page's script in a hidden tab. This app hydrates
-- | `<body>` from `client.js`; prerendering it is a second hydration, a second
-- | set of signals, and a visible cost for a site whose pages are cheap to
-- | render. `prefetch` fetches and caches the response without executing it,
-- | which is the whole benefit with none of the second-runtime risk.
-- |
-- | ## CSP
-- |
-- | The script needs the per-request nonce. Without it the browser refuses the
-- | inline block outright (measured: "Applying inline speculation rules
-- | violates ... 'script-src 'nonce-…' 'self''"), and the whole mechanism
-- | silently disappears. `inlineScript` is the one escaped-text path in the
-- | view layer, and `App.Main` already threads the nonce for the theme script.
module App.Layout.Prefetch
  ( speculationRulesScript
  , speculationRulesBody
  ) where

import App.Layout.Head (inlineScriptOfType)
import Solid.JSX (JSX)

-- | The rules, as JSON. Kept as a constant string rather than built from a
-- | record so the exact bytes the browser parses are reviewable in one place,
-- | and so a test can assert against the shipped text.
-- |
-- | `"moderate"` is the eager threshold: hover or pointer down. `"eager"` would
-- | fetch on mere visibility, which for a nav that is always visible is the
-- | same as `rel=prefetch`; `"conservative"` only fires on pointer down, which
-- | leaves most of the latency in place.
speculationRulesBody :: String
speculationRulesBody =
  """{"prefetch":[{"source":"document","where":{"href_matches":"/*"},"eagerness":"moderate"}]}"""

-- | The nonced `<script type="speculationrules">` for the document head.
speculationRulesScript :: String -> JSX
speculationRulesScript nonce = inlineScriptOfType "speculationrules" nonce speculationRulesBody
