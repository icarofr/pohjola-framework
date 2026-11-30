-- | DaisyUI alert — vendor/daisyui/skills/daisyui/components/alert.md
module App.Ui.Alert
  ( AlertVariant(..)
  , alert
  ) where

import Prelude

import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

data AlertVariant = AlertInfo | AlertSuccess | AlertWarning | AlertError

alert :: AlertVariant -> String -> JSX
alert variant msg =
  H.div
    { role: "alert"
    , class: ("alert " <> color)
    }
    [ text msg ]
  where
  color = case variant of
    AlertInfo -> "alert-info"
    AlertSuccess -> "alert-success"
    AlertWarning -> "alert-warning"
    AlertError -> "alert-error"
