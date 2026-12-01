-- | The body serif, after load, in the browser (ADR-017).
-- |
-- | Source Serif 4 is deliberately off the critical path: the critical sheet
-- | declares the fallback stack, and the real face is installed only once the
-- | document has loaded. `font-display: optional` means a slow download is
-- | abandoned rather than swapping text that already painted.
-- |
-- | This used to live inside the Datastar shell-router inline script, so it
-- | only ran when that router ran. It is a property of the *document*, not of
-- | navigation, so it belongs to the browser entry that owns every
-- | document-scoped effect.
-- |
-- | The sheet is a constant `<style>` body built with `Solid.DOM.element` —
-- | the same closed unescaped path `inlineScript` uses — because a
-- | `@font-face` body is CSS, and escaping it would break the `url()`.
module App.Browser.BodyFace
  ( install
  ) where

import Prelude

import Data.Either (Either(..))
import Data.Maybe (Maybe(..))
import Effect (Effect)
import Effect.Console as Console
import Solid.DOM (element)
import Solid.JSX (JSX, text)
import Solid.Web as Web
import Web.Event.Event (EventType(..))
import Web.Event.EventTarget (addEventListener, eventListener)
import Web.HTML (window)
import Web.HTML.HTMLDocument as HTMLDocument
import Web.HTML.HTMLElement as HTMLElement
import Web.HTML.HTMLDocument.ReadyState as ReadyState
import Web.HTML.Window as Window

styleId :: String
styleId = "stay-body-face"

romanSrc :: String
romanSrc = "/fonts/source-serif-4-latin-wght-normal.woff2"

italicSrc :: String
italicSrc = "/fonts/source-serif-4-latin-wght-italic.woff2"

-- | Install on the window's `load` event, or immediately if it has already
-- | fired. Idempotent: re-entry finds the element and returns, so a second
-- | call cannot stack duplicate `@font-face` rules.
-- |
-- | The listener goes on `window`, not `document`: `load` is dispatched at the
-- | window, and `document.addEventListener("load", ...)` is a listener for an
-- | event that never arrives there. That silent miss is why the body serif
-- | never installed — the document fell back to `ui-serif` and the page read
-- | as unstyled system type.
install :: Effect Unit
install = do
  win <- window
  doc <- Window.document win
  ready <- HTMLDocument.readyState doc
  if ready == ReadyState.Complete then
    installNow
  else do
    listener <- eventListener (\_ -> installNow)
    addEventListener (EventType "load") listener false (Window.toEventTarget win)
    pure unit

installNow :: Effect Unit
installNow = do
  existing <- Web.requireElementById styleId
  case existing of
    Right _ -> pure unit
    Left _ -> do
      win <- window
      doc <- Window.document win
      head <- HTMLDocument.head doc
      case head of
        Nothing -> Console.error "body face: document has no <head>"
        Just element -> do
          result <- Web.render bodyFaceNode (HTMLElement.toElement element)
          case result of
            Left err -> Console.error ("body face: " <> show err)
            Right _ -> pure unit

bodyFaceNode :: JSX
bodyFaceNode =
  element "style" { id: styleId } (text fontFaceCss)

fontFaceCss :: String
fontFaceCss =
  "@font-face{font-family:\"Source Serif 4\";src:url(\""
    <> romanSrc
    <> "\") format(\"woff2\");font-weight:200 900;font-style:normal;font-display:optional}"
    <> "@font-face{font-family:\"Source Serif 4\";src:url(\""
    <> italicSrc
    <> "\") format(\"woff2\");font-weight:200 900;font-style:italic;font-display:optional}"
