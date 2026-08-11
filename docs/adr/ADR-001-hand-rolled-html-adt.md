# ADR-001: Hand-rolled Html ADT, not Halogen/Smolder/Flame

**Status:** Accepted
**Date:** 2026-08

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

## Why PureScript at all, and not Haskell

This ADR chose a hand-rolled ADT over PureScript's client frameworks, but it
never recorded the decision one level up: why PureScript rather than Haskell.
That omission mattered, because on the evidence Haskell is the stronger choice
for what this repository currently *is*.

The honest comparison for an SSR MPA:

- **Haskell would be less code on more mature foundations.** Servant or Yesod
  plus Lucid/blaze-html covers typed routing and an HTML DSL that have been
  load-bearing in production for over a decade. Much of `App.Html`,
  `Data.Route`'s plumbing, and the server layer would not need to exist.
- **What Haskell costs us is the JavaScript runtime.** No `Bun.serve`, no
  Bun-native `escapeHTML`/`XML`/`SQL`, no single-binary Bun deploy, and — most
  importantly — no path to running the same language, types, and codecs in the
  browser.

That last point is the load-bearing reason, and it is the only one that
survives scrutiny. PureScript is chosen because the browser is expected to run
first-party application code eventually: ADR-010 (browser islands) exists
precisely because a feature is anticipated that needs typed browser logic
sharing domain types and codecs with the server. Haskell reaches the browser
only through GHCJS/Asterius-class tooling, which is a heavier bet than the
server-side maturity gain is worth.

**The condition on this decision, stated plainly:** if first-party browser
PureScript is never actually shipped — if ADR-010 is ultimately rejected and
Alpine remains the whole client story — then this rationale expires, and
Haskell + Servant + Lucid becomes the better-argued stack for a project of this
shape. That is a real possibility, not a rhetorical hedge. Anyone revisiting
the language choice should test that condition first rather than re-litigating
the `Html` ADT.

Not chosen, and why:

- **Gleam + Lustre** — Lustre is TEA with SSR and server components, which is a
  genuinely good fit for a client-first app. But its central bet (the browser
  owns state) is the inverse of this project's (the server owns state), and
  Gleam has no typeclasses, so `DecodeJson`, `Monoid Html`, and
  `Generic`-derived bidirectional routing all become explicit wiring or
  codegen. Adopting it would mean building a different framework, not this one
  more cheaply.
- **Halogen** — mature, but SPA-first and heavy for server rendering.
- **Deku** — has `deku-ssr`, but a small maintainer base. For bedrock, ~250
  auditable lines we own is a lower risk than a dependency we would not read.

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
