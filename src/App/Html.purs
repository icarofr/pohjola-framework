-- | A tiny builder for `JSX` that keeps the shape the ported templates already
-- | use: a string tag, a list of key-value attributes, a list of children.
-- |
-- | This is deliberately NOT a second renderer. It has no interpreter of its
-- | own and no escaping pass: it builds the same `Prop` values a typed element
-- | builds and hands them to `elementWith`, so the result is an ordinary `JSX`
-- | node that the server renders and the browser hydrates like any typed
-- | element. Escaping is Solid's, at Solid's single boundary.
-- |
-- | It exists so a template written against a string-tag vocabulary
-- | (`el "div" [ class_ "x" ] [ text "hi" ]`) compiles to Solid without every
-- | call site being rewritten into typed `H.div` props. New code should use
-- | `Solid.DOM.HTML` directly; this is for the ported templates.
-- |
-- | Two things the old string-rendering ADT did that this does not, both
-- | deliberate:
-- |
-- | - No `Doctype`. The document shell owns the doctype, not a page template.
-- | - No unescaped `<script>`/`<style>` path. A template that needs a script
-- |   uses the nonced `App.Layout.Head` helpers, which is the only sanctioned
-- |   way to emit one (ADR-000).
module App.Html
  ( Html
  , toJSX
  , fromJSX
  , Attr
  , el
  , text
  , empty
  , attr
  , flag
  , class_
  , href
  , src
  , alt
  , type_
  , id_
  , name_
  , value_
  , placeholder_
  , action_
  , method_
  , rel_
  , target_
  , content_
  , property_
  , style_
  , ariaLabel
  , ariaControls
  , for_
  , rows_
  , width_
  , height_
  , loading_
  , decoding_
  ) where

import Prelude

import Data.Maybe (Maybe(..))
import Solid.Internal.View (Prop, bindingProp, elementWith, htmlNamespace)
import Solid.JSX (JSX)
import Solid.JSX as JSX

-- | A node is a Solid `JSX` tree.
-- |
-- | A newtype rather than a type alias, because the templates compose page
-- | sections with `<>` and `JSX` has no `Semigroup`: `fragment` is exactly the
-- | append a rose tree needs, and the instance has to live next to the type it
-- | is defined on or the compiler refuses it as an orphan. The newtype is that
-- | type, so the instance is lawful and local instead of a global claim about
-- | Solid's tree.
newtype Html = Html JSX

instance semigroupHtml :: Semigroup Html where
  append (Html a) (Html b) = Html (JSX.fragment [ a, b ])

instance monoidHtml :: Monoid Html where
  mempty = Html JSX.empty

-- | The underlying Solid node, for the shell and document that hand a page to
-- | `Solid.DOM`'s renderer.
toJSX :: Html -> JSX
toJSX (Html node) = node

-- | Wrap an already-typed `JSX` node back into `Html`, for the few places that
-- | build with `Solid.DOM.HTML` directly (the error page) and still have to hand
-- | a page body to the document.
fromJSX :: JSX -> Html
fromJSX = Html

-- | A key-value attribute. `Nothing` is a boolean attribute (`required`).
type Attr = { key :: String, value :: Maybe String }

-- | An element: string tag, attributes, children.
el :: String -> Array Attr -> Array Html -> Html
el tag attrs children =
  Html (elementWith htmlNamespace tag (map toProp attrs) (map toJSX children))

text :: String -> Html
text = Html <<< JSX.text

empty :: Html
empty = Html JSX.empty

-- | One attribute as a Solid prop. An empty value is how HTML spells a present
-- | boolean attribute (`required`), so a `Nothing` becomes `""` rather than
-- | being dropped.
toProp :: Attr -> Prop ()
toProp { key, value } = bindingProp key identity
  ( case value of
      Nothing -> ""
      Just v -> v
  )

attr :: String -> String -> Attr
attr key value = { key, value: Just value }

flag :: String -> Attr
flag key = { key, value: Nothing }

class_ :: String -> Attr
class_ = attr "class"

href :: String -> Attr
href = attr "href"

src :: String -> Attr
src = attr "src"

alt :: String -> Attr
alt = attr "alt"

type_ :: String -> Attr
type_ = attr "type"

id_ :: String -> Attr
id_ = attr "id"

name_ :: String -> Attr
name_ = attr "name"

value_ :: String -> Attr
value_ = attr "value"

placeholder_ :: String -> Attr
placeholder_ = attr "placeholder"

action_ :: String -> Attr
action_ = attr "action"

method_ :: String -> Attr
method_ = attr "method"

rel_ :: String -> Attr
rel_ = attr "rel"

target_ :: String -> Attr
target_ = attr "target"

content_ :: String -> Attr
content_ = attr "content"

property_ :: String -> Attr
property_ = attr "property"

style_ :: String -> Attr
style_ = attr "style"

ariaLabel :: String -> Attr
ariaLabel = attr "aria-label"

ariaControls :: String -> Attr
ariaControls = attr "aria-controls"

for_ :: String -> Attr
for_ = attr "for"

rows_ :: Int -> Attr
rows_ = attr "rows" <<< show

width_ :: Int -> Attr
width_ = attr "width" <<< show

height_ :: Int -> Attr
height_ = attr "height" <<< show

loading_ :: String -> Attr
loading_ = attr "loading"

decoding_ :: String -> Attr
decoding_ = attr "decoding"
