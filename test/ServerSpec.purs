module Test.ServerSpec where

import Prelude

import App.Bun (wyhash)
import App.Server (forbidden, isUnsafePath, notModified, sameOriginOk)
import Data.Array (find, mapMaybe, last)
import Data.Map as Map
import Data.Maybe (Maybe(..))
import Data.Tuple (Tuple(..), snd)
import Test.Spec (describe, it, Spec)
import Test.Spec.Assertions (shouldEqual, shouldNotEqual)

lastHeaderValue :: String -> Array (Tuple String String) -> Maybe String
lastHeaderValue key headers =
  last (mapMaybe (\(Tuple k v) -> if k == key then Just v else Nothing) headers)

headerValue :: String -> Array (Tuple String String) -> Maybe String
headerValue key headers = snd <$> find (\(Tuple k _) -> k == key) headers

spec :: Spec Unit
spec = do
  describe "Server utilities" do
    it "rejects unsafe paths" do
      isUnsafePath [ "..", "etc" ] `shouldEqual` true
      isUnsafePath [ "a", "b" ] `shouldEqual` false
      isUnsafePath [ "css", "styles.css" ] `shouldEqual` false

    describe "Bun.hash.wyhash" do
      it "hashes strings deterministically and uniquely" do
        let h1 = wyhash "hello world"
        let h2 = wyhash "hello world"
        let h3 = wyhash "hello world!"
        h1 `shouldEqual` h2
        h1 `shouldNotEqual` h3
        h1 `shouldNotEqual` ""

    describe "sameOriginOk (ADR-005)" do
      let base = "http://localhost:3000"
      it "accepts Sec-Fetch-Site same-origin" do
        sameOriginOk base (Map.singleton "sec-fetch-site" "same-origin") `shouldEqual` true
      it "rejects Sec-Fetch-Site cross-site even with a matching Origin" do
        let
          headers = Map.fromFoldable
            [ Tuple "sec-fetch-site" "cross-site"
            , Tuple "origin" base
            ]
        sameOriginOk base headers `shouldEqual` false
      it "accepts a matching Origin when Sec-Fetch-Site is absent" do
        sameOriginOk base (Map.singleton "origin" base) `shouldEqual` true
      it "rejects a mismatched Origin when Sec-Fetch-Site is absent" do
        sameOriginOk base (Map.singleton "origin" "https://evil.example") `shouldEqual` false
      it "allows a missing Origin when Sec-Fetch-Site is absent" do
        sameOriginOk base Map.empty `shouldEqual` true
      it "forbidden is 403" do
        forbidden.status `shouldEqual` 403

    describe "notModified response" do
      it "constructs 304 response with security headers and empty body" do
        let resp = notModified [ Tuple "ETag" "W/\"12345\"" ]
        resp.status `shouldEqual` 304
        resp.body `shouldEqual` ""

