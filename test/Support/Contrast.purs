-- | WCAG 2.1 contrast, computed from the tokens a stylesheet actually ships.
-- |
-- | This exists because the alternative — asserting an *alpha* floor and
-- | describing the resulting ratio in a comment — is not the same claim. The
-- | ratio is fixed by the palette, so an alpha threshold is only a proxy for it:
-- | retune `base-100` or `base-content` and the alpha assertion keeps passing
-- | while the rendered text crosses under AA. That is a test that reports the
-- | colour of the paint instead of whether it covers the wall.
-- |
-- | Everything here is pure and reads a stylesheet it is handed, so a spec can
-- | point it at `css/input.css` (or `css/tokens.css`) and assert the numbers a
-- | browser would composite.
module Test.Support.Contrast
  ( Rgb
  , aaFloor
  , contrastRatio
  , over
  , parseHex
  , tokenIn
  , alphaOf
  ) where

import Prelude

import Data.Array (drop, uncons)
import Data.Array (mapMaybe) as Array
import Data.Char (toCharCode)
import Data.Int (fromString, toNumber)
import Data.Maybe (Maybe(..))
import Data.Number (pow)
import Data.String (Pattern(..), split)
import Data.String.CodeUnits (stripPrefix, toCharArray)
import Data.String.Common (trim)

-- | WCAG 2.1 AA for normal-size text.
aaFloor :: Number
aaFloor = 4.5

newtype Rgb = Rgb { r :: Number, g :: Number, b :: Number }

-- | Relative luminance, WCAG 2.1 §relative-luminance.
luminance :: Rgb -> Number
luminance (Rgb c) =
  0.2126 * channel c.r + 0.7152 * channel c.g + 0.0722 * channel c.b
  where
  channel v =
    let
      s = v / 255.0
    in
      if s <= 0.03928 then s / 12.92 else pow ((s + 0.055) / 1.055) 2.4

-- | Contrast ratio, WCAG 2.1 §contrast-ratio. Symmetric, 1.0..21.0.
contrastRatio :: Rgb -> Rgb -> Number
contrastRatio a b =
  let
    la = luminance a
    lb = luminance b
  in
    (max la lb + 0.05) / (min la lb + 0.05)

-- | Composite `fg` over `bg` at `alpha` percent. That is what a
-- | `text-base-content/67` class renders: the token at 67% opacity, painted
-- | over whatever surface is behind it.
over :: Number -> Rgb -> Rgb -> Rgb
over alphaPercent (Rgb fg) (Rgb bg) =
  let
    a = alphaPercent / 100.0
    mix f b = f * a + b * (1.0 - a)
  in
    Rgb
      { r: mix fg.r bg.r
      , g: mix fg.g bg.g
      , b: mix fg.b bg.b
      }

-- | One hex digit, `0-9a-f`, as its numeric value.
-- |
-- | `Data.Int.fromString` reads decimal, so it cannot parse `"f3"`, and
-- | `fromString "12"` in a hex context would silently mean 12 instead of 0x12.
hexDigit :: Char -> Maybe Int
hexDigit c =
  let
    cp = toCharCode c
  in
    if cp >= 0x30 && cp <= 0x39 then Just (cp - 0x30)
    else if cp >= 0x41 && cp <= 0x46 then Just (cp - 0x41 + 10)
    else if cp >= 0x61 && cp <= 0x66 then Just (cp - 0x61 + 10)
    else Nothing

-- | Parse `#rrggbb` into channels.
parseHex :: String -> Maybe Rgb
parseHex text = do
  h <- stripPrefix (Pattern "#") (trim text)
  let
    chars = toCharArray h
  r <- byteAt 0 chars
  g <- byteAt 2 chars
  b <- byteAt 4 chars
  pure (Rgb { r: toNumber r, g: toNumber g, b: toNumber b })
  where
  byteAt i chars = do
    hi <- hexDigit =<< charAt i chars
    lo <- hexDigit =<< charAt (i + 1) chars
    pure (hi * 16 + lo)

  charAt i chars = map _.head (uncons (drop i chars))

-- | Read one `--color-<name>: #hex;` declaration. The first occurrence wins,
-- | which is the light theme; a dark block restates the same names later.
tokenIn :: String -> String -> Maybe Rgb
tokenIn name css =
  parseHex =<< case uncons (Array.mapMaybe valueOf (split (Pattern "\n") css)) of
    Just { head } -> Just head
    Nothing -> Nothing
  where
  valueOf line = do
    rest <- stripPrefix (Pattern ("--color-" <> name <> ":")) (trim line)
    case uncons (split (Pattern ";") rest) of
      Just { head } -> Just (trim head)
      Nothing -> Nothing

-- | The opacity a `text-base-content/<n>` class carries. A bare token is 100%.
alphaOf :: String -> Number
alphaOf cls = case uncons (reverse (split (Pattern "/") cls)) of
  Just { head } -> case fromString head of
    Just i -> toNumber i
    Nothing -> 100.0
  Nothing -> 100.0
  where
  reverse xs = case uncons xs of
    Nothing -> []
    Just { head, tail } -> reverse tail <> [ head ]
