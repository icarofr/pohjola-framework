# Alpine contracts — typed attribute seams

Alpine attributes are typed constructors in `App.Alpine`, and Alpine
*expressions* are a type (`Expr`) whose constructor is unexported. Two rules,
two enforcement mechanisms:

- **Attribute names** — only `App.Alpine` may build them. Enforced by
  ContractSpec (filesystem scan for `attr "x-"`, `attr "@"`, `attr ":"`,
  `flag "x-"` outside that module).
- **Expression payloads** — cannot be written by hand at all. Enforced by the
  compiler: handlers take `Expr`, and only the builders in `App.Alpine` produce
  one. A string literal where an `Expr` is expected is a type error.

The second rule exists because Alpine attribute values are JavaScript. While
they were `String`, a typo in `"menuOpen = fasle"` compiled and failed in the
browser, with Playwright as the only net — the one place in this stack where the
compiler could not see a runtime error.

## The contract surface

Three constants bind the server-fragment layer to the Alpine AJAX layer:

- **`contentTarget`** — the DOM ID Alpine swaps on navigation (`"content"`).
  Pinned by ContractSpec: every rendered page must contain it.
- **`alpineRequestHeader`** — the request header signalling AJAX navigation
  (`"x-alpine-request"`). The server checks it (AND `?_frag=1`) to return a
  fragment. Responses carry `Vary: x-alpine-request` so caches split full
  pages from fragments.
- **`data-page-title`** — attribute on fragment responses. The inline head
  scripts read it to sync the document title on navigation. ContractSpec
  pins its presence in rendered output.

If you rename any of these, grep the whole repo: `App.Alpine`, `Main.purs`,
`Layout/Page.purs`, and the inline head scripts all participate.

## Typed constructors

Every Alpine attribute is a named constructor in `App.Alpine`:

### Attributes

| Constructor | Produces | Use for |
|---|---|---|
| `xDataFlag name b` | `x-data="{ name: b }"` | Component scope with one boolean flag |
| `xShowFlag name` | `x-show="name"` | Visible while the flag is true |
| `xShowNotFlag name` | `x-show="!name"` | Visible while the flag is false |
| `ariaExpandedFlag name` | `:aria-expanded="name.toString()"` | ARIA state tied to the same flag |
| `xCloak` | `x-cloak` | Hide until Alpine initializes |
| `xSync` | `x-sync` | Cross-component state sync |
| `xTargetPush id` | `x-target.push="id"` | AJAX swap target (DOM ID) |
| `xAutofocus` | `x-autofocus` | Focus management |
| `prefetchHover` | `@mouseenter="fetch(…)"` | Hover prefetch (baked-in) |

### Handlers — each takes an `Expr`, never a `String`

| Constructor | Produces |
|---|---|
| `onClick e` | `@click="…"` |
| `onClickOutside e` | `@click.outside="…"` |
| `onKeydownEscapeWindow e` | `@keydown.escape.window="…"` |
| `onMouseenter e` | `@mouseenter="…"` |

### Expression builders — the only sources of `Expr`

| Builder | Produces |
|---|---|
| `setFlag name b` | `name = true` / `name = false` |
| `toggleFlag name` | `name = !name` |
| `themeToggle` | flips the `dark` class on `<html>` and persists it |

So a mobile menu button is `onClick (toggleFlag "menuOpen")`, and its panel is
`xShowFlag "menuOpen"` with `onClickOutside (setFlag "menuOpen" false)`.

**To add a new interaction:** add a builder to `App.Alpine` and an assertion in
ContractSpec's "generated expressions" block. There is deliberately no escape
hatch — the same decision the `Html` ADT makes about unescaped HTML (ADR-001).
If a needed interaction cannot be expressed as a named builder, that is a signal
the behavior belongs on the server or behind an ADR-010 island, not that the
seam needs loosening.

## SPA navigation

- **`spaLink`** — for a `Fragment` route, bakes `x-target.push` +
  `prefetchHover` + real href. The prefetch sends `alpineRequestHeader` so the
  server returns a fragment the browser caches; the click hits cache with zero
  round-trip. Degrades to a normal `<a>` without JS.
- **`spaLink` is route-aware.** For a route whose `Data.Route.navigationFor` is
  `FullDocument` it emits a plain anchor — no swap target, no fragment prefetch.
  The router likewise refuses to serve such a route as a fragment even if asked
  (`?_frag=1`). This is what lets a route own browser state with a mount/dispose
  lifecycle (ADR-010) without every existing link having to know about it.
- **Language toggles are plain anchors** — `<html lang>`, canonical/hreflang,
  and head metadata require a full reload. See `Layout/Header.purs` module
  header.
- **`renderFragment`** — shared fragment builder (`Page.purs` + `Main.purs`).
  Fragments never stream (small, already fast).

## Scopes

One `x-data` per component, one concern per scope. `xDataFlag` holds exactly one
boolean, which is the intended ceiling: once a scope needs several fields that
must agree with each other, you have a state machine, and Alpine flags are the
wrong representation. Move the work to the server, or promote the region to an
ADR-010 island. See GUARANTEES § "When this stack is the wrong choice".
