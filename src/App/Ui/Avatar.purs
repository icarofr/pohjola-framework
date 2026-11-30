-- | DaisyUI avatar — vendor/daisyui/skills/daisyui/components/avatar.md
module App.Ui.Avatar
  ( AvatarSize(..)
  , avatarPlaceholder
  ) where

import Prelude

import Solid.DOM.HTML as H
import Solid.JSX (JSX, text)

data AvatarSize = Avatar8 | Avatar12 | Avatar16 | Avatar24

sizeClass :: AvatarSize -> String
sizeClass = case _ of
  Avatar8 -> "w-8"
  Avatar12 -> "w-12"
  Avatar16 -> "w-16"
  Avatar24 -> "w-24"

-- | avatar avatar-placeholder with initials
avatarPlaceholder :: AvatarSize -> String -> JSX
avatarPlaceholder size initial =
  H.div { class: "avatar avatar-placeholder" }
    [ H.div { class: ("bg-neutral text-neutral-content rounded-full " <> sizeClass size) }
        [ H.span {} [ text initial ] ]
    ]
