-- | FFI bindings to Bun.serve — the tamed boundary (ADR-003, ADR-007).
-- |
-- | This module owns the `foreign import` declarations. The JS side
-- | (App.ServerBun.js) is plumbing only — no app logic. App.Server imports
-- | from here and wraps the untyped FFI in the typed Request/Response API.
module App.ServerBun where

import Prelude

import Data.Tuple (Tuple)
import Effect (Effect)
import Effect.Uncurried (EffectFn1, EffectFn2)
import Foreign.Object (Object)

-- | JS request object produced by the FFI from the Web Request.
type JsRequest =
  { method :: String
  , url :: String
  , path :: String
  , query :: String
  , headers :: Object String
  , cookies :: Object String
  , ip :: String
  , body :: String
  }

-- | JS response object PS returns to the FFI. One body field, because one
-- | response shape: the whole document, already rendered (ADR-017).
type JsResponse =
  { status :: Int
  , headers :: Array (Tuple String String)
  , bodyValue :: String
  }

-- | Start Bun.serve. The callback receives the untyped request and a respond
-- | function; PS runs the handler in Aff and calls respond with the result.
foreign import serveImpl :: Int -> String -> EffectFn2 JsRequest (EffectFn1 JsResponse Unit) Unit -> Effect Unit

-- | Cryptographically random base64 nonce (18 bytes → 24 chars, ≥128 bits).
-- | Generated per-request via Web Crypto, threaded into CSP + inline scripts.
foreign import generateNonce :: Effect String

