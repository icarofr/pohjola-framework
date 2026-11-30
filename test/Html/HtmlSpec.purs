-- | `App.Html` tests — the ported string-tag builder still produces the nodes
-- | the templates expect, and Solid's own escaping is the only escaping.
-- |
-- | These used to test a hand-written interpreter (`render :: Html -> String`)
-- | with an `escape` pass of its own. ADR-017 removed both: a node is now a
-- | Solid `JSX` tree, and `Solid.Web.SSR.renderToString` is the only thing that
-- | turns one into markup. The invariants did not change, so the assertions did
-- | not either — what changed is that they now exercise Solid's serialiser
-- | rather than a local copy of one. If Solid ever stopped escaping, these fail.
-- |
-- | Two artifacts are Solid's, not the builder's, and neither is noise to be
-- | assumed away:
-- |
-- | - `_hk="n"` on every element is the hydration key. It is what lets the
-- |   client claim the server's nodes in place instead of re-creating them, so
-- |   the spec asserts it exists rather than hiding it.
-- | - `<!--!$-->` between adjacent text nodes is the fragment separator, and
-- |   text escapes `<` but not `>` (`&lt;script>`), which is right for HTML text
-- |   content: `>` has no closing power there. The structural assertions strip
-- |   both so a change in Solid's marker spelling does not read as a change in
-- |   what the builder emits.
module Test.Html.HtmlSpec where

import Prelude

import App.Html (Html, attr, class_, el, empty, flag, text, toJSX)
import Data.Either (Either(..))
import Data.Foldable (traverse_)
import Data.String.CodeUnits (contains) as SCU
import Data.Array (length)
import Data.String.Common (split) as String
import Data.String.Pattern (Pattern(..))
import Data.String.Regex (Regex)
import Data.String.Regex (regex, replace) as Re
import Data.String.Regex.Flags (noFlags) as Re
import Effect.Aff (Aff, throwError)
import Effect.Class (liftEffect)
import Effect.Exception (error)
import Solid.Web.SSR (renderToString)
import Test.Spec (Spec, describe, it)
import Test.Spec.Assertions (shouldEqual, shouldNotSatisfy, shouldSatisfy)

-- | Server markup for a node, exactly as the document shell would emit it.
markupKeyed :: Html -> Aff String
markupKeyed node = liftEffect (renderToString (toJSX node)) >>= case _ of
  Right s -> pure s
  Left err -> throwError (error (show err))

-- | The same markup with Solid's hydration keys and fragment separators
-- | removed: the element tree the templates are asserting about.
markup :: Html -> Aff String
markup node = strip <$> markupKeyed node
  where
  strip s = replaceAll "<!--!\\$-->" "" (replaceAll " _hk=\"?[0-9]+\"?" "" s)

replaceAll :: String -> String -> String -> String
replaceAll pattern replacement input = case Re.regex pattern Re.noFlags of
  Left _ -> input
  Right (rx :: Regex) -> Re.replace rx replacement input

spec :: Spec Unit
spec = do
  describe "Html (Solid JSX builder)" do
    describe "text escaping" do
      -- Solid escapes `<` and `&` in text; `>` and quotes cannot end a text
      -- node, so escaping them would be cosmetic. The property below is what
      -- actually matters: no text can open a tag.
      it "escapes <" do
        markup (text "<script>") >>= (_ `shouldEqual` "&lt;script>")
      it "escapes &" do
        markup (text "a & b") >>= (_ `shouldEqual` "a &amp; b")
      it "leaves quotes alone, which cannot end a text node" do
        markup (text "\"hello\"") >>= (_ `shouldEqual` "\"hello\"")
        markup (text "it's") >>= (_ `shouldEqual` "it's")
      it "leaves plain text alone" do
        markup (text "Hello World") >>= (_ `shouldEqual` "Hello World")

    describe "element rendering" do
      it "carries a hydration key on every element" do
        keyed <- markupKeyed (el "div" [] [ text "hi" ])
        keyed `shouldSatisfy` SCU.contains (Pattern "_hk=")
      it "renders a div with children" do
        markup (el "div" [] [ text "hi" ]) >>= (_ `shouldEqual` "<div>hi</div>")
      it "renders attributes" do
        markup (el "a" [ attr "href" "/fr" ] [ text "link" ])
          >>= (_ `shouldEqual` "<a href=\"/fr\">link</a>")
      it "renders class attribute" do
        markup (el "div" [ class_ "container" ] [])
          >>= (_ `shouldEqual` "<div class=\"container\"></div>")
      it "renders boolean attributes" do
        markup (el "input" [ flag "required" ] [])
          >>= (_ `shouldEqual` "<input required />")
      it "escapes attribute values" do
        markup (el "div" [ attr "title" "\"quoted\"" ] [])
          >>= (_ `shouldEqual` "<div title=\"&quot;quoted&quot;\"></div>")

    describe "void elements" do
      it "self-closes img" do
        markup (el "img" [ attr "src" "/test.png" ] [])
          >>= (_ `shouldEqual` "<img src=\"/test.png\" />")
      it "self-closes br" do
        markup (el "br" [] []) >>= (_ `shouldEqual` "<br />")
      it "self-closes input" do
        markup (el "input" [] []) >>= (_ `shouldEqual` "<input />")

    describe "fragment and empty" do
      it "concatenates children in order" do
        markup (el "div" [] [ text "a", text "b" ]) >>= (_ `shouldEqual` "<div>ab</div>")
      it "empty renders to an empty string" do
        markup empty >>= (_ `shouldEqual` "")
      it "semigroup appends" do
        markup (text "a" <> text "b") >>= (_ `shouldEqual` "ab")
      it "mempty renders to empty" do
        markup mempty >>= (_ `shouldEqual` "")

    -- The old spec asserted that `text` escaped `<` and `>`, and that
    -- `<script>`/`<style>` content did NOT. The second half is now
    -- unreachable: there is no unescaped constructor, and the only sanctioned
    -- way to emit a script is the nonced head helper. So the property is that
    -- no text node, whatever it contains, can close its own element.
    describe "property: text cannot break out of its element" do
      it "no hostile text serialises to a raw < or >" do
        traverse_ checkHostile hostileTexts
  where
  checkHostile s = do
    out <- markup (el "p" [] [ text s ])
    -- Escaped `&lt;script>` is expected and harmless; what must never
    -- appear is a raw tag opener or a raw comment opener.
    out `shouldNotSatisfy` (SCU.contains (Pattern "<script"))
    out `shouldNotSatisfy` (SCU.contains (Pattern "<!--"))
    -- One opening tag and one closing tag, both the element's own: text
    -- that opened or closed a second element would move either count.
    (length (String.split (Pattern "<p") out)) `shouldEqual` 2
    (length (String.split (Pattern "</p>") out)) `shouldEqual` 2

-- | Inputs that would break a naive string builder. Kept as a corpus rather
-- | than a QuickCheck generator because the assertion is effectful (it
-- | serialises through Solid) and a fixed list of the known attack shapes
-- | states the intent more clearly than a random one.
hostileTexts :: Array String
hostileTexts =
  [ "<script>alert(1)</script>"
  , "</p><img src=x onerror=alert(1)>"
  , "<!-- comment -->"
  , "a & b < c > d"
  , "\" onmouseover=\"alert(1)"
  , "' onfocus='alert(1)"
  ]
