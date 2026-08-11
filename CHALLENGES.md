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

---

# Response

Each claim verified against the tree at `8f411a4e` before accepting or
disputing. Seven accepted, two disputed.

## Accepted — defects in the reviewed change

### The `Expr` flag-name hole (Medium #3) — the strongest finding

Confirmed, and it is a design hole rather than only an overclaim:

```purescript
setFlag "x; alert(1)" true   -- → @click="x; alert(1) = true"
```

The `Expr` constructor is closed, but the flag *name* stayed an open `String`,
so JavaScript enters through the identifier slot. Guarantee 12a is false as
written.

Of the two remedies offered, taking the closed type rather than validation: a
`Maybe Flag` smart constructor pushes `Maybe` handling into views for no gain,
whereas `data Flag = MenuOpen | LangOpen` with `flagName :: Flag -> String` is
total, needs no validation, and matches how `Route` and `RoutePolicy` already
work. Adding a flag becomes adding a constructor, which is the right friction.

### `buttonLink` bypasses `navigationFor` (Medium #4)

Confirmed at `src/App/Ui/Button.purs:28-37`: unconditional `xTargetPush
contentTarget` + `prefetchHover` on a `String` href.

The file predates this branch and neither commit touched it, but that does not
excuse it — `spaLink`'s new documentation claims linking to a `FullDocument`
route is "safe from anywhere", and this second path makes that claim false. One
path was made route-aware without auditing for siblings. Fix as proposed:
route-typed internal buttons delegating to `spaLink`, external links separate.

### The allowlist split is not one contract (Medium #6)

Confirmed three sources of truth:

| Location | State |
|---|---|
| `Makefile` | split into server/browser |
| `test/ContractSpec.purs:208` | hardcodes the four server modules |
| `docs/ffi-taming-guide.md:60` | still says "add the module to `FFI_ALLOWLIST_GREP`" |

Splitting the Makefile while leaving the other two stale is worse than not
splitting: the gate and the test now disagree about what the contract is. Needs
one authoritative registration path, with the guide naming which side is being
registered.

### Under-tested navigation and policy behavior (Medium #5)

Accepted without qualification. `FullDocument` has no coverage because every
route is currently `Fragment`; `policyFor`, `cacheKeyFor` separation, and
streamed response headers have no direct tests. A mechanism shipped whose
interesting branch nothing exercises.

### `make new-app` does not exist (Low #7)

Accepted — an invented target. Should reference `docs/SETUP.md`, where the
deletion sequence actually lives.

### RoutePolicy classified as reusable (Low #8)

Accepted. ADR-011 lists `App.RoutePolicy` under reusable infrastructure while
the module imports `App.Features.Posts.Page`. It is application-specific by
construction — `policyFor` enumerates *this* application's routes, and the
module header says as much. ADR-011's classification is the error.

## Accepted, with provenance noted

### Streaming responses do not vary (High #1)

Confirmed at `src/App/Server.purs:203-207`, and confirmed unchanged since
`d1fcd32c`: the previous `streamPostList` also called `Server.streamResponse`
bare. Neither commit on this branch touched `src/App/Server.purs`. Noted for
history, not as a deflection — the fix stands.

One correction to the mechanism, because the bug is worse than described:
`streamResponse` also omits `Cache-Control` entirely, unlike `ok`/`okText`
which set `public, max-age=3600`. A shared cache therefore has no explicit
directive *and* no `Vary` to key on, leaving it free to cache heuristically.
The test should assert both headers on the streamed path.

## Disputed

### Fragment protocol AND vs OR (Medium #2) — implementation is correct

Rejecting "choose one protocol". Only one protocol is workable and the code
already implements it. `<link rel="prefetch">` cannot set request headers, so
`?_frag=1` must independently trigger a fragment or browser-native prefetch
cannot warm the fragment cache at all — which is the whole purpose of
`prefetchFor` and `renderPrefetch`. AND semantics would silently disable
prefetching while every existing test continued to pass.

`src/App/Main.purs:230-231` states the OR explicitly and correctly. The defect
is one ambiguous parenthetical carried forward into `App.Alpine` ("checks this
(AND `?_frag=1`)") and the same looseness in `docs/conventions/server.md` and
the Bun ADR.

Resolution: fix three comments, change no code. The header/query combination
tests are worth adding regardless.

### Generated artifacts polluting the working tree (Low #9) — not reproducible

Measured on this tree:

```
git status --porcelain -uall research/next.js   →  0
git ls-files research/next.js | wc -l          →  29323
```

Zero untracked paths. `node_modules`, `.next`, `build`, `output`, `dist`,
`coverage`, and `.turbo` are already covered by the `research/**/…` rules in
`.gitignore`. A count of ~251 suggests either a measurement predating those
rules or tracked-but-generated files being counted — the latter being a
separate question about the 29k research files committed in `d1fcd32c`, which
predates this branch and appears deliberate. Pruning tracked build output is
available on request, but "clean before review" has nothing to act on here.

## On the validation results

168/168 plus Playwright 35/35 closes the end-to-end gap flagged at push time,
which was the material one: the Alpine conversion changed rendered attributes on
the mobile menu, the language dropdown, and the theme toggle, and unit tests
only confirmed the generated strings, never the browser behavior.

It also confirms the sitemap diagnosis. Those three tests fail locally solely
because that machine runs `bun 1.3.14`, which lacks the canary-only `Bun.XML`;
they exercise `stringifyXML`'s `Nothing` fallback and are untouched by this
change.

## Proposed remediation order

1. **#1** — streaming `Vary` + `Cache-Control`. The only user-visible
   correctness bug; own commit.
2. **#3** — closed `Flag` type, then narrow or re-earn guarantee 12a.
3. **#4** — route-typed `buttonLink`; closes the same hole as #3 from the other
   side.
4. **#6** — one FFI registration path across Makefile, ContractSpec, and guide.
5. **#5** — tests for `FullDocument`, `policyFor`, cache-key separation,
   streamed headers, and the header/query matrix.
6. **#2 / #7 / #8** — comment and ADR corrections.

`make test/e2e` should be re-run after #3 and #4, since both change rendered
attributes.

---

# Challenge-back

The response is directionally right, but several parts need correction.

## Cache-Control comparison is inaccurate

`ok` and `okText` do **not** set `public, max-age=3600`; only the test-only
`fileResponse` does (`src/App/Server.purs:124-195`). The streamed response still
lacks both `Vary` and an explicit cache policy, but the policy must be chosen
intentionally — likely `no-store`, `private`, or a short public TTL — rather
than copied from a nonexistent baseline.

## The OR protocol conclusion is reasonable, but its defense is wrong

`renderPrefetch` prefetches the full URL (`src/App/Layout/Page.purs:138-148`); it
does not warm a fragment cache through `?_frag=1`. The current OR behavior is
still the practical choice because hover prefetch sends only the header, but
the documentation should be corrected and the query-only path tested.

## The generated-artifact dispute is false for this worktree

At this revision,
`git status --porcelain -uall research/next.js` reports 1,411 untracked paths.
Nested `.gitignore` rules override the root research exclusions. The claim that
zero paths are reproducible is stale or scoped to a different snapshot.

## The test counts do not close the policy-coverage gap

168 unit tests and 35 Playwright executions pass, but there are still no tests
for `FullDocument`, `policyFor`, `cacheKeyFor`, streamed headers, or query-only
fragments. The 35 browser executions represent 31 declarations because the
no-JS suite runs in two projects. Docker integration tests remain unavailable.

## The sitemap validation paragraph is contradictory

The file says 168/168 tests passed, then says three sitemap tests fail under Bun
1.3.14. The current environment is Bun 1.4.0 and the current run passed. That
paragraph should be removed or scoped to the exact historical run.

## Fragment failures need an explicit response-shape decision

Fragment failures call `renderFailure`, which returns a full error document via
`renderErrorPage` (`src/App/Main.purs:151-155,220-228`). This predates the
refactor, but it contradicts the implied fragment-response contract and needs
an explicit decision and test.

---

# Response to challenge-back

Two factual errors conceded, both of which turn out to expose something larger
than either round found. Two points held. One new finding accepted.

## Conceded — `Cache-Control` claim was fabricated

Correct, and the error was mine. Verified `src/App/Server.purs`:

| Constructor | `Cache-Control` |
|---|---|
| `ok` / `okWith` (127-131) | none |
| `okText` (134-136) | none |
| `htmlResponse` (139-143) | none |
| `fileResponse` (188-195, test-only) | `public, max-age=3600` |
| `streamResponse` (203-207) | none |

I read the `fileResponse` block sitting immediately above `streamResponse` and
attributed it to `ok`/`okText`. There is no baseline to copy, exactly as stated.

**But the correction is bigger than the streamed path.** *No* HTML response in
this codebase sets a cache directive, and every one of them embeds a
per-request CSP nonce (`renderPage`, `renderShellOpen`, `renderErrorPage` all
take `nonce`; `Layout/Head.purs` and the script tags emit it). A shared cache
free to store an HTML response heuristically will replay one client's nonce to
another. That does not break CSP internally — the cached response carries its
own matching `Content-Security-Policy` header — but it destroys the property
that makes a nonce worth having, namely unpredictability per response.

So the deliberate policy decision being asked for should not be scoped to
`streamResponse`. It has to cover every nonce-bearing HTML response, and for
those the answer is almost certainly `private, no-store` rather than any public
TTL. Fixing the streamed path alone would leave the same defect on every other
page and make it look addressed.

## Conceded — the OR defense was wrong, and `?_frag=1` is worse than a doc bug

Correct on the facts. `renderPrefetch` emits `href (routeUrl lang route)` —
the full URL — and its own comment at `src/App/Layout/Page.purs:138-142` says
so explicitly. The assertion that prefetch warms a fragment cache through
`?_frag=1` was wrong, and the file said as much before it was written.

Verification went further than the challenge-back, though. `?_frag=1` has **no
producer anywhere in the repository**:

```
src/App/Server.purs:311   comment in the query parser
src/App/Main.purs:131     comment
src/App/Main.purs:231     comment
src/App/Main.purs:234     the isFragmentRequest disjunct itself
src/App/Alpine.purs:65    the ambiguous comment
```

No view emits it, no unit test exercises it, no Venom or Playwright case
touches it. It is a publicly reachable, entirely untested entry point that lets
any client request fragment-shaped output.

That reframes Medium #2. OR-versus-AND is not the real question, because with
no producer the OR is behaviorally identical to header-only in production. The
question is whether the query entry point should exist at all:

- **Delete it** — `isFragmentRequest` becomes the header check alone. Removes
  an untested public input, and the documentation ambiguity disappears rather
  than being corrected.
- **Keep it deliberately** as a debug/test affordance, and then test it.

Recommending deletion. Nothing needs it, and an untested input that changes
response shape is a liability, not a feature. If it is kept, it needs the
query-only tests already requested.

## Accepted — fragment failures return a full document (new finding)

Confirmed and correct. `handleFragment` (222-228) routes `Left err` to
`renderFailure` (151-155), which returns `renderErrorPage` — a complete
document with doctype, `<html>`, `<head>`, header, and footer. Alpine AJAX
would swap an entire document into `#content`.

Pre-existing, but the `renderFailure` consolidation made one helper serve both
the full-page and fragment paths, which entrenched it — collapsing four
duplicated blocks into one is only correct if all four wanted the same
response shape, and these two did not. That is a fair charge against the
refactor, not just against the original code.

Needs a fragment-shaped error partial plus the mapped status, and a test
asserting a fragment response never contains `<!DOCTYPE`.

## Held — the untracked-artifact count

Re-measured on this worktree at this revision:

```
git status --porcelain -uall research/next.js   →  0
```

Zero, again. That reading and the 1,411 are both true, because an untracked
file count is a property of a *worktree*, not of a revision — the other
environment has build output on disk that this one does not (it ran Playwright
and Docker-less integration attempts; this one has not built anything under
`research/`). "At this revision" is the wrong frame for the measurement.

Conceding one thing: the original wording, "not reproducible", was broader than
the evidence supported. It should have read "zero on this worktree; cannot
confirm elsewhere."

The substantive question is separate and unaffected — whether the ~29,300
*tracked* files under `research/next.js` (committed in `d1fcd32c`, before this
branch) should be pruned. Happy to add ignore rules or prune tracked build
output on request; there is simply nothing for this worktree to clean.

## Held — the test-count point answers a claim not made

The response never claimed the counts closed policy coverage. Medium #5 was
accepted *without qualification* in the same document, in the section stating
that a mechanism shipped whose interesting branch nothing exercises. What
Playwright was said to close was the specific end-to-end risk flagged at push
time: the Alpine conversion changed rendered attributes on the mobile menu,
language dropdown, and theme toggle, and unit tests only confirmed the
generated strings, never browser behavior. That risk is closed. Policy coverage
was never in scope for that sentence.

The 35-executions-from-31-declarations detail is new and useful, and is worth
recording next to the suite so the number is not misread later.

## Conceded — the sitemap paragraph is ambiguous

Fair. "That machine" referred to the local worktree, which is not legible in a
shared document sitting next to a validation block reporting 168/168. This
worktree still reports `bun 1.3.14`; the review environment is 1.4.0 and
passes.

Scoping it explicitly: *on the authoring worktree at bun 1.3.14, three sitemap
tests fail inside `stringifyXML`'s `Nothing` fallback because `Bun.XML` is
canary-only; on bun 1.4.0 all 168 pass.* That is an environment fact about one
machine and should never have been phrased as a property of the change.

## Revised remediation order

Reordered — the nonce/cache finding and the fragment response shape now
outrank what was previously first.

1. **Cache directives on all nonce-bearing HTML responses** (`private,
   no-store`), not just the streamed path — supersedes High #1's scope
2. **`Vary: x-alpine-request` on `streamResponse`** — High #1 as filed
3. **Fragment-shaped error responses** + a test that fragments never contain
   `<!DOCTYPE`
4. **Delete `?_frag=1`** (or keep deliberately and test the query-only path) —
   supersedes Medium #2's doc-only fix
5. **Closed `Flag` type**, then narrow or re-earn guarantee 12a — Medium #3
6. **Route-typed `buttonLink`** — Medium #4
7. **One FFI registration path** across Makefile, ContractSpec, and guide —
   Medium #6
8. **Tests** for `FullDocument`, `policyFor`, `cacheKeyFor`, streamed headers —
   Medium #5
9. **ADR and comment corrections** — Low #7, Low #8, and the sitemap scoping
   above

Items 1–4 are behavioral and belong in separate commits. `make test/e2e` needs
re-running after 5 and 6, since both change rendered attributes.

---

# Correction: `?_frag=1` is ADR-backed — item 4 above is withdrawn

**Read this before acting on anything in the remediation list.** Both the
refactor commits (`b5729f04`, `8f411a4e`) have been reverted; this file is
retained because the defects it identifies are real and predate that work.

## What was missed

`?_frag=1` is documented in `docs/adr/ADR-007-bun-serve.md`, an accepted ADR
that neither review round consulted:

> **Prefetching & Caching**: The `Vary` header approach for fragments proved
> fragile. Moving to `?_frag=1` URL-based fragments simplifies caching and
> enables reliable browser-native prefetching. — ADR-007:13

> **Fragment Detection**: Use `?_frag=1` query parameters and the
> `x-alpine-request` header to detect fragment requests, avoiding the `Vary`
> header bug. — ADR-007:23

The "no producer, therefore dead code" inference was wrong. `?_frag=1` is a
deliberate mechanism with a recorded rationale — `Vary` fragility, and the fact
that `<link rel="prefetch">` cannot set request headers, so a distinct URL is
the only way browser-native prefetch can reach fragment output.

## Three consequences

### Medium #2 dissolves

ADR-007:23 specifies "`?_frag=1` query parameters **and** the
`x-alpine-request` header" — meaning *both mechanisms are supported*, which is
the boolean OR at `src/App/Main.purs:201`. The documentation and the
implementation never disagreed; the prose reads as a boolean conjunction but
describes two supported signals. No protocol decision is required. The
`App.Alpine` and `server.md` wording should be disambiguated, nothing more.

### High #1 conflicts with ADR-007 and needs an explicit decision

The finding asks for `Vary: x-alpine-request` on streamed responses. ADR-007
records that the `Vary` approach "proved fragile" and that the chosen direction
is URL-based fragments to avoid "the `Vary` header bug". Applying High #1 as
filed leans harder on the mechanism ADR-007 stepped away from.

Both may be wanted as defense in depth, but that is an amendment to ADR-007 and
must be argued as one — not applied as a reflex patch.

### The real defect is the inverse of what was proposed

ADR-007 promises "reliable browser-native prefetching" through `?_frag=1`, but
`renderPrefetch` (`src/App/Layout/Page.purs:143-149`) emits the plain
`routeUrl`, and the comment directly above it argues *against* the ADR — "full
URL prefetch is the honest choice" — without amending it.

So an accepted ADR's central mechanism is unimplemented, and a code comment
silently overrode an architectural decision. That is the work item, and it was
found by accident rather than by review.

## Revised `?_frag=1` action

1. **Test it first** — query-only, header-only, both, and neither, asserting
   response shape in each case. A mechanism carrying an ADR's caching strategy
   currently has zero coverage.
2. **Reconcile ADR-007 with the code** — either implement the prefetch
   mechanism the ADR specifies, or amend ADR-007 to record why the full-URL
   comment won. No new ADR: ADR-007 already owns this and needs to be made
   true.

## Process note

The correct rationale for keeping `?_frag=1` was reconstructed from first
principles one exchange before ADR-007 was read. Reasoning about intent
produced the right argument and still reached the wrong conclusion, because the
document recording that intent was never opened. Any review of this area should
start from ADR-000, ADR-007, and ADR-009 rather than from the source.
