-- | DaisyUI divider — vendor/daisyui/skills/daisyui/components/divider.md
module App.Ui.Divider (divider) where

import Solid.DOM.HTML as H
import Solid.JSX (JSX)

divider :: JSX
divider = H.div { class: "divider" } []
