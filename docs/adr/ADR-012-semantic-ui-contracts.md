# ADR-012: Semantic UI contracts (DaisyUI + page templates)

**Status:** Accepted  
**Date:** 2026-08-30  
**Amended:** 2026-08-31 — live pages use `App.Ui.Templates`; removed Layout blueprints and shadcn registry ingest.

## Context

ADR-008 defined file-structure seams (`Features/Components/`, `App.Ui/`,
`Container`, `TextTone`). Feature views still accumulated Tailwind utility
soup because only **one** styling dimension had mechanical enforcement.

Research (StyleX ergonomics, then a shadcn registry POC) argued for:

1. **Semantic contracts** that shrink valid choices (roles, not raw tokens).
2. **Mechanical enforcement** so hallucinated classes fail a check, not a review.
3. **Typed page APIs** — records in, HTML out — so agents compose rather than invent layout.

DaisyUI is the **component vocabulary** inside `App.Ui` / Templates; it is not
the contract itself. The contract is: feature modules never emit a class string
— neither as `class_` nor as the `class:` prop — so there is no second spelling
of the ban to slip past.

## Decision

### UI seams (all class strings live here)

| Seam | Location | Agent-facing API |
|---|---|---|
| Primitives | `App.Ui.*` | Used inside Templates only |
| Page templates | `App.Ui.Templates.*` | `renderPage` + `PageTemplate` slot records |
| Markers | `App.Ui.Templates.Contract` | `data-template="…"` constants |
| Semantic tokens | `App.Ui.TextTone` | `toneClass` (feature opacity ban) |

Feature `View.purs` and `Components/*.purs` **must not** call `class_`, **must
not** pass `class:` when they do assemble a typed element, and must not assemble
DaisyUI/Tailwind class strings. They pass localized strings and routes into
template slot records only.

The second half of that sentence is not decoration. Once features emit
`Solid.DOM.HTML` directly (ADR-017's last step), `class:` became reachable
without importing anything — `H.div { class: "p-4" }` needs no primitive. The
scanner bans the substring, not the import, so the rule survives the change in
how markup is spelled.

### DaisyUI's role

- DaisyUI semantic classes (`btn`, `card`, `badge`, `hero`, `navbar`, …) are
  used **only** inside Templates and `App.Ui` primitives.
- `css/input.css` defines Daisy themes `pohjola` / `pohjola-dark` from
  `DESIGN.md` tokens. `scripts/verify-theme.js` fails if compiled CSS omits
  primary `#047857`.
- **Closed Ui surface:** new `App.Ui` primitives or `App.Ui.Templates` modules fail
  `make gate` unless added to `Policy.Contract` (ADR-013).
- **No parallel design app:** production UI is PureScript-only. A shadcn POC
  may live under optional local `research/` as evidence; it is not a build or gate input.
  DaisyUI reference: `vendor/daisyui` git submodule.

### Reference feature implementations

| Pattern | Exemplar | Template |
|---|---|---|
| Landing | `Home/View.purs` | `Landing` |
| Hub / links | `Guarantees/View.purs` | `Hub` |
| Editorial | `About/View.purs` | `Editorial` |
| List | none in the tree — `Feed.purs` is the reference | `Feed` |
| Article detail | none in the tree — `Article.purs` is the reference | `Article` |
| Fixtures / schedule | none in the tree — `Schedule.purs` is the reference | `Schedule` |

*(Table corrected by ADR-017's pass: the `Contact`/`Posts`/`Fixtures` features
this ADR originally cited were removed from the framework, so the inner-page
rows now name a real exemplar or say plainly that the template is the
reference.)*

### Enforcement ladder

| Level | Mechanism | What it covers |
|---|---|---|
| Compiler | Closed ADTs (`PageTemplate`, `ButtonVariant`, slot records) | Invalid shapes |
| `Policy.Contract` | Typed structural policy lists | FFI, banned fns, feature-view forbidden patterns, closed Ui/Templates |
| `make gate` | `Test.Gate` | Fast structural checks |
| `make test` | `PolicySpec`, `TemplateContractSpec`, `ShellSpec` | Markers, reference pages, shell |
| `make design-policy` | generator + `verify-theme.js` | Scaffold boundary + CSS primary |
| `ContractSpec` | CSP (nonce + `'self'`, no `unsafe-eval`), document shape, security headers | Security / runtime |

### Explicit non-goals

- Automated pixel/screenshot regression is not yet in CI.
- Navbar theme switcher is optional future chrome (not required by this ADR).

## Consequences

- **Agent loop**: a feature view with `class_` fails `make gate`; repair is
  "pick a `PageTemplate` and fill slots."
- **Generator** scaffolds Editorial / Feed via `renderPage`, not primitive soup.
- **ADR-008** remains the file-structure ADR; this ADR owns styling contracts.

## Related

- ADR-008 — component file structure
- `docs/conventions/design-system.md`
- `llms.txt` — compact agent rules
- `docs/specs/2026-08-30-ui-blueprint-recipe.md`
