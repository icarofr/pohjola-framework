# Shell recipe (DaisyUI site chrome)

**Status:** Active. Amended 2026-11-30 for ADR-017: the chrome is now a Solid
component (`App.Layout.Shell`) rather than an HTML template string plus a
client-side attribute interpreter. The earlier `App.DatastarShell` module named
here is retired and must not return.
**Date:** 2026-08-31

Chrome is **template library code**, not feature code. Agents never invent
navbar/footer markup.

## Module

| Module | Role | Markers (`Contract`) |
|---|---|---|
| `App.Layout.Shell` | Sticky navbar, mobile drawer, footer, theme + language menus | `site-header`, `site-footer` |

`App.Page` wraps body content in the shell on the server, and
`App.Browser.Entry` hydrates that same component on the client (ADR-017). One
component, one tree, both sides — which is what makes hydration adopt the
server's nodes instead of rebuilding them.

Feature views do not call `App.Layout.Shell`; they receive the document chrome
as arguments (`RenderCtx`) and return their own content.

## Theme

- Themes: Daisy `pohjola` / `pohjola-dark` in `css/input.css` (`data-theme` on `<html>`).
- Persistence: the nonced pre-paint script in `App.Layout.Head` applies the stored preference before first paint; `system` omits `data-theme` (Daisy `prefersdark`).
- Navbar switcher: Daisy `dropdown` built from `<details>` + a real `<button>` per option (`themeMenu`/`themeButton`), closing on select, outside click, and Escape; selection is applied by `App.Theme.applyTheme`.

## Navigation links

- Route-aware links: `navEntries` is the single list of chrome routes, read by the
  desktop navbar, the mobile drawer and the footer, so a route can't appear in
  one and be missing from another.
- Visual active state: `activeNavClass` — a 1px `border-b border-primary`
  hairline, **never** `btn-active` / `menu-active`.
- Theme + language disclosure items: `dropdownPanelClass` / `dropdownItemClass`
  in `App.Layout.Shell` — **never** a second Daisy recipe somewhere else.
- Every link is a plain `<a href>`; prefetch is a document-level Speculation
  Rules block, not an attribute on the link (ADR-020, ADR-021).
- Agent checklist: `docs/conventions/chrome-checklist.md`.
- Eval: `make eval EVAL=11-edit-chrome`.

## Changing chrome

Edit `App/Layout/Shell.purs`, then update `test/ShellSpec.purs` and the e2e
selectors if markers or structure change. Never put chrome in feature views.

## Tests

- `test/ShellSpec.purs` — header/main/footer markers
- `test/ContractSpec.purs` — full document shape
- `test/TemplateContractSpec.purs` — page section markers

See also: `docs/conventions/design-system.md`, ADR-012, ADR-017.
