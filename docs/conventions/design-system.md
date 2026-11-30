# Pohjola — Design System & UI Generation Guide

Pohjola uses DaisyUI 5 + **closed page templates** so agents fill typed slots instead of inventing layout. These conventions guide consistency; they are not a pixel-perfect guarantee of every visual outcome.

---

## 1. The 3-Tier Architecture

1. **Tier 1: UX heuristics** (scorecard in §5 below):
   - Single primary CTA, scan time, recoverable form errors — manual review until automated.
2. **Tier 2: Design Tokens (`DESIGN.md`)**:
   - Colors, typography, radii, spacing. Daisy themes `pohjola` / `pohjola-dark` in `css/input.css` (primary `#047857`).
   - Elevation & Depth's three levels (Canvas / Card / Dock-Terminal) are
     the surface-color vocabulary — Dock/Terminal is chrome
     (navbar/footer, see `chrome-checklist.md`); Canvas and Card are for
     page content.
3. **Tier 3: DaisyUI templates & primitives**:
   - **Pages:** `App.Ui.Templates.*` — closed `PageTemplate` ADT + `renderPage`. Agents fill slot records only.
   - **Primitives:** `App.Ui.Button`, `Card`, `Badge`, … — DaisyUI class recipes used *inside* Templates.

---

## 2. Core Design Rules

* **DaisyUI boundary**: Templates and `App.Ui` primitives own class strings. Feature views pass slots only; no `class_`, and no `class:` either once a view assembles typed elements directly.
* **Single Primary Action Rule**: At most ONE primary button (`ButtonPrimary`) per screen. Other actions use outline/ghost/link.
* **At Most One Eyebrow**: At most one badge/eyebrow per section.
* **Contrast Floor**: Aim for WCAG AA (4.5:1); manual review until automated.
* **Target Size**: Interactive targets ≥ 44×44px on mobile.

---

## 3. Page composition — Templates only

Feature views **must not** compose primitives. Call `renderPage` with one `PageTemplate` variant and a slot record.

`Form` is a `PageTemplate` (`App.Ui.Templates.Form`), not something a feature
builds: a form page hands typed slots to the template, and the template owns the
`fieldset`/`input` markup and the submit row. `Schedule` is the template for
fixtures, calendars and crest rows.

Template ↔ exemplar mapping, and `make new-feature`'s default template:
`docs/conventions/component-checklist.md` §1 — kept in one place since
this table went stale here once already (it named `Posts/View.purs` and
`Contact/View.purs`, both since removed) while a second copy there
didn't get the same fix.

**ADR-012:** feature `View.purs` / `Components/` must not call `class_`, must not build markup with `class:`, and must not import primitive modules — enforced by `make gate`.

Contract markers: `App.Ui.Templates.Contract` (`data-template="…"`). Shell chrome: `App.Layout.Shell` (a Solid component, not a template — see `chrome-checklist.md`).

---

## 4. Component dictionary (`src/App/Ui/`)

| Module | Constructor | Daisy |
|---|---|---|
| `App.Ui.Button` | `buttonLink`, `buttonLinkExternal` | `btn` + variant/size |
| `App.Ui.Card` | `card`, `cardBody`, `cardTitle`, … | `card` + `card-border` |
| `App.Ui.Badge` | `badge` | `badge` + color |
| `App.Ui.Alert` | `alert` | `alert` + color |
| `App.Ui.Breadcrumbs` | `breadcrumbs` | `breadcrumbs` |
| `App.Ui.Prose` | `prose`, `proseLg` | `prose` |
| `App.Ui.Form` | `textField`, … | `fieldset` + `input` / `textarea` (**Templates only**) |
| `App.Ui.Container` | `container` | `container` + width utilities |
| `App.Ui.TextTone` | `toneClass` | `text-base-content` opacities |
| `App.Ui.Picture` | `picture` | `<picture>` + responsive `srcset` ladder; slots and caps live in `Picture` and `Data.PhotoLadder`, never at a call site (see `docs/specs/2026-11-30-navigation-and-dashboard-seam.md` §6) |
| Templates | `renderPage`, `PageTemplate`, slots | page sections: `Landing`, `Hub`, `Editorial`, `Feed`, `Article`, `Schedule`, `Form`, `Notice` |

---

## 5. Pre-Ship UI Scorecard

1. [ ] Only ONE primary CTA on the screen.
2. [ ] Views use `App.Ui.Templates.renderPage` — **no `class_` or `class:`** (`make gate`).
3. [ ] At most one eyebrow per section.
4. [ ] Text contrast reviewed for WCAG AA.
5. [ ] Click targets meet 44×44px minimum.
6. [ ] Keyboard focus / ARIA on interactive elements.
7. [ ] Empty and error states handled via typed slots/primitives.
8. [ ] Muted text uses `App.Ui.TextTone` (or Daisy opacity utilities *inside* Templates) — no raw `text-base-content/N` in features.
9. [ ] The surface uses a `DESIGN.md` color (`primary`/`secondary`/`accent`/`error`) somewhere, not `base-*`/neutral only — an all-neutral surface is the bug this line exists to catch, not a style choice.
10. [ ] Any new full-width chrome (header/footer/banner) wraps its content in a
    container at the same width every page uses — in `App.Layout.Shell` the
    header and footer both use `container mx-auto px-4 max-w-6xl`; do not
    introduce a second page width for chrome.
