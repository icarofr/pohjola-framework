-- | DaisyUI typography — `prose` utility.
module App.Ui.Prose (prose, proseLg) where

import Solid.DOM.HTML as H
import Solid.JSX (JSX)

prose :: Array JSX -> JSX
prose = H.div { class: "prose" }

proseLg :: Array JSX -> JSX
proseLg = H.div { class: "prose prose-lg" }
