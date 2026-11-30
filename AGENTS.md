# Pohjola — Agent Guide

PureScript 0.15.16 + Bun SSR **multi-page app** (ADR-021). `purs-solid` renders every document on the server and `App.Browser.Entry` hydrates the same tree in the browser. There is no client router: a click is a real document request, and the perceived speed comes from one nonced Speculation Rules block (`App.Layout.Prefetch`).

## Safety floor
- dist/ public static; dist-server/ private bundle
- No unescaped-HTML constructor: `innerHTML` is banned in `src/` (`Policy.Contract.bannedSubstrings`, ADR-017). Build markup with typed `Solid.DOM.HTML` (`H.div { class: … } [ text … ]`). Every template, primitive, and feature view emits `JSX` this way; there is no string-tag shim left in the tree, so a view has no second vocabulary to drift into. Interactivity is a typed signal in `App.Layout.Shell`, or a platform mechanism (a checkbox, `<details>`, Invoker Commands) — never a hand-written `onclick` string, and never a behavior library the server cannot import (ADR-019/023).
- FFI: `Policy.Contract.ffiAllowlist`. Extend `App.Bun` for new Bun primitives; do not add a module without ADR-003.
- make gate = Policy.Law catalog needles + Policy.Contract scans. No class_ or class: in Features. Every View.purs imports App.Ui.Templates.Render.
- CSP pinned in ContractSpec: `script-src 'nonce-…' 'self'`. No `unsafe-eval`, no `strict-dynamic`, no `unsafe-inline`. Do not widen it.
- Do not implement ADR-010 (withdrawn by ADR-017). App.Auth (ADR-002, Lucia session pattern) and App.Users (users + oauth_accounts tables) are implemented — no login UI or OAuth provider wired yet. Do not wire requireAuth into a mutating route without `App.Server.sameOriginOk` (ADR-005) — see GUARANTEES.md.
- Licence: Apache 2.0 (spirit: `LICENCE.md`). Do not paste private app names into this public tree.

## Commands
make deps | make dev | make gate | make test | make check | make client
make test/e2e                       # spawns its own server on a proved-free port
make verify                         # real Chrome, prints the ADR claims as JSON
make new-feature NAME=X WIRE=1 [CHROME=1] [TYPE=data]
make eval EVAL=01-add-page          # prompt
make eval EVAL=01-add-page CHECK=1  # assertions

## One architecture
- Client entry: `App.Browser.Entry` — parses `location.pathname` with `Data.Route.parseRoute`, hydrates `<body>` with `App.Layout.Shell`.
- Document: `App.Layout.Document` (skeleton + head) wrapping `App.Layout.Shell` (chrome + `#content`).
- Route → view seam: `App.Page` has **two** total matches over `Route`:
  - `renderRoute :: Route -> Lang -> JSX` — pure; the browser hydrates this.
  - `pageRenderer :: Config -> RenderCtx -> Route -> Lang -> Aff (Either AppError JSX)` — the server's; static routes are `pure (Right (view lang))`.
  Both must gain an arm together or nothing compiles. `make new-feature WIRE=1` wires both.
- Page body: `App.Ui.Templates.Render.renderPage lang route template`
- Static feature: Page.purs (staticPage) + View.purs (slots). Data: + Types + Service.
- Copy: Data.I18n Dictionary, every allLangs. Chrome labels from dict, not hardcoded.
- Errors: Either AppError. Forms: App.Form decode + Form PageTemplate for UI.
- Document-level state (e.g. `FormStatus` banners) belongs to the shell, not to a page renderer signature. Render it in `siteShell`, re-derive it in `App.Browser.Entry` from `?status=` so the hydrating tree matches.

## Task → one doc
| Task | Doc |
| add page | docs/specs/2026-08-31-page-architectures.md then make new-feature |
| navigation / prefetch / hydration | docs/specs/2026-11-30-navigation-and-dashboard-seam.md |
| chrome / shell | docs/conventions/chrome-checklist.md |
| colors / visual polish | DESIGN.md (tokens, elevation levels) + docs/conventions/design-system.md (scorecard) |
| behavior (drawer, menus, native dialog) | docs/adr/ADR-019-ui-sdk-behaviors.md |
| FFI | docs/ffi-taming-guide.md |
| forms | docs/conventions/forms.md |
| tests | docs/conventions/testing-recipes.md |
| deploy / caching / CSP | docs/conventions/server.md |
| new language | docs/conventions/adding-a-language.md |
| claims | docs/GUARANTEES.md |
| auth | docs/conventions/auth-lucia-arctic.md (pattern) + docs/adr/ADR-002-auth-shape.md (decision) — App.Auth implemented; CSRF (ADR-005) is `sameOriginOk`; don't wire requireAuth without it |

Skip docs/SETUP.md unless a human asks. Exemplars: Home (Landing) and About (Editorial). No data-backed exemplar currently exists in the tree — don't point an agent at a file that isn't there. Grep the static exemplars before README samples.

## Verify
make gate after the first compile. make test if you touched the view layer, hydration, cache, forms, templates, or Main. make check before commit.
Touched `App.Ui.Templates/*`, `App.Layout/Shell.purs`, `App.Browser/*`, or a feature `View.purs`'s visual output: render the changed route(s) and screenshot before calling it done — `make gate`/`make test` never render a page, so a broken dropdown, a layout regression, or a hydration mismatch passes them silently. `make test/e2e` drives real Chromium through `playwright.config.js`, spawning its own server on a port it proved free (`E2E_USE_RUNNING=1 BASE_URL=…` to measure one already up).
`make verify` is the evidence run: it builds, spawns the bundle on a proven origin, drives real Chrome, and prints the ADR-017/ADR-021 claims as JSON. It exits non-zero on any console/page error, so a green run is the evidence — not a log to skim. Use it when a claim about hydration, prefetch, or cache policy needs proof rather than an assertion. To measure a server someone else is running, set `VERIFY_USE_RUNNING=1 BASE_URL=…` (`BASE_URL` alone is always set by the Makefile and is not a signal that a server exists).
When the verify method is unclear, ask.

## Evals
After a convention change, run the matching eval CHECK=1 (01 page, 11 chrome, 12 UI, 10 archetypes).

## Agent skills

### Issue tracker

Markdown files under `.scratch/<feature-slug>/` (no GitHub Issues — `gh` isn't assumed available). See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context layout (`CONTEXT.md` + `docs/adr/` at the repo root). See `docs/agents/domain.md`.
