-- | Cross-document View Transitions, behind a flag (prototype).
-- |
-- | ## What this is
-- |
-- | `@view-transition { navigation: auto }` makes the browser cross-fade the
-- | old document into the new one on an ordinary `<a href>` navigation. It
-- | needs no router, no client script, and no interception: the click is still
-- | a real request and the browser still replaces the document. The transition
-- | is a paint-level decoration applied to a navigation that already happened.
-- |
-- | ## Why this and not a client router
-- |
-- | The pre-ADR-017 shell kept `#content` alive across clicks, which is why
-- | navigation felt continuous. Restoring that means restoring a router around
-- | the single rendering tree, which is what ADR-021 removed. View Transitions
-- | buys the continuity (no white flash between documents) without any of the
-- | thing that made the router expensive: history ownership, scroll
-- | restoration, `'unsafe-eval'`, and a second rendering model.
-- |
-- | ## Interaction with the sticky shell
-- |
-- | The header is given its own `view-transition-name` so it is snapshotted as
-- | one group and morphs in place, instead of cross-fading with the body. That
-- | is what makes the shell read as persistent rather than redrawn.
-- |
-- | ## Duration
-- |
-- | 180ms, and none at all under `prefers-reduced-motion: reduce`. Longer than
-- | the prefetch keeps a navigation honest can feel like the site is stalling;
-- | the point is to cover the document commit, not to be noticed.
-- |
-- | ## Flag
-- |
-- | `Chrome.viewTransitions` decides whether this block is emitted at all. Off
-- | leaves no rule, no name and no behaviour in the document — flipping the
-- | flag is a real revert, not a comment-out. That boolean comes from
-- | `VIEW_TRANSITIONS` (`App.Config`), independently of `POHJOLA_DEV`, so a
-- | production deployment can turn it on without a code change.
module App.Layout.ViewTransition
  ( viewTransitionHead
  , viewTransitionCss
  ) where

import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

-- | The full ruleset. Kept as one constant so the exact bytes shipped are
-- | reviewable in one place, the same reason `Prefetch.speculationRulesBody`
-- | is a literal.
viewTransitionCss :: String
viewTransitionCss =
  """
@view-transition { navigation: auto; }
:root { view-transition-name: root; }
[data-site-shell] { view-transition-name: site-shell; }
::view-transition-group(root) { animation-duration: 180ms; }
::view-transition-old(root),
::view-transition-new(root) { animation-duration: 180ms; }
::view-transition-group(site-shell) { animation-duration: 180ms; }
@media (prefers-reduced-motion: reduce) {
  @view-transition { navigation: none; }
}
"""

-- | The head entries for this flag: one `<style>` when on, nothing when off.
-- |
-- | A `<style>` rather than a rule in `css/input.css`, because the compiled
-- | sheet is emitted unconditionally and a flag that only reorders bytes is not
-- | a flag. `H.style` is already how the main sheet is inlined, so this needs
-- | no nonce and no new CSP surface.
viewTransitionHead :: Boolean -> Array JSX
viewTransitionHead enabled =
  if enabled then
    [ H.style {} [ text viewTransitionCss ] ]
  else
    []
