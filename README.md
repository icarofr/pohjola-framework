# Pohjola

> A North for your web applications.

[![Live Website](https://img.shields.io/badge/Live-pohjola.icaro.fr-059669?style=flat)](https://pohjola.icaro.fr)
[![PureScript](https://img.shields.io/badge/PureScript-0.15.16-1D222D?style=flat&logo=purescript&logoColor=white)](https://www.purescript.org)
[![Bun](https://img.shields.io/badge/Bun-1.4-000000?style=flat&logo=bun&logoColor=white)](https://bun.sh)
[![Solid](https://img.shields.io/badge/Solid-2.0-2C4F7C?style=flat)](https://www.solidjs.com)
[![Tailwind CSS](https://img.shields.io/badge/Tailwind_CSS-v4.0-06B6D4?style=flat&logo=tailwindcss&logoColor=white)](https://tailwindcss.com)

[![Licence](https://img.shields.io/badge/Licence-Apache-334155?style=flat)](LICENCE.md)

**Pohjola is an opinionated full-stack framework where routes, data decoding, errors, translations, and HTML share a single, unbroken compile-time model.** Built on **PureScript**, **Bun**, and **`purs-solid`**, it is designed around server-authoritative hypermedia: the server renders complete HTML and owns application state, and the browser hydrates that same tree.

The compiler is the contract, not developer discipline or code review: an inconsistent route, a missing translation, or unescaped HTML isn't a review comment — it's a compile error. Pohjola turns brittle architectural conventions into mechanically enforced invariants, which is what makes it a rigorous foundation for hypermedia apps in general — and, as a direct result, **the safest way to vibe code one**: a lot of what ships as an AI-assisted "framework" today is unsafe slop held together by convention alone, and a mechanical contract stops that kind of drift no matter whose hands are on the keyboard.

---

## The Seam Problem

Every serialisation step, unchecked template string, and ad-hoc JSON endpoint is a seam where contracts drift and silent bugs breed. In traditional Single-Page Applications (SPAs), teams duplicate domain state across two runtimes: a backend serving JSON and a client state machine reconstructing DOM trees from scratch.

When teams turn to traditional hypermedia (htmx, Django, Rails, PHP), they solve the state duplication problem but inherit a new vulnerability: **stringly-typed templates**. Broken URLs, missing form fields, typoed attributes, and escaping risks hide in raw strings until users encounter them in production.

Pohjola closes both seams.

---

## Hypermedia as the Engine of State (HATEOAS)

Pohjola embraces **Hypermedia as the Engine of Application State (HATEOAS)**, with a deliberate limit on how far it goes.

Instead of shipping a client runtime that parses JSON and maintains out-of-band state, the server returns self-contained, semantic HTML. `Data.Route.routeUrl` is a total function from a route value to an href, so every link is derived from the route model rather than written as a literal: a crawler, a `no-JS` client, and a middle-click all behave ([ADR-021](docs/adr/ADR-021-navigation-is-a-document-request.md)).

What Pohjola does *not* claim is server-driven client control. Once Datastar's SSE patching was retired ([ADR-017](docs/adr/ADR-017-retire-datastar.md)), the client owns rendering and the server owns data. Calling that HATEOAS would be generous; calling it "typed hypermedia" is accurate.

```text
Incoming Request -> PureScript Route Codec -> Typed Service -> Solid JSX -> Bun Response
                                                                          |
                                        Browser receives complete, semantic HTML
                                        and hydrates the very same tree
```

Navigation is a **document request**, not an app swap. The "instant" feel comes from a single nonced Speculation Rules block in the head that starts the next document request on hover intent — the request is unchanged, it just finds the response already in flight.

---

## One Model, Request to Browser

From incoming HTTP request down to emitted DOM, application-level shapes are checked by the PureScript compiler; runtime behavior, FFI, infrastructure, and application intent remain outside that guarantee:

```purescript
-- App.Page: two matches over the same route table.
-- `renderRoute` is what the browser hydrates; `pageRenderer` is what the
-- server calls. Both are total over `Route`, so a route that renders on the
-- server but cannot hydrate is not a representable state.

renderRoute :: Route -> Lang -> JSX
renderRoute route lang = case route of
  Home -> HomeView.renderHome lang
  About -> AboutView.renderAbout lang
  -- ...

pageRenderer :: Config -> RenderCtx -> Route -> Lang -> Aff (Either AppError JSX)
pageRenderer _cfg _ctx route lang = case route of
  Home -> HomePage.render lang
  About -> AboutPage.render lang
  -- ...
```

```purescript
-- Feature views fill template slots only (no class_ / class: / layout soup).
-- See src/App/Features/About/View.purs

renderAbout :: Lang -> JSX
renderAbout lang =
  renderPage lang About (Editorial (aboutSlots lang))
```

Feature logic lives in isolated domain modules. Asynchronous effects compose cleanly through `Aff`. Escaping lives at one boundary — Solid's value boundary — and `innerHTML` is banned in `src/` so that boundary cannot be punctured from a template.

---

## Architectural Highlights

### PureScript Type Safety
- **Totality and Exhaustive Matching:** The compiler rejects missing route handlers, forgotten dictionary translations, and unhandled failure branches.
- **No unescaped-HTML constructor:** text is escaped where it is written, and `innerHTML` fails `make gate`. `Solid.DOM.element` — the view layer's only untyped constructor — is allowlisted to three named modules (`App.Layout.Attrs`, `App.Layout.Head`, `App.Browser.BodyFace`), so the untyped surface is a count rather than a promise to be careful.
- **Errors as Values, Failures Contained:** I/O boundaries return `Either AppError a`; nothing is thrown into the wild. Runtime exceptions (socket errors, JS failures) are caught at one boundary and answered with a 500 — the process never crashes.

### One Renderer, Server to Browser
- **`purs-solid` on both sides:** the server renders `renderToString`, the browser hydrates `<body>` from the same tree, and `e2e/navigation.spec.js` asserts the hydration succeeds on every navigation.
- **No client router:** `Data.Route` is the only route table, and `App.Browser.Entry` parses the URL through the *same* total `parseRoute` the server uses.
- **MPA with prefetch warmth:** every click is a real document request; a nonced Speculation Rules block (`eagerness: "moderate"`) starts the request on hover, so the click lands in the prefetch cache.
- **Strict CSP:** `script-src 'nonce-<random>' 'self'` — no `unsafe-eval`, no `strict-dynamic`, no `unsafe-inline`. Pinned byte-exact in `test/ContractSpec.purs`.

### Buffered SSR on Bun
- **Native Bun Server Runtime:** Every response is one complete document rendered by `purs-solid` and served by `Bun.serve`; there is no streaming or fragment path to opt into.
- **Instant Hot Reload:** Fast file watcher and dev server restarts with `make dev`.
- **Zero-JS Resilience:** If JavaScript fails or is disabled, routes and forms use ordinary accessible HTML documents. The drawer and the menus open from a script that calls ui-sdk's controllers; what stays no-JS is the *content* — links and form fields are server markup — and the prefetch block is simply inert.

### Built for AI Agents: Zero-Drift by Construction
In loosely typed stacks, AI coding assistants frequently hallucinate missing properties, drop edge cases, forget localized translation keys, or produce inconsistent "utility soup" layouts.
- **Mechanical Logic Enforcement:** An agent cannot declare a route without completing its bidirectional codec, its `routeFacts` entry, both `App.Page` arms, and its dictionary entries for every language in `allLangs`.
- **Visual Drift Prevention (daisyUI + page templates):** Raw layout utility soup in views is forbidden — `class_` and `class:` are banned by name in feature views, so a view fills a typed slot record (`Landing`, `Hub`, `Editorial`, `Feed`, `Article`, `Schedule`, `Form`) and emits no styling of its own. `App.Ui.Templates` owns page chrome and section recipes on **daisyUI 5**. This limits structural drift; the type system does not guarantee pixels or intent.
- **Fast Guardrails:** `Policy.Contract` (`src/Policy/Contract.purs`) is the single source of truth. `make gate` (`Test.Gate`) enforces structural policy; `PolicySpec` (`make test`) adds reference-page archetypes; `ContractSpec` pins CSP, the document shape hydration depends on, and security headers.

---

## Architectural Trade-offs and Comparisons

Pohjola makes a deliberate architectural choice: the **PureScript application owns server-authoritative semantic hypermedia**, **feature code owns its async lifecycle**, and **PureScript unifies routing, decoding, errors, and rendering in one typed codebase**. The browser runs exactly one runner: the hydrated Solid tree the server already rendered.

### When Pohjola is the Right Fit
- **Request and response web applications** demanding ultra-fast initial render and low latency.
- **Content and dashboard platforms** requiring real semantic URLs, automated SEO, and pristine Core Web Vitals.
- **Systems demanding strict correctness**, typed failure handling, and bounded application-level failure modes.
- **Teams partnering with AI coding agents** that need the compiler to mechanically reject hallucinations.

**Not yet a fit:** commerce and SaaS platforms that need real user accounts. Auth, sessions, and CSRF protection are an accepted, fixed target design (`ADR-002`, `ADR-004`, `ADR-005`); `App.Auth` and `App.Users` implement the session and user layer, but no login UI or OAuth provider is wired — see `docs/GUARANTEES.md`.

### When to Choose an Alternative
- **Offline-first client applications** with complex local sync engines.
- **Heavy client-canvas applications** (for example Figma, Canva, or complex vector suites).
- **Projects reliant on massive React or Vue component libraries** over custom semantic design systems.

---

### Landscape Comparison

| Framework / Paradigm | Primary Optimisation | How Pohjola Compares |
|:---|:---|:---|
| **htmx / Hypermedia (Go, Django, Rails)** | Server-rendered HTML fragments driving client DOM updates without heavy SPA frameworks. | Pohjola reaches the same destination by a different road: navigation is an ordinary document request with no fragment transport at all, while typed ADTs, a single escaping boundary, and bidirectional route codecs reduce template, link, and XSS risk. |
| **IHP (Integrated Haskell Platform)** | Full-stack Haskell with built-in ORM, schema designer, and heavy Nix environment. | Pohjola provides pure typed functional SSR on the ultra-fast Bun runtime with standard npm access, avoiding heavy Nix tooling and GHC build overhead. |
| **Django / Rails / Laravel** | Batteries-included conventions (ORM, admin panel, built-in mailers). | Pohjola trades built-in framework magic for compile-time control over domain types, explicit effects, and escaped-by-construction rendering at typed boundaries. |
| **Next.js / SvelteKit / Nuxt** | Large npm ecosystem, client hydration, and hybrid meta-framework tooling. | Pohjola avoids hydration waterfall debt and runtime serialisation surprises: one tree, one route table, and a CSP with no `unsafe-eval`. |
| **Elm Architecture** | No runtime exceptions, total functions, a compiler that rejects invalid states outright. | Pohjola brings that same discipline to the server: exhaustive routes, translations, and `Either`-typed failures are compile-time facts, not test coverage — while the request lifecycle stays server-side via `Aff`. |
| **Gleam / BEAM (Phoenix)** | Actor concurrency, fault-tolerant supervision, and distributed clustering. | Pohjola brings functional type safety directly to the Bun runtime, with seamless access to modern web tooling and npm dependencies. |

---

## Proof in this Repo (Enforced Invariants)

Pohjola's guarantees are not documentation conventions. They are mechanically verified on every commit:

- [x] **No unsafe code paths**: general-purpose unescaped-HTML constructors (`innerHTML`), force-unwrapping, and unsafe casts are forbidden in `src/` (`make gate` via `Policy.Contract`).
- [x] **Errors as Values**: Async data boundaries strictly return `Aff (Either AppError a)`.
- [x] **Contained Runtime Exceptions**: Socket errors and JS failures are caught at one boundary and answered with a 500 — never a process crash (`make test`).
- [x] **Scrutinized FFI Floor**: Foreign JavaScript imports are restricted to the allowlisted modules in `Policy.Contract` (the shell's task queue, the disclosure reader, and the Bun/SQL adapters).
- [x] **Pinned Security Policy (CSP)**: `script-src 'nonce-<random>' 'self'`, verified byte-exact in `test/ContractSpec.purs`.
- [x] **One renderer**: the server and the browser share `App.Page.renderRoute`; hydration agreement is an e2e assertion, not a hope.
- [x] **UI Archetype Policy**: `make gate` requires `Templates.Render` in every View; `class_` and `class:` are banned there too (`Policy.Contract` + `Test.Gate`).
- [x] **Total multilingual routing**: Derived via `routing-duplex`; missing translations or routes fail at compile time (`allLangs`: En, Fr, Pt).
- [x] **Agent evals**: `make eval EVAL=10-ui-archetypes CHECK=1` (and matching evals for page/chrome/UI) after convention changes.

> For an in-depth breakdown of guarantees, see [`docs/GUARANTEES.md`](docs/GUARANTEES.md).

---

## Quickstart

### Prerequisites
- [Bun](https://bun.sh)
- [PureScript](https://www.purescript.org/)
- [Spago](https://github.com/purescript/spago)

```bash
# 1. Clone the repository
git clone https://github.com/icarofr/pohjola-framework.git
cd pohjola-framework

# 2. Install dependencies, compile the stylesheet, and bundle the client
make deps

# 3. Start development environment with live reload
# (scripts/dev.js — one supervisor: bind-loop port, CSS file, live-reload)
make dev
```

Visit [`http://localhost:3000/en`](http://localhost:3000/en) locally, or view the live deployment at [`https://pohjola.icaro.fr`](https://pohjola.icaro.fr).

### Development Commands

| Command | Description |
|:---|:---|
| `make dev` | Local development — one supervisor, bind from 3000 upward, live-reload |
| `make run` | Production-like — full `make build` then bundled server (CI/e2e parity) |
| `make watch` | Same watchers as `make dev`, no server |
| `make css` | One-shot Tailwind compile + embed (rarely needed — `make dev`/`make run` include this) |
| `make client` | Bundle `App.Browser.Entry` into `static/assets/js/client.js` |

---

## Verification and Quality Gates

Policy is defined once in [`src/Policy/Contract.purs`](src/Policy/Contract.purs) (ADR-013):

| Tier | Command | What it checks |
|:---|:---|:---|
| Structural (fast) | `make gate` | `Test.Gate` — banned unsafe imports, FFI allowlist, content firewall, closed Ui/Templates, feature-view contract, the document shape, and the two untyped surfaces (`script` elements, `Solid.DOM.element`) as allowlists |
| Design | `make design-policy` | Generator/`App.Ui` boundary + compiled CSS primary token |
| Behavioral | `make test` | `PolicySpec` (reference pages) + `ContractSpec` (CSP, document shape, prefetch, security headers) |
| Browser | `make test/e2e` | Playwright: navigation, hydration, prefetch, no-JS, i18n, forms, theme, assets |
| Evidence | `make verify` | Builds, spawns the bundle, drives real Chrome, and prints the ADR-017/021 claims as JSON (one script, hydrated, nonced rules, cache policy, theme across a navigation, Escape on the drawer). Exits non-zero on any console or page error, so a green run is the proof |

```bash
# Structural policy from Policy.Contract (build + Test.Gate)
make gate

# Unit, property, PolicySpec, and ContractSpec tests
make test

# Cheap policy and formatting checks
make fast

# Complete local validation (gate, design-policy, build, test, assets, format)
make check                 # equivalent to make full

# Integration tests against test containers
make test/integration

# Full end-to-end browser test suite (Playwright)
make test/e2e

# Canonical CI-equivalent validation (integration/E2E remain separate)
make ci-equivalent

# Evidence run: measure the ADR-017/ADR-021 claims in real Chrome, as JSON
make verify
```

`make check`/`make full` covers the local gate, design policy, build, unit tests, asset verification, and formatting. It is not complete CI when integration and E2E jobs are required; run `make test/integration` and `make test/e2e` separately.

---

## Documentation

- **Navigation and the dashboard seam:** [`docs/specs/2026-11-30-navigation-and-dashboard-seam.md`](docs/specs/2026-11-30-navigation-and-dashboard-seam.md)
- **Architecture and Philosophy:** [`docs/conventions/adding-pages.md`](docs/conventions/adding-pages.md)
- **Data Layer and Fetching:** [`docs/conventions/data-layer.md`](docs/conventions/data-layer.md)
- **Forms and Same-Origin Checking:** [`docs/conventions/forms.md`](docs/conventions/forms.md)
- **Chrome, templates, and the shell:** [`docs/conventions/chrome-checklist.md`](docs/conventions/chrome-checklist.md)
- **Server, caching, and CSP:** [`docs/conventions/server.md`](docs/conventions/server.md)
- **Strict Invariant Guarantees:** [`docs/GUARANTEES.md`](docs/GUARANTEES.md)
- **Agent Guide and Safety Floor:** [`AGENTS.md`](AGENTS.md)

---

## Licence

Distributed under the [Apache Licence](LICENCE.md).
