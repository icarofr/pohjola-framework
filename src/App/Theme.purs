-- | Theme init — DaisyUI data-theme on <html> before first paint.
module App.Theme
  ( themeInitScript
  , themeLightName
  , themeDarkName
  , themeStorageKey
  , ThemeMode(..)
  , themeModeName
  , themePrefAttribute
  ) where

import Prelude

themeStorageKey :: String
themeStorageKey = "theme"

-- | The attribute that carries the *preference* (`light` / `dark` / `system`),
-- | as opposed to `data-theme`, which carries the resolved palette.
-- |
-- | The two are different questions: an unset `data-theme` means "follow the
-- | OS", and that is still a deliberate preference worth showing on the theme
-- | trigger. Keeping it on `<html>` lets the stylesheet pick the right glyph
-- | with no script and no re-render.
themePrefAttribute :: String
themePrefAttribute = "data-theme-pref"

themeLightName :: String
themeLightName = "pohjola"

themeDarkName :: String
themeDarkName = "pohjola-dark"

-- | The closed set of theme preferences a visitor can pick. Every consumer
-- | (the shell's theme menu, the pre-paint script) takes this ADT rather than
-- | an unstructured String, so an invalid mode is a compile error, not a
-- | silent no-op at runtime.
data ThemeMode
  = ThemeLight
  | ThemeDark
  | ThemeSystem

derive instance eqThemeMode :: Eq ThemeMode

instance showThemeMode :: Show ThemeMode where
  show = case _ of
    ThemeLight -> "ThemeLight"
    ThemeDark -> "ThemeDark"
    ThemeSystem -> "ThemeSystem"

themeModeName :: ThemeMode -> String
themeModeName = case _ of
  ThemeLight -> "light"
  ThemeDark -> "dark"
  ThemeSystem -> "system"

themeInitScript :: String
themeInitScript =
  "(function(){var k='"
    <> themeStorageKey
    <> "',l='"
    <> themeLightName
    <> "',d='"
    <> themeDarkName
    <> "',p='"
    <> themePrefAttribute
    <> "',r=document.documentElement,s=localStorage.getItem(k);"
    <> "if(s==='dark'){r.setAttribute('data-theme',d);r.setAttribute(p,'dark')}"
    <> "else if(s==='light'){r.setAttribute('data-theme',l);r.setAttribute(p,'light')}"
    <> "else r.setAttribute(p,'system')})();"
