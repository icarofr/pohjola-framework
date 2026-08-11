# ADR-012: Keep one central I18n Dictionary — per-feature slices rejected

**Status:** Accepted (rejection recorded)
**Date:** 2026-08-11

## Context

`Data.I18n` holds one `Dictionary` record type with nested per-area records
(`common`, `nav`, `hero`, `services`, `posts`, …) and one value per language.
Guarantee 7 rests on this shape: both languages inhabit the same record type, so
a key missing from either is a compile error.

The cost is that every feature widens a shared type. Adding a data-backed
feature means three edits in one central file — the type, the `en` value, the
`fr` value — on top of the feature's own directory. At 353 lines it is a file
every feature branch touches, which is a merge-conflict magnet and means "add a
model" is never purely additive.

Per-feature dictionary slices were proposed as the fix and evaluated here.

## Options considered

### 1. Status quo — one central `Dictionary` (chosen)

Already sliced *by area* inside one module. Central edits remain.

### 2. Central composition of feature-owned slices

`Data.I18n` imports `App.Features.Posts.I18n` and composes the slices into
`Dictionary`.

**Fatal:** inverts the dependency direction. `Data.*` would depend on
`App.Features.*` while feature views already import `Data.I18n` for `dict` — a
module cycle. Rejected on compilation grounds, not taste.

### 3. Feature-owned slices consumed directly by feature views

Each feature exports its own `postsDict :: Lang -> PostsDict`; its views import
that instead of reaching through the central `dict`. `Data.I18n` keeps only
shared copy (`common`, `nav`). No cycle: features import their own slice, and
nothing central imports features.

This is the only technically sound version of the proposal.

## Decision

**Keep the central dictionary. Reject option 3 for now.**

Option 3 works and would make feature copy purely additive. It was still
rejected, on these grounds:

- **The benefit is team-shaped, and this is a solo project.** Its main payoff is
  fewer merge conflicts on a shared file. With one developer there are no
  concurrent feature branches to conflict.
- **It buys no new compile-time guarantee.** Guarantee 7 is preserved either
  way, as long as each slice keeps one record type across both languages. The
  change trades edit locality for edit locality; it does not make anything newly
  impossible.
- **It creates two ways to reach copy.** `common`/`nav` centrally, feature text
  locally. Every future question of "where does this string live?" needs a rule,
  and rules without enforcement are the thing this repository deletes on sight.
- **The file is not actually the pain.** The maintainability problem identified
  in review was `App.Main`'s dispatch tree, which was compiler-invisible. The
  dictionary's central edits are *compiler-forced* — the build tells you exactly
  what is missing in both languages. Forced edits are friction, not risk, and
  the two should not be traded at the same price.

## Consequences

- Adding a feature still means three edits in `Data.I18n`. Accepted, and
  documented in `docs/conventions/generators.md`.
- Guarantee 7 stays exactly as stated.
- **Revisit when either:** a second developer works on features concurrently, or
  `Data/I18n.purs` exceeds roughly 600 lines. At that size the file stops being
  readable in one pass, which is the point where locality starts to outweigh
  having a single place to look.
- If revisited, implement option 3. Option 2 is not available at any project
  size — it does not compile.
