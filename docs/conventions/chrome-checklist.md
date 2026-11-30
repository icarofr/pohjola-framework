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
| Theme persistence / `data-theme` | `App.Theme.themeInitScript` (pre-paint), `Shell.applyTheme` (click) | Inline `html.dark` or a second storage key |
| Open/closed state of the two menus | `createSignal` inside `siteShell`, bound to `<details>` | Raw attributes mirrored into strings |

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
- Desktop: `themeMenu` — a `<details>` disclosure, so it opens with no script;
  `Attrs.dropdown` mirrors the element's open state into a signal so Escape and
  outside-click close the element *and* the signal.
- Mobile drawer: the same option list rendered as `themeButton` rows; no popover
  to close.
- Glyph: all three icons are rendered and CSS reveals the one matching
  `data-theme-pref`, so the trigger is right from first paint with no JS branch.
- Selecting a theme: `applyTheme` writes `data-theme`, `data-theme-pref`, and
  localStorage — the same key `themeInitScript` reads before paint.

## Language switcher

- Desktop: `langMenu`, the **same** `<details>` + `dropdownPanelClass` /
  `dropdownItemClass` recipe as the theme menu.
- Mobile drawer: flat language links via `langLink` — same `dropdownItemClass`
  rows as the theme buttons beside them.
- **Every language link is a plain anchor** to `routeUrl target route`
  (`header a[href="/fr/about"]` is the stable selector). Changing language is a
  document request, not a client action: the new document arrives already in the
  new language, with its own CSP nonce and its own hydration keys.
- Active language: `font-semibold` plus `aria-current="page"`, matching the
  theme menu's selected row.

Never hand-roll a second dropdown width or item class — change
`dropdownPanelClass` / `dropdownItemClass` in `App/Layout/Shell.purs` so both
menus move together.

The hamburger `<label>` names the checkbox via `for`; do not put `aria-label` on
the label as well. Footer column titles use `footerTitleClass` plus
`TextTone.Ink` — Daisy's 60% mute is not a contrast token.

## Pre-ship checks

- [ ] Changes only in `App/Layout/Shell.purs` (or `App/Layout/Attrs.purs` if
      adding a real DOM seam).
- [ ] Nav links go through `navEntries` + `navTextLink` + `activeNavClass`.
- [ ] `Contract.marker` attributes unchanged unless intentional.
- [ ] `make gate` + `make test` + `bun x playwright test` pass.
- [ ] Eval: `make eval EVAL=11-edit-chrome CHECK=1` after nav/chrome edits.
