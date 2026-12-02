# Site chrome checklist

Read this **before** editing navbar, drawer, footer, or theme controls.
Shell chrome is **not** feature code — it lives only in `App.Layout.Shell`.

Full recipe: `docs/specs/2026-08-30-shell-recipe.md`. Architecture: ADR-017
(one Solid component, rendered on the server, hydrated on the client).

Chrome color: `DESIGN.md`'s Elevation & Depth **Level 2 (Dock / Terminal)**
— navbar and footer are always the secondary/obsidian surface
(`bg-secondary text-secondary-content`, `data-theme="pohjola-dark"`
scoped on the element), never `base-*`. One color, no light/dark variant:
Level 2 doesn't follow the page's own theme toggle.

## Where things live

| Concern | Module | Never in |
|---|---|---|
| Navbar, drawer, footer, theme menu | `App.Layout.Shell` (`siteShell`) | Feature `View.purs` |
| Route-aware nav links | `navEntries` + `navTextLink` + `activeNavClass` | Hand-rolled `<a>` with a hand-picked class in features |
| Theme persistence / `data-theme` | `Sdk.chromePreferences` (ui-sdk `createPreference`: the value, `localStorage`, the pre-paint script) | A second storage key, or `applyTheme` by hand |
| Open/closed state of the two menus | ui-sdk `Menu`, owned by the primitive | A `createSignal` mirroring `<details>.open` |
| Drawer open/closed, focus, `inert` | `Sdk.renderDrawer` (ui-sdk `Drawer`) + `Sdk.createDrawerHandle` | A checkbox `drawer-toggle` and document listeners |

## Adding or changing a nav item

1. **Route** — add constructor + codec in `Data/Route.purs` (every language in
   `allLangs` compile-checks, and `allRoutes` keeps the sitemap honest).
2. **Copy** — add the label in `Data/I18n` for every language in `allLangs`.
3. **Shell labels** — if the label is new to chrome, extend `Labels` /
   `labelsFor` in `App/Layout/Shell.purs`.
4. **Wire links** — add one entry to `navEntries`; the desktop navbar, the
   mobile drawer and the footer each map over that list. Do not add a fourth
   hand-maintained block.
5. **Tests** — run `make test` (`ShellSpec`, `ContractSpec`). If markers or
   structure change, update the e2e selectors.

## Active route indicator (do not hand-roll)

`navTextLink` always sets `aria-current="page"` when `target == current`, and
the link is a real anchor either way — there is no prefetch attribute to omit on
the active route, because prefetch is a document-level Speculation Rules block
(ADR-021).

Visual state comes from **`activeNavClass`** — pick the base class for the
surface:

| Surface | Base class | Active class |
|---|---|---|
| Desktop navbar | `desktopNavClass` (`inline-flex`, 44px min height) | `border-b border-primary` |
| Mobile drawer menu | `desktopNavClass` (same component, drawer-scoped CSS) | `border-b border-primary` |
| Footer | (fixed, ignores active state) | semantic only: `aria-current` |

`border-primary` (the brand color), not `btn-active`/`menu-active` — both resolve
to a flat neutral-gray fill in this theme, indistinguishable enough from an
unselected item that "active" carried almost no visible signal.

```purescript
navTextLink lang current target label =
  H.a
    { href: routeUrl lang target
    , class: activeNavClass (target == current)
    , "aria-current": if target == current then Aria.Page else Aria.NotCurrent
    }
    [ text label ]
```

Never duplicate this active-state logic elsewhere — extend `activeNavClass` if a
new chrome surface appears.

## Theme switcher

- Themes: `pohjola` / `pohjola-dark` in `css/input.css`; `system` removes
  `data-theme` so `prefers-color-scheme` decides.
- Desktop: `themeMenu` — a ui-sdk `Menu` wrapping a `MenuRadioGroup`
  (`Sdk.renderMenu` + `Sdk.radioItems`). The primitive owns roving focus,
  typeahead, Escape, outside-press dismissal and `data-checked` on the selected
  item; nothing here compares strings to decide which row is marked.
- Mobile drawer: the **same** `themeMenu` primitive inside the sheet — not a
  flattened copy. A `MenuRadioGroup` rendered outside a `<Menu>` throws at
  runtime, which is how the previous flattened copy was caught.
- Glyph: all three icons are rendered and CSS reveals the one matching
  `data-theme-pref`, so the trigger is right from first paint with no JS branch.
- Selecting a theme: `Sdk.setThemePreference` settles the ui-sdk preference.
  `createPreference` owns the value, `data-theme-pref`, `localStorage` and the
  pre-paint script; `Sdk.chromePreferences` maps the preference onto the DaisyUI
  palette (`data-theme` present for light/dark, removed for `system` so
  `prefers-color-scheme` applies).

## Language switcher

- Desktop: `langMenu`, the **same** `Sdk.renderMenu` + `Sdk.radioItems` recipe
  as the theme menu, with each item rendered as a real anchor through the
  primitive's documented `render` prop — Enter follows the link like a click.
- Mobile drawer: the same `langMenu` primitive, not a flattened link list.
- No JS: the `Menu` cannot open, so the destinations are also real anchors in a
  `<noscript>` list from `languageEntries` — a sibling of the `md:flex` wrapper,
  never a child of it, so it is not hidden below `md`.
- **Every language link is a plain anchor** to `routeUrl target route`
  (`header a[href="/fr/about"]` is the stable selector). Changing language is a
  document request, not a client action: the new document arrives already in the
  new language, with its own CSP nonce and its own hydration keys.
- Active language: `font-semibold` plus `aria-current="page"`, matching the
  theme menu's selected row.

Never hand-roll a second dropdown width or item class — change
`dropdownPanelClass` / `dropdownItemClass` in `App/Layout/Shell.purs` so both
menus move together.

The hamburger is a real `<button>` (`drawerTriggerButton`) calling
`Sdk.openDrawer` on the shared controller, with `aria-expanded` mirroring the
drawer's own `onOpenChange` and `aria-controls` naming the panel. Never a
labelled checkbox. Footer column titles use `footerTitleClass` plus
`TextTone.Ink` — Daisy's 60% mute is not a contrast token.

## Pre-ship checks

- [ ] Changes only in `App/Layout/Shell.purs` (or `App/Layout/Attrs.purs` for
      an attribute shape the typed layer cannot express).
- [ ] No behavior re-implemented by hand: drawer, menus and theme preference are
      ui-sdk primitives through `App.Ui.Sdk`. If it is interactive and ui-sdk has
      a primitive for it, the primitive is the answer.
- [ ] Nav links go through `navEntries` + `navTextLink` + `activeNavClass`.
- [ ] `Contract.marker` attributes unchanged unless intentional.
- [ ] `make gate` + `make test` + `bun x playwright test` pass.
- [ ] Eval: `make eval EVAL=11-edit-chrome CHECK=1` after nav/chrome edits.
