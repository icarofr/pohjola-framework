-- | Shared SSE patch wire protocol: the exact framing both the server (to
-- | construct a patch event, `frameSsePatch`) and the browser-compiled
-- | shell-router (to parse one back out of a popstate re-fetch,
-- | `parseNavResponse`) must agree on. One PureScript source, compiled
-- | twice — once into the server bundle via `App.Server`, once into a small
-- | browser bundle inlined by `App.Layout.Scripts` (see
-- | `scripts/embed-client-protocol.js`) — so a changed framing format is a
-- | compile error on both sides instead of a runtime mismatch only a browser
-- | round-trip would catch. See
-- | `.scratch/export-static-cache-spa/issues/01-restore-content-type-seam.md`
-- | for the bug class this closes: before this module existed, the marker
-- | string lived as two independent hand-typed literals (`App.Server` and
-- | the hand-written `dsShellRouterScript`), with nothing to stop them from
-- | drifting apart.
-- |
-- | `parseNavResponse` returns a plain record of `Boolean`/`String` fields,
-- | not a closed sum type — deliberately, so the value crossing into the
-- | hand-written orchestration JS around it has the same guaranteed,
-- | tag-free JS representation this codebase already trusts at every other
-- | FFI boundary (a PureScript record compiles straight to a plain object;
-- | a custom constructor's JS shape is an implementation detail this module
-- | has no need to lean on).
module App.Datastar.Protocol
  ( ParsedNav
  , frameSsePatch
  , parseNavResponse
  , ssePatchEventName
  , ssePatchMarker
  ) where

import Prelude

import Data.Maybe (Maybe(..), isJust)
import Data.String.CodeUnits (drop, indexOf, length, take)
import Data.String.Pattern (Pattern(..))

-- | The SSE event name Datastar's client matches on.
ssePatchEventName :: String
ssePatchEventName = "datastar-patch-elements"

-- | The `data:` line prefix immediately preceding the patched HTML.
ssePatchMarker :: String
ssePatchMarker = "data: elements "

-- | Build the full SSE event body the live server streams for a patch.
-- | Format (data-star.dev/docs.md):
-- |   event: datastar-patch-elements
-- |   data: elements <div id="hal">Content</div>
-- |   <blank line>
frameSsePatch :: String -> String
frameSsePatch fragmentHtmlString =
  "event: " <> ssePatchEventName <> "\n" <> ssePatchMarker <> fragmentHtmlString <> "\n\n"

-- | `ok`: whether the body could be decoded as this protocol expects at all
-- | — `false` means a real protocol violation (claimed SSE framing but no
-- | marker found, or an empty body), not a shape the caller should treat as
-- | a silent no-op.
-- | `isPatch`: `true` when `html` is a `#content` fragment to splice in
-- | (live server); `false` when `html` is a whole prerendered document
-- | (static export — see `App.Cli.ExportStatic`) to hand to `DOMParser`.
type ParsedNav = { html :: String, isPatch :: Boolean, ok :: Boolean }

noParse :: ParsedNav
noParse = { html: "", isPatch: false, ok: false }

-- | Pure decode of a popstate re-fetch response: given its Content-Type and
-- | body text, decide which shape it is and extract the HTML.
-- |
-- | Branches on Content-Type, not a body substring search: the exported
-- | shell-router script's own source text contains the literal
-- | `ssePatchMarker` string (it is quoted right here, and gets inlined into
-- | every exported page), so a static export's `text/html` document can
-- | contain a coincidental match deep inside its own inlined `<script>` tag.
-- | Content-Type is the one signal the page's own markup cannot spoof.
parseNavResponse :: { contentType :: String, body :: String } -> ParsedNav
parseNavResponse { contentType, body }
  | body == "" = noParse
  | isJust (indexOf (Pattern "event-stream") contentType) =
      case indexOf (Pattern ssePatchMarker) body of
        Nothing -> noParse
        Just i ->
          let
            after = drop (i + length ssePatchMarker) body
          in
            case indexOf (Pattern "\n\n") after of
              Just j -> { html: take j after, isPatch: true, ok: true }
              Nothing -> { html: after, isPatch: true, ok: true }
  | otherwise = { html: body, isPatch: false, ok: true }
