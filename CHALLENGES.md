# Challenges

Review of the route-policy, Alpine, Bun streaming, FFI allowlist, and
documentation additions on `research`.

## High

### Streaming responses do not vary on the Alpine request header

`src/App/Server.purs:202-206` creates streamed responses without
`Vary: x-alpine-request`. The same URL can return a complete document or a
fragment depending on the request header (`src/App/Main.purs:135-145`). A
shared HTTP cache can therefore serve the full streamed response to a fragment
request.

Direct probing confirmed that `/en/posts` has no `Vary` header, while ordinary
full and fragment responses such as `/en/about` do.

**Challenge:** add `Vary: x-alpine-request` to streamed responses and cover the
full-page/fragment header variants in an HTTP test.

## Medium

### Fragment protocol documentation disagrees with the implementation

`src/App/Main.purs:232-234` treats the header and `?_frag=1` query parameter as
an OR condition. The comments in `src/App/Alpine.purs`,
`docs/conventions/server.md`, and the Bun ADR describe AND semantics.

**Challenge:** choose one protocol, make the implementation and documentation
agree, and test all header/query combinations.

### The `Expr` abstraction does not constrain all generated JavaScript

`src/App/Alpine.purs:93-139` accepts arbitrary strings as flag names. A future
caller could inject expression syntax through a value presented as an
identifier. The current callers use constants, but Guarantee 12a claims a
stronger boundary than the API provides.

**Challenge:** use a closed flag/identifier type or validate names before
rendering them; otherwise narrow the guarantee.

### `buttonLink` bypasses route-aware navigation

`src/App/Ui/Button.purs:28-37` always emits `x-target.push` and hover
prefetching. It does not use `navigationFor`, unlike `spaLink`. A future
`FullDocument` browser-island route could therefore still be swapped into
`#content` through a styled internal button.

**Challenge:** make internal button links route-typed and delegate to
`spaLink`, keeping external links separate.

### New navigation and route-policy behavior is under-tested

All current routes are `Fragment`, so the `FullDocument` path is not exercised.
There are also no direct tests for `policyFor`, streamed response headers, or
cache-key separation.

**Challenge:** add contract tests for `FullDocument`, policy assignments,
streaming headers, dynamic cache keys, and fragment handling.

### The FFI allowlist split is not one consistently enforced contract

The Makefile defines server and browser lists, but `test/ContractSpec.purs`
still hardcodes only the four server modules, and
`docs/ffi-taming-guide.md:60-64` still instructs contributors to edit the old
union variable directly. The browser-list emptiness and ADR ordering are not
mechanically asserted.

**Challenge:** establish one authoritative registration/checking path and
update the guide and tests to distinguish server and browser FFI.

## Low

### Distribution ADR references a nonexistent command

`docs/adr/ADR-011-distribution-model.md:23` refers to `make new-app`, but the
repository provides `make new-feature` only.

**Challenge:** correct the ADR or add the documented command.

### RoutePolicy is described as reusable but imports a concrete feature

`src/App/RoutePolicy.purs` imports `App.Features.Posts.Page`, while
`docs/adr/ADR-011-distribution-model.md` describes `App.RoutePolicy` as reusable
infrastructure.

**Challenge:** either label RoutePolicy as application-specific or decouple
feature stream wiring from the reusable policy layer.

### Generated research artifacts pollute the working tree

The working tree contains roughly 251 untracked generated paths under
`research/next.js`, including `node_modules`, build output, and snapshot output.

**Challenge:** ignore or clean generated artifacts before packaging or review.

## Validation

- `make check`: passed
- Unit/property/contract tests: 168/168 passed
- Playwright: 35/35 passed
- Integration tests: not run because Docker is unavailable
