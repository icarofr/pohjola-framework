# ADR-001: Hand-rolled Html ADT, not Halogen/Smolder/Flame

**Status:** Accepted
**Date:** 2026-08

## ADR-017 amendment (2026-11-30) — the ADT is gone; its guarantee moved

`App.Html` is **deleted**. It had already stopped owning a renderer: it was a
190-line builder keeping the `el "div" [ class_ "x" ] [ text "hi" ]` vocabulary
the ported templates were written in, compiling each call to a Solid `JSX` node.
Its last job was to be a second vocabulary, and that is the part that cost more
than it paid — a module could import `el` and skip the typed element index, and
the escaping question came back at review time for markup that was already
supposed to be settled.

Every module now emits typed `Solid.DOM.HTML` directly — `H.div { class: … } [
text … ]` — with `DOM.HTML.Indexed` constructors for `input`/`form`/`button`
attributes. There is no second interpreter, no second escaping pass, no
`Html -> String`, and no shim import for a reviewer to audit.

The decision this ADR actually protects — *the tree has exactly one escaping
boundary, and no constructor punches through it* — is now enforced in two
places instead of one:

| Then | Now |
|---|---|
| closed ADT; `render` escapes structurally | Solid's value boundary; a `String` child is escaped, never parsed |
| no unescaped-HTML constructor in the type | the unescaped-HTML prop is a **banned substring** in `src/` |
| `Doctype` was a constructor | the shell (`App.Layout.Document`) owns the doctype; a page cannot emit one |
| `<script>`/`<style>` unescaped-text context in `render` | only `App.Layout.Head` may construct a script element (`Policy.scriptAllowlist`) |

What died with the ADT: the streamed partial-document path (there are no
fragments any more, so nothing needs to concatenate opening tags) and the
"no VDOM, no hydration" consequence — the whole document is now one Solid tree
that the browser hydrates (ADR-017).

## Context

The server needs to produce HTML as `String` for SSR. Options evaluated:

- **Halogen** — component framework with VDOM, effects, lifecycle. Designed
  for client-side SPAs; SSR is not first-class. Wrong shape for an SSR MPA
  where Alpine owns interactivity.
- **Smolder** (`bodil/purescript-smolder`) — markup DSL, the closest
  off-the-shelf match. Effectively unmaintained ("low maintenance mode" per
  the author). Adopting it means owning an orphaned dependency.
- **Flame** — actively maintained Elm-architecture framework with SSR.
  Imposes its update/view architecture on the whole app; interactivity here
  is Alpine's job, not a PS VDOM's.
- **Deku** — FRP UI framework; a different programming model entirely.

## Decision

A closed sum type (`Doctype | Element | Text | Fragment | Empty`) with
`render :: Html -> String`. Escaping is structural: `text` escapes in normal
HTML content, while `<script>` and `<style>` use the HTML specification's
unescaped-text context. `doctype` is the only way to emit a document type
declaration. There is no general-purpose unescaped HTML constructor.

Inline SVG is built with the same `el` tree as the rest of the document.
JSON-LD remains domain-escaped before entering a script element
(`escapeJson`, including `\\u003c` for `<`).

## Consequences

- The module is auditable in one read — the point, for a starter.
- The former general-purpose escape hatch is gone; the gate and ContractSpec
  reject `raw`/`Raw` source words entirely.
- No component model, no VDOM, no hydration: the SSR/Alpine split stays clean.
- The streaming shell still concatenates controlled opening tags because a
  partial document cannot be represented by an auto-closing `el`; interpolated
  attribute values are escaped explicitly.
- Accepted cost: attribute strings aren't type-checked against tag names.
- Known perf ceiling: `escape` does sequential `replaceAll` passes.
  Correctness is fine; optimise only if SSR throughput demands it.
- Do not re-propose replacing this module without a new ADR addressing the
  evaluation above.
