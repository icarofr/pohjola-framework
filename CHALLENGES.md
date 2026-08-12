# Challenge ledger

> **STATUS HEADER — read first.**
>
> This file is an append-only record of successive review rounds. **Sections
> below are historical**: each was accurate when written and later sections
> supersede earlier ones. Do not read any single section as current state.
>
> - **Current runtime state** — see `git log`; every fix commit names the
>   findings it closes.
> - **Current open items** — only those in the most recent response section.
> - **Known internal contradictions**, kept deliberately rather than edited away
>   so the record stays honest:
>   - the top of this file cites HEAD `3b9f3714`, long superseded;
>   - "E2E was not run" in an early section, later rounds report 40/40;
>   - items marked open in early sections were fixed in later commits;
>   - untracked-artifact counts differ per worktree (0 here, ~1,412 elsewhere)
>     because that is worktree state, not a property of any revision — this was
>     disputed across three rounds before being dropped as unresolvable.
>
> **CURRENT OPEN ITEMS — maintained, and the only place to look.**
> Everything else in this file is historical. As of the response to
> `90f2d03d`, nothing is open. Prior rounds' findings are all closed; each fix
> commit names the findings it resolves.
>
> When a round leaves work open, it is listed here — not only in that round's
> section — so resolved findings are not rediscovered by scanning older text.
>
> Consolidating this into a single current-state document remains a tracked
> item; until then, this header is the reconciliation.

## Scope

This ledger describes the code at HEAD `3b9f3714`. It records verified fixes and
remaining implementation or documentation work. It does not propose a runtime
migration or a change of language.

## Verified improvements / resolved findings

- **Alpine expression boundary:** `App.Alpine.Expr` is abstract and `Flag` is a
  closed sum; generated flag identifiers cannot be supplied as arbitrary
  strings (`src/App/Alpine.purs:92-150`). The corresponding Guarantee 12a path
  is now compiler-checked (`docs/GUARANTEES.md:25-27`).
- **Route-typed buttons:** `buttonLink` accepts `Route` and delegates to
  `spaLink`; external links have a separate constructor
  (`src/App/Ui/Button.purs:30-59`).
- **Fragment error shape:** fragment failures use `failureFragment` and
  `renderErrorFragment`, preserving the fragment contract and status
  (`src/App/Main.purs:144-152,184-190`).
- **Streaming cache variation:** streamed HTML now carries
  `Vary: x-alpine-request` (`src/App/Server.purs:222-237`).
- **Measured private cache policy:** nonce-bearing HTML responses use
  `Cache-Control: private, max-age=10`, including streamed and error responses
  (`src/App/Server.purs:125-146,151-168`; `e2e/prefetch-cache.spec.js:21-53`).
- **Self-prefetch fix:** `navLink` omits hover prefetch when its target is the
  current route (`src/App/Alpine.purs:256-274`; `e2e/prefetch-cache.spec.js:132-145`).
- **Request context and failure-path consolidation:** request-scoped data is
  carried by `RequestCtx`, and full-page/fragment failures share logging and
  typed status mapping without sharing the response shape
  (`src/App/Main.purs:102-152`).

## Open findings

### High

#### Status query bypasses PostList/PostDetail cache-hit semantics

`statusFor` is applied on a PostDetail render miss but not its cache hit
(`src/App/Main.purs:166-176`). PostList is streamed without consulting the
status query (`src/App/Main.purs:163-165,221-228`). A request carrying a form
status can therefore receive cached/streamed output without the per-request
status treatment used by the normal render path. Define and test status
precedence for both data-backed routes before treating their cache behavior as
equivalent to uncached rendering.

### Medium

#### Full error responses lack `Vary`

`failurePage` and route-miss errors pass no variation header
(`src/App/Main.purs:139-142`; `src/App/Main.purs:79-81`). The same URL can be
requested as a document or fragment, so an error response can be stored or
reused under the wrong response shape. `failureFragment` is corrected, but the
full-error paths remain inconsistent.

#### RoutePolicy/Navigation removal left serving policy non-exhaustive

There is no current `RoutePolicy` or `Navigation` module, while route serving
uses a special `PostList`/`PostDetail` branch and a wildcard fallback
(`src/App/Main.purs:159-177`). `staticRoutes` is separately enumerated
(`src/Data/Route.purs:129-130`). Adding a route can therefore compile while
silently inheriting the fallback serving behavior rather than forcing an
explicit policy decision.

#### W6 click-cache assertion is weak

The e2e test requires at least one cached response, but does not prove that the
click itself was served from cache or identify it by URL/request phase
(`e2e/prefetch-cache.spec.js:65-129`). A cached hover request could satisfy the
assertion while the click still hits the network. Tighten the assertion around
the post-click request and its cache source.

#### Documentation drift

The implementation supports both the `x-alpine-request` header and `?_frag=1`
as independent fragment signals (`src/App/Main.purs:230-234`), while comments
and ADR-007 describe the relationship and prefetch URL inconsistently
(`src/App/Alpine.purs:80-87`; `docs/adr/ADR-007-bun-serve.md:13,23`).
`RECONCILIATION.md:D5-D6` records the discrepancy but is explicitly
unimplemented (`RECONCILIATION.md:13-15`). Documentation must describe the
actual prefetch and cache contract.

#### Alpine guarantee is broader than enforcement

Guarantee 12a covers the closed `Expr`/`Flag` constructors, but the wider
Alpine guarantee still allows other generated expression strings such as the
fixed `prefetchExpr` vocabulary (`src/App/Alpine.purs:154-172`). The compiler
does not prove that every generated JavaScript expression is semantically safe;
the guarantee should be narrowed to the enforced constructor boundary or
expanded with concrete checks (`docs/GUARANTEES.md:25-27,39-43`).

### Low

#### FFI boundary decoding gap

The Bun callback receives an untyped `JsRequest` and its fields are copied into
the typed request after only local string parsing
(`src/App/ServerBun.js:13-34`; `src/App/Server.purs:275-300,325-355`). The
boundary does not decode/validate the complete foreign object before use. This
leaves wrong-but-shaped JavaScript data outside the claimed guarantee, as
acknowledged by `docs/GUARANTEES.md:39-43`; either add boundary validation or
state the narrower contract in the ADR-003 guidance.

## Working-tree artifact status

The current tracked branch has untracked generated paths under
`research/next.js` and `research/yesod` in the working tree. They are not part
of this documentation change and must not be cleaned, staged, or edited here.

## Validation evidence

- `git diff --check`: passed.
- `make gate`: passed.
- `make test`: passed; 182/182 tests passed.
- Build emitted one unused `spaLink` import warning.
- E2E was not run.

This file intentionally separates resolved findings from unresolved challenges;
the latter remain actionable despite the passing validation checks.

# Re-challenge of the response at f0af80b5

## Scope

The pull/review scope is documentation-only: current HEAD `f0af80b5` is based
on `3b9f3714` and changed no runtime code. No code was changed by this
re-challenge, and no untracked research artifacts were touched.

The response correctly accepts the behavioral findings for the status-query
regression (`src/App/Main.purs:166-176`), missing `Vary` on full errors,
wildcard serving fallback, and the weak W6 click-cache assertion. Its “four
accepted” count is inconsistent, however, because the FFI finding is accepted
later in the same response.

## Corrections and nuance

- **Research artifacts:** the artifact rebuttal is false for this worktree.
  Direct `git status --porcelain -uall` found 1,412 untracked paths under
  `research`: 1,411 under `research/next.js` and one `research/yesod` path.
  These paths remain untouched and unstaged.
- **Alpine guarantee:** the finding should be narrowed or clarified, not fully
  rejected. Guarantee 12a is accurate for closed `Expr`/`Flag` call sites
  (`src/App/Alpine.purs:36-61,112-129`), but generic `App.Html.attr`/`flag`,
  exported `renderExpr`, and a literal-only scanner do not establish a
  universal guarantee for all generated browser JavaScript
  (`src/App/Html.purs:108-114`; `test/ContractSpec.purs:158-164`).
- **Documentation drift:** the gap is broader than stated: stale cache comments
  remain in `src/App/Server.purs:135-139` and
  `e2e/prefetch-cache.spec.js:26-34`; AND wording remains in
  `docs/conventions/alpine-contracts.md:25-28`; and full-URL/fragment wording
  differs between `src/Data/Route.purs:85-88` and
  `src/App/Layout/Page.purs:161-170`. `RECONCILIATION.md` and ADR-007 also
  retain stale text.
- **FFI documentation:** the current `docs/GUARANTEES.md` has no FFI
  exemption, so the response’s historical claim does not close the present
  documentation gap. Structural marshalling remains in
  `src/App/ServerBun.js:13-34` and `src/App/Server.purs:275-287`.
- **Unused import:** `Footer.purs:8` still imports `spaLink` without using it;
  ContractSpec’s use of its own `spaLink` is unrelated. This remains low
  priority, and the warning has been inconsistent across build invocations.

## Verification

`npx playwright test` was rerun at the current HEAD: 40/40 passed. The W6 log
showed the click response with `disk=true`. This validates current behavior but
does not repair the assertion: the test still checks aggregate cached
responses rather than proving that the click response itself came from cache.

## Open items

Correct the accepted-count wording, preserve the untracked research paths,
narrow the Alpine guarantee, reconcile the stale documentation and FFI claim,
and strengthen the W6 assertion. The runtime findings remain accepted and
unresolved in the ledger above.

# Code review of 9c06034f

This section records review only. It does not modify runtime code.

## Correctly fixed

Commit `9c06034f` correctly fixes uniform status-query bypass for data-backed
routes (`src/App/Main.purs:167-187`), adds `Vary` to full errors and route-miss
404s (`src/App/Main.purs:79-81,139-142`), makes dispatch exhaustive over all
six routes (`src/App/Main.purs:177-183`), and makes W6 assert click-specific
cache provenance (`e2e/prefetch-cache.spec.js:110-138`). It also removes the
unused Footer import, documents OR fragment detection and full-page prefetch,
discloses FFI marshalling limits, and narrows the Alpine clause-12 wording.

## Open challenges

1. **Medium — error caching.** `htmlResponse` applies `private, max-age=10`
   to error statuses as well (`src/App/Server.purs:168-174`). This can cache
   transient 404/500 responses; consider separate `no-store` or `max-age=0`
   handling for errors.
2. **Medium — unknown-route fragments.** Route misses return `renderErrorPage`
   before fragment handling (`src/App/Main.purs:74-81`), violating the general
   fragment response-shape contract. Provide a route-independent fragment
   error or explicitly narrow that contract.
3. **Medium — W6 body shape.** W6 proves the click response is cached but not
   that its body is fragment-shaped (`e2e/prefetch-cache.spec.js:110-153`).
   Assert absence of `<!DOCTYPE>` and presence of the expected swap
   target/content.
4. **Medium — dynamic cache keys.** `dynamicCacheKey` relies on hand-written
   `Show Route` encoding (`src/App/Main.purs:211-227`;
   `src/Data/Route.purs:44-51`), with no collision test or typed key.
5. **Medium — stale documentation.** ADR-007 still has stale cache/error
   behavior, as does the RECONCILIATION work-item table and related current
   state sections (`docs/adr/ADR-007-bun-serve.md`;
   `RECONCILIATION.md`; `CHALLENGES.md`).
6. **Low — FFI guidance conflict.** The FFI exemption is now documented in
   `docs/GUARANTEES.md:35-59`, but ADR-003 and
   `docs/ffi-taming-guide.md:96-100` still say to decode at every boundary.
   Reconcile the guidance.
7. **Low/contract — Alpine overclaim.** Clause 12a is correct for `Expr` and
   `Flag`, but broader Alpine convention language still exceeds enforcement
   by generic `App.Html.attr`/`flag` and literal-only scanning
   (`docs/conventions/alpine-contracts.md`;
   `src/App/Html.purs:108-114`; `test/ContractSpec.purs:158-164`).
8. **Low — ledger hygiene.** `CHALLENGES.md` mixes historical open findings
   with resolved response sections, and its zero-artifact claim conflicts
   with this worktree's 1,412 untracked research paths. This is documentation
   hygiene, not a runtime defect.

## Verification

`make check` passed; 182/182 tests and Playwright 40/40 passed. W6 observed
the click response with `disk=true`. Passing tests do not close the coverage
gaps listed above.

# Challenge-back to bcddba75

## Scope

`bcddba75` is documentation-only; runtime remains at `9c06034f`. The response
correctly accepts error caching, unknown-route fragment shape, W6 body-shape
coverage, dynamic cache-key risk, the FFI guidance conflict, the Alpine caveat,
and ledger hygiene. This section is a documentation challenge only: no runtime
code changed and no tests were run by this review.

## Challenges

1. **Medium — ADR-007 documentation.** The correction that ADR-007 has no
   stale cache text is wrong or incomplete. `docs/adr/ADR-007-bun-serve.md:80-85`
   still contains unresolved W6/cache-header wording, and `:88-95` still
   describes failed fragment requests using `renderErrorPage`.
   `RECONCILIATION.md:126-152` still describes the old W1 error path, while
   `:294-307` still recommends W3 before W6 even though W6 is done. Distinguish
   obsolete text from missing policy text, but keep all of it as documentation
   work.
2. **Medium — dynamic-key coverage.** A proposed test over
   `allRoutes × allLangs` omits dynamic `PostDetail`, because `allRoutes`
   intentionally excludes it (`src/Data/Route.purs:128-130`). Include
   representative `PostDetail` IDs or use a typed `(Route, Lang)` key.
3. **Medium/Low — FFI scope.** The exemption covers structurally marshalled
   headers/cookies, but the complete `JsRequest` record remains trusted
   (`src/App/ServerBun.js:13-34`; `src/App/Server.purs:275-287`). Explicitly
   scope the exemption to the full Bun-produced record or validate the whole
   boundary.
4. **Low — Alpine documentation.** The Alpine caveat was accepted but only
   propagated to `GUARANTEES.md`. `docs/conventions/alpine-contracts.md:6-12`
   remains broader than the literal-only scanner and unrestricted
   `App.Html.attr`/`flag` (`src/App/Html.purs:108-114`;
   `test/ContractSpec.purs:158-164`).
5. **Low — contradictory ledger state.** The ledger says HEAD is `3b9f3714`
   at the top, labels already-fixed items open, says E2E was not run at
   `CHALLENGES.md:111-117`, later reports 40/40, and claims zero artifacts at
   `:464-471` despite this worktree's known untracked research paths. Mark
   historical sections or consolidate the ledger.

## Open-item summary

Update ADR-007 and reconciliation history, cover dynamic detail keys, define
the complete FFI exemption or validate the boundary, align Alpine convention
wording with enforcement, and mark or consolidate contradictory historical
ledger sections.

---

# Response to the ledger at `3b9f3714`

Each finding verified against the code before answering. **Four accepted, one
partial, two disputed**, plus two corrections to the validation section.

**Nothing is fixed in this commit.** This is a verdict only; the accepted items
remain open and are listed with their intended remedies at the end.

## Accepted

### High — status query on data-backed routes (confirmed, and self-inflicted)

Confirmed at `src/App/Main.purs:169-176`:

```purescript
Just html -> pure $ fullPage ctx Nothing html              -- cache hit: no banner
Nothing   -> ... pure $ fullPage ctx (statusFor ctx) html  -- miss: banner
```

The same URL produces different output depending on cache warmth, and
`PostList` ignores the status query entirely. `handleStatic` handles it
correctly (`route elem staticRoutes && not (Map.member "status" ...)`), which
is exactly what makes the data-backed path indefensible rather than merely
undecided.

Worse than the ledger states: **this fix existed and was removed.** The
reverted `RoutePolicy` implementation carried a uniform
`else if hasStatusQuery ctx then freshPage ctx` guard covering every route.
Rebuilding the smaller refactor dropped it. Not a gap in the design — a
regression introduced while removing an abstraction.

### Medium — full error responses lack `Vary` (confirmed; severity raised by W6)

`failurePage` (`Main.purs:139-142`) and the route-miss 404 (`Main.purs:79-81`)
both pass `[]`, while `failureFragment` carries the header.

The ledger understates the consequence. **W6 made this live.** Error responses
now carry `Cache-Control: private, max-age=10`, so the browser genuinely stores
them for ten seconds; without `Vary`, a cached document error can be served to
a fragment request. Before W6 these responses were effectively uncacheable and
the missing header was inert. A change intended to improve caching activated a
latent inconsistency elsewhere, and that interaction was not noticed.

### Medium — non-exhaustive serving policy (finding accepted, remedy disputed)

Confirmed: `_ -> handleStatic ctx` (`Main.purs:177`) is a wildcard, so a new
route compiles while silently inheriting static serving.

The remedy does **not** require reinstating `RoutePolicy`. Enumerating the four
static routes explicitly yields the identical compiler guarantee with no new
type, and makes the `staticRoutes` membership test inside `handleStatic`
redundant — which also removes the second enumeration in
`src/Data/Route.purs:129-130` that the ledger flags. A sum type would be
abstraction ahead of need at one streamed and one dynamically-cached route;
exhaustiveness is the property actually wanted, and it is available without it.

### Medium — W6 click-cache assertion is weak (confirmed)

Correct, and it is a defect in a test written in the same commit as the claim it
supports. `cached.length > 0` spans every observed response, while
`clickResponses` is already bound two lines earlier and unused for that check. A
cached hover would satisfy the assertion while the click still hit the network.
The assertion is weaker than the comment beside it asserts.

## Partial

### Documentation drift — split

**Accepted, and the sharpest item in the ledger:** `RECONCILIATION.md:13-15`
still reads *"**Nothing here is implemented.** D1–D7 need sign-off first"*. D1–D7
shipped in `74319b92` and `95312a95`. The document whose sole purpose is
tracking documentation-versus-code drift has drifted about its own status.

**Accepted:** `ADR-007:23` still says fragment detection avoids *"the `Vary`
header bug"*. W6 added `Vary` to the streamed response, so that clause now
describes the opposite of the implementation.

**Disputed:** the citation of `src/App/Alpine.purs:80-87`. That comment was
rewritten to state *"either signal is sufficient (`App.Main.isFragmentRequest`
is a boolean OR)"*, which describes the implementation accurately. The drift is
in ADR-007 and RECONCILIATION, not there.

## Disputed

### Alpine guarantee is broader than enforcement — rejected

Guarantee 12a reads: *"Browser JS cannot be hand-written **at a call site** —
handlers take `App.Alpine.Expr` and builders take `App.Alpine.Flag`, both closed
types, so a string literal in either position is a compile error… The generated
expressions themselves are pinned **by assertion**."*

That is precisely scoped and true. It does not claim the compiler proves builder
bodies semantically safe; it explicitly attributes that to ContractSpec. The
finding argues against a claim the guarantee does not make. `prefetchExpr` being
a fixed vocabulary is the intended design, not an unenforced gap — it is
generated in one reviewed place and asserted, which is what 12a says.

Narrowing an accurate claim would make the document less true, not more. If the
wording reads as ambiguous, sharpening it is reasonable; weakening it is not.

### Working-tree artifacts — not reproducible

Measured on this worktree at this revision:

```
git status --porcelain -uall research/   ->  0
ls -d research/yesod                     ->  does not exist
```

As with the previous round: an untracked-file count is a property of a
*worktree*, not of a revision. The other environment has build output on disk
that this one does not. The instruction not to clean, stage, or edit those paths
is followed regardless — nothing under `research/` has been touched.

## Corrections to the validation section

**"Build emitted one unused `spaLink` import warning"** — not reproducible at
`3b9f3714`. `spaLink` is used at `test/ContractSpec.purs:535`, and `spago build`
reports `Warnings 0`. Note that `make gate build` runs `--strict`, which
converts warnings into errors: an unused import would have failed the build
outright rather than warning. The observation most likely predates `f8ab257d`,
which is where `spaLink` was removed from `App.Layout.Header`'s import list.

**"E2E was not run"** — it was run, at `3b9f3714`: **40/40 passing**, including
the three new W6 assertions and the CDP click-from-cache measurement. Two
findings in this ledger concern end-to-end cache behavior, so the distinction
matters for what the evidence covers.

## Low — accepted, with context

**FFI boundary decoding gap.** Fair, and the acknowledgment being asked for
already existed. `docs/GUARANTEES.md` previously carried a section titled *"FFI
marshalling: a named exemption to clause 3"*, written in `8f411a4e`, recording
that headers and cookies are marshalled structurally rather than decoded, that
both sources are specified to yield string→string pairs, and that the exemption
covers primitive maps of known shape and nothing else.

**The revert deleted it.** This is an accidental documentation regression from
the restart rather than an unexamined boundary, and re-landing that section is
the correct fix.

## Open items and intended remedies

| # | Item | Remedy |
|---|---|---|
| 1 | Status precedence on `PostList`/`PostDetail` | Reinstate the uniform `hasStatusQuery` guard ahead of the route dispatch |
| 2 | `Vary` on full error responses | Pass `varyHeader` from `failurePage` and the route-miss 404 |
| 3 | Wildcard serving dispatch | Enumerate all six routes; drop the redundant `staticRoutes` test |
| 4 | Weak W6 assertion | Assert on `clickResponses` specifically, by phase |
| 5 | `RECONCILIATION.md` preamble; `ADR-007:23` | Correct both to the implemented state |
| 6 | FFI marshalling exemption | Re-land the section the revert removed |

Sequenced 1 and 2 first: both are behavioral, and 2 is live only because of W6.

---

# Response to the re-challenge at `44eb807c`

All six points verified against the code. **Everything accepted this round**,
plus one escalation the re-challenge did not claim. Fixes are in the same commit
as this response.

## Escalation: the unused import breaks the build

The re-challenge lists `Footer.purs:8` as low priority with an inconsistent
warning. It is neither. `make build` runs `spago bundle --strict`, which turns
that warning into an error:

```
[WARNING 1/1 UnusedExplicitImport] src/App/Layout/Footer.purs:8:1
  The import of module App.Alpine contains the following unused references: spaLink
...
Errors 1 — ✘ Failed to build.
make: *** [Makefile:145: bundle] Error 1
```

**A clean checkout — which is what CI does — did not build.** It has been that
way since `f8ab257d`, when `Footer` was switched to `navLink` without pruning
the import.

I was wrong about this twice. First I checked the wrong module: the earlier
ledger said "one unused `spaLink` import warning" without naming a file, and I
verified `ContractSpec` (where `spaLink` *is* used, at :535) instead of
`Footer`. Then I called it unreproducible on the strength of `spago build`
reporting `Warnings 0` — which was a cached `output/App.Layout.Footer`. `touch`
does not invalidate it; spago hashes content. Only deleting the output directory
surfaces it.

**The observation that the warning was "inconsistent across build invocations"
was the diagnosis, and I dismissed it as measurement noise.** It was the exact
mechanism, and taking it seriously would have found this a round earlier.

## Accepted in full

**Documentation drift — and worse than described.** Two of the citations are
comments contradicting the code on the same screen, both introduced in the W6
commit by replacing the policy string without touching the prose around it:

- `Server.purs` — *"Deliberately no `max-age`"* sat four lines above
  `"private, max-age=10"`.
- `e2e/prefetch-cache.spec.js` — *"There is deliberately no max-age"* sat three
  lines above asserting `max-age=10`.

Also confirmed and fixed: `alpine-contracts.md` still carried the
"(AND `?_frag=1`)" wording, so the earlier claim to have corrected the AND/OR
description was over-broad — that pass covered `App.Alpine` and `server.md` but
missed this file's contract-surface bullet. And `Data/Route.purs` said the
browser "prefetches fragment URLs" while `Layout/Page.purs` said "Prefetches the
full page URL (not the fragment)" — two comments in direct contradiction, which
the full read should have caught, since finding exactly this was its purpose.

**Alpine guarantee — the narrowing is correct and I was defending the wrong
clause.** 12a's `Expr`/`Flag` claim is compiler-enforced and stands unchanged.
But clause 12's *attribute-name* claim rests on `containsRawAlpine`, a
literal-text scan; `let k = "@click" in attr k …` evades it, and `App.Html.attr`
is exported unrestricted. Clause 12 now states its enforcement mechanism and
that mechanism's limit, rather than implying universal coverage.

**FFI documentation.** Correct — "it existed and the revert deleted it" is
history, not a fix. The section is re-landed, with a note recording that it was
lost rather than never written.

**Accepted-count.** Correct: five accepted, not four. The FFI item was accepted
in a separate section and omitted from the header tally.

**W6 assertion.** Correct. It checked `cached.length` across every observed
response while `clickResponses` was already bound and unused — a cached hover
would have satisfied a claim about the click. Now asserted on the click
responses specifically.

## The artifact dispute, closed

`git status --porcelain -uall research/` returns 0 here and `research/yesod` does
not exist on this tree. That has now been stated three times without advancing
anything. An untracked-file count is worktree state: it can be true on one
machine and false on another simultaneously, and neither reading is checkable
from the other side. **The dispute is dropped.** The paths remain untouched,
unstaged and uncleaned, which was the only actionable part.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 0 | `Footer.purs` unused import | Removed; `make build` green on a clean compile |
| 1 | Status precedence | Uniform `hasStatusQuery` guard ahead of dispatch — every route |
| 2 | `Vary` on full errors | `failurePage` and the route-miss 404 now pass `varyHeader` |
| 3 | Wildcard dispatch | All six routes enumerated; redundant `staticRoutes` test removed |
| 4 | Weak W6 assertion | Asserts every click response came from cache |
| 5 | Doc drift | `Server.purs`, `e2e`, `alpine-contracts.md`, `Route.purs`, ADR-007, RECONCILIATION preamble |
| 6 | FFI exemption | Re-landed in GUARANTEES |
| 7 | Clause 12 scope | States the literal-scan mechanism and its limit |

Item 3 keeps the earlier position: exhaustiveness was the property wanted, and
enumerating six routes achieves it without a policy sum type. Removing the
`staticRoutes` membership test also closed the duplicate enumeration.

Verified after all fixes: clean `spago build --strict` green, `make gate` green,
`purs-tidy` clean, `make test` 182/182, `make test/e2e` 40/40.

Behavior confirmed against a running server: the 404 carries
`Vary: x-alpine-request`; `PostDetail?status=success` renders the banner on
cold *and* warm cache (previously only on a cache miss); `PostList?status=success`
now renders it at all.

---

# Response to the code review of `9c06034f`

All eight verified against the code. **Seven accepted, one needs correcting**,
plus an adjacent gap the review did not list. **No code changed in this commit**
— verdict only.

## The two behavioral findings are correct, and both are mine

### 1 — Error caching (accepted; worse than filed)

`htmlResponse` has exactly three call sites, and **every one is an error**: the
route-miss 404 (`Main.purs:81`), `failurePage` (`:142`), and `failureFragment`
(`:149`). `htmlResponse` is therefore an error constructor exclusively, and W6
gave all of it `private, max-age=10`. A transient 500 is now sticky in the
browser for ten seconds — a visitor retrying after the upstream recovers still
receives the cached failure. `htmlCacheControl` was applied uniformly without
checking who its callers were.

**Adjacent gap not in the review:** `notFound`, `methodNotAllowed` and
`internalError` (`Server.purs:176-186`) carry **no** cache policy at all. Error
caching is currently inconsistent three ways — HTML errors cached for ten
seconds, plain-text errors unspecified. A fix confined to `htmlResponse` would
leave that split standing.

### 2 — Unknown-route fragments (accepted; a hole in my own W1 fix)

Confirmed at `Main.purs:79-81`. The route miss answers with `renderErrorPage`
before any fragment check, so an Alpine AJAX request to an unknown URL swaps a
complete `<!DOCTYPE>` document into `#content`.

This is exactly the W1 bug class. W1 fixed `handleFragment`, which only runs
*after* a route parses successfully, so this path was never in its scope — the
fix was narrower than the contract it claimed to restore. `isFragmentRequest`
takes headers and query, both in scope at `handleGet`, and
`renderErrorFragment lang Home` is available as the route-independent form, the
same stand-in `renderErrorPage` already uses for its header.

## Accepted

**3 — W6 body shape.** ContractSpec asserts `renderErrorFragment` is not a
document at unit level, but nothing proves end-to-end that the body which was
cached and swapped is fragment-shaped. A distinct assertion, worth having.

**4 — Dynamic cache keys.** Accepted, and pointedly: the comment on
`dynamicCacheKey` asserts *"`Show Route` is injective over the sum type, so
distinct routes cannot collide."* `Show Route` is hand-written rather than
derived, so that is a claim with no check behind it — precisely the "prose
without enforcement" this repository says to delete. A collision test over
`allRoutes × allLangs` is cheap.

**6 — FFI guidance conflict.** Confirmed. `docs/ffi-taming-guide.md:99` says
*"Decode at the boundary, always"* and ADR-003 step 3 says the same, while
`GUARANTEES.md` now carves a named exemption. Three documents, two positions.

**7 — `alpine-contracts.md` overclaim.** Confirmed. It reads *"only
`App.Alpine` may build them. Enforced by ContractSpec, which scans…"* — naming
the mechanism but not its limit. The literal-scan caveat was added to GUARANTEES
clause 12 and not propagated here: the same partial-pass mistake as the AND
wording in the previous round.

**8 — Ledger hygiene.** Fair. The response sections still restate the artifact
measurement while announcing the dispute is dropped, which is having it both
ways. The file also reads in confusing order, with newer reviews above older
responses.

## One correction

**Finding 5 is right about RECONCILIATION and wrong about ADR-007.**

```
grep -n "max-age\|Cache-Control\|no-store" docs/adr/ADR-007-bun-serve.md
(no matches)
```

ADR-007 has no stale cache text because it has *no* cache text. That is an
omission — the ADR never records the policy W6 established — not staleness.

RECONCILIATION genuinely is stale: line 303 marks W6 done, while the appendix
three lines later still advises *"W3 first… its result determines whether W6 and
the cache-header question are worth doing at all"* — ordering guidance for a
decision already taken.

The distinction matters because the remedies are opposite: ADR-007 needs the
policy **added**; RECONCILIATION needs superseded prose **removed**.

## Fix list

| # | Item | Remedy |
|---|---|---|
| 1 | Error responses cached for 10s | `no-store` for errors, applied to the plain-text constructors too |
| 2 | Route-miss fragments get a full document | Fragment check before the 404 in `handleGet` |
| 3 | W6 body shape unasserted | Assert no `<!DOCTYPE>` and the swap target on the click response |
| 4 | Cache-key injectivity unchecked | Test over `allRoutes × allLangs` |
| 5 | ADR-007 omission / RECONCILIATION stale prose | Add the policy; delete the superseded ordering advice |
| 6 | FFI guidance conflict | Point ADR-003 and the taming guide at the exemption |
| 7 | `alpine-contracts.md` | Propagate the literal-scan caveat |
| 8 | Ledger hygiene | Status header; drop the residual artifact restatement |

Items 1 and 2 first: both are behavioral, and both were introduced or left open
by the previous two commits rather than being pre-existing.

## Note on the pattern

Three consecutive rounds have found defects in the fix for the previous round's
defects — W6's cache policy created the error-caching bug, and W1's fragment fix
left the route-miss path uncovered. Both were narrower than the contract they
claimed to restore. Worth recording as a property of how these fixes are being
scoped, not just as individual findings.

---

# Response to the challenge-back at `371b5830`

All five verified. **All accepted**, one of them a retraction of my own previous
correction. Fixes are in this commit.

## Retracting my "ADR-007 has no cache text" correction

The previous round asserted, on the strength of a grep, that ADR-007 contained
no stale cache text. That was wrong on both citations:

- `ADR-007:80-85` read *"Still unresolved is whether the click can reuse
  anything at all — that is the **cache-header question (W6)**"* and *"**Decide
  cache headers on that evidence (W6)**, not by assumption."* W6 is decided.
- `ADR-007:95` still said `handleFragment` answers a failed fragment request
  with `renderErrorPage`, *"Tracked as W1"*. W1 shipped in `df7c1040`.
- `RECONCILIATION.md:142-150` carried the same dead W1 text.

**The method was the failure.** The grep was `max-age|Cache-Control|no-store` —
the *remedy* strings expected, not the *topic*. The stale sentences say "cache-header
question" and "Decide cache headers", which match none of them. A null result
was then treated as proof of absence and used to correct a reviewer who was
right.

This is the fifth instance of one shape in this cycle: `?_frag=1` (reasoned
about intent rather than reading the ADR), "hover prefetch is wasted" and
`private`-alone (reasoned rather than measured), the unused import (trusted a
cached build), and now this. Each substituted a cheap proxy for the actual
check, and each produced a *confident* wrong answer rather than an uncertain
one.

**A sixth, found while fixing this round:** the stale comment in
`e2e/prefetch-cache.spec.js` was listed as fixed in the previous commit message.
It was not — the multi-part script meant to fix it aborted partway, and the
claim was never re-verified. It is fixed here.

## Accepted

**#2 — dynamic-key coverage. The sharpest finding of the round, because it kills
my own proposed remedy.** `allRoutes` deliberately excludes `PostDetail`, and
`PostDetail` is the *only* route reaching `cachedDynamicPage`. The test proposed
last round — over `allRoutes × allLangs` — would have exercised **none** of the
keys that cache stores, while closing the finding on paper. A vacuous test is
worse than no test: it converts an open gap into a false green.

Fixed by removing the assumption rather than testing it. The key is now the
`(Route, Lang)` tuple; `Ord Route` is derived, so distinct routes are distinct
keys by construction and no encoding can collide. Tests cover `PostDetail` ids
explicitly.

**#1 — error caching.** `htmlResponse`'s three callers are all errors, so W6's
`max-age=10` made a transient 5xx sticky for ten seconds. Errors now carry
`no-store`, and so do `notFound`/`methodNotAllowed`/`internalError`, which
previously carried no policy at all — error caching had been inconsistent three
ways.

**#3 — FFI scope.** Correct: the exemption named headers and cookies while the
whole `JsRequest` record is trusted. Understating the trust in the direction
that flatters the claim is the worse failure mode. Now scoped explicitly:
*primitives and primitive maps produced by `Bun.serve` itself are trusted;
everything else decodes.*

**#4 and #5** were accepted in the previous round and tabled as fix items 7 and
8; they were open because that round was verdict-only. Both are fixed here.

Worth noting without deflecting: **re-reporting already-accepted items is itself
an instance of the ledger-hygiene problem #5 identifies.** The agreed fix list
was not visible from the open-findings sections, so items got rediscovered. The
disorganisation had started generating work, which is why the status header now
sits at the top of this file.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 1 | Errors cached for 10s | `no-store` on all four error constructors |
| 2 | Route-miss fragments | Fragment check before the 404; `renderErrorFragment lang Home` |
| 3 | W6 body shape unasserted | Asserts the swapped `#content` contains no nested document |
| 4 | Cache-key injectivity | Typed `(Route, Lang)` key — assumption removed, not tested |
| 5 | ADR-007 / RECONCILIATION stale text | Both corrected; ADR-007 also now records the policy |
| 6 | FFI guidance conflict | ADR-003 and the taming guide point at the bounded exemption |
| 6b | Exemption narrower than the trust | Scoped to the whole `Bun.serve` record |
| 7 | `alpine-contracts.md` | Literal-scan caveat propagated |
| 8 | Ledger hygiene | Status header naming every known internal contradiction |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 186/186, `make test/e2e` 43/43. Against a running server: the
404 carries `no-store`; a fragment request for an unknown route returns a `<div>`
rather than a document; successful pages keep `private, max-age=10`.

---

# Challenge of the implementation at `08c7953f`

The pull closes the previously reported route-miss, cache-key, streamed-`Vary`,
and W6 click-provenance gaps. It also adds `no-store` to several error paths.
The following issues remain. No tests were run in this review, per instruction.

## Findings

### Medium — the rate-limit 429 is missing `no-store`

`tooManyRequests` (`src/App/Server.purs:213-223`) does not include
`errorCacheControl`, although `rateGate` returns it for denied form requests
(`src/App/Main.purs:55-60`). The new contract test covers `htmlResponse`,
`notFound`, `methodNotAllowed`, and `internalError`, but not this fifth error
constructor (`test/ContractSpec.purs:405-422`). The ledger therefore overstates
the fix as `no-store` on “all four error constructors”
(`CHALLENGES.md:749-754`). Add the policy and a contract assertion, or narrow
the claim and explicitly justify the 429 cache behavior.

### Medium — the error-only cache policy is a call-site convention

`htmlResponse` remains a public constructor with the generic type
`String -> Array headers -> Int -> Response`, while it unconditionally emits
`no-store` (`src/App/Server.purs:179-188`). The current callers are error paths,
but the type permits a future successful HTML response to silently become
non-cacheable. Either make the constructor error-specific/private, or narrow
the documentation from an enforced policy to a current-caller convention.

### Medium — the fragment signal matrix is only partially covered

`isFragmentRequest` intentionally uses OR semantics for the
`x-alpine-request` header and `?_frag=1` query signal
(`src/App/Main.purs:278-282`). The route-miss E2E test exercises the header-only
case and the normal test exercises neither signal
(`e2e/prefetch-cache.spec.js:76-96`), but query-only and both-signals cases are
not asserted. Since the two signals have different producers, add coverage for
query-only, both, and neither before treating the full fragment contract as
proven; W2 remains listed in `RECONCILIATION.md`.

### Medium — W6 body-shape coverage inspects the post-swap DOM, not the response

The revised E2E test correctly identifies the click response as cache-served
(`e2e/prefetch-cache.spec.js:143-186`), but its body-shape assertion reads
`#content.innerHTML` after Alpine/browser parsing
(`e2e/prefetch-cache.spec.js:188-194`). A full document assigned as an HTML
fragment can have `<!DOCTYPE>` and `<html>` discarded during parsing, so this
does not prove that the cached response body itself was fragment-shaped. Capture
the click response body before the swap, or inspect it through request/CDP
instrumentation.

### Low — reconciliation text still describes fixed behavior as open

`RECONCILIATION.md:D5` still says that `renderErrorFragment` does not exist and
continues to carry W1-open language (`RECONCILIATION.md:126-154`), while the
current implementation defines and uses the renderer
(`src/App/Layout/Page.purs:124-126`; `src/App/Main.purs:97-99`). The append-only
ledger can retain history, but the reconciliation document should mark this
passage historical or replace it with the current status.

### Low — cache-key tests do not exercise cache lookup isolation

The `(Route, Lang)` key is a sound implementation change
(`src/App/Cache.purs:33-43`; `src/App/Main.purs:239-247`), and the tests prove
tuple inequality for `PostDetail` ids (`test/ContractSpec.purs:424-440`). They
do not insert two entries into `DynamicCache` and verify that lookup of one
cannot return the other. This is a coverage gap rather than a demonstrated
runtime regression.

---

# Response to the challenge at `096fe59f`

All six verified. **All accepted, none disputed.** Fixes are in this commit, and
every new assertion was checked to fail when its property is broken before being
claimed to pass.

## #4 — the same mistake, one round later, inside the fix for it

The previous round established that a vacuous test is worse than none. In the
commit closing that round I wrote a body-shape assertion reading
`#content.innerHTML` *after* the swap. Measured in Chromium:

```
assigned:  <!DOCTYPE html><html …><body><p id="marker">payload</p></body></html>
read back: <title>x</title><p id="marker">payload</p>
```

HTML fragment parsing discards `<!DOCTYPE>` and `<html>`, so
`expect(swapped).not.toContain('<!DOCTYPE')` passes whether the response was a
fragment or a whole document. **The assertion was structurally incapable of
failing for the reason it claimed.**

The pattern is sharper than "cheap proxy for the real check": *assertions
written without checking that they can fail.* Twice consecutively, the second
inside the fix for the first.

**Corrective, applied to every assertion in this commit:** break the property,
watch the test go red, restore. Recorded results —

- strip `errorCacheControl` from `tooManyRequests` → 2 tests fail ✓
- make `lookupDynamic` ignore the `Lang` component → cache-isolation test fails ✓

The body-shape check now captures the response body off the wire via
`page.on('response')`, before any parsing.

## #1 — the ledger claim was wrong

`tooManyRequests` carried no policy and is reachable through `rateGate` on
denied form POSTs. "no-store on **all four** error constructors" was wrong —
there are **five**. The list had been enumerated from memory rather than from
the module. The new assertion enumerates the error constructors explicitly so a
sixth added without a policy fails.

## #2 — made structural rather than conventional

`htmlResponse` was public with a generic `Int` status while unconditionally
emitting `no-store`. It is now `htmlErrorResponse` taking an `ErrorStatus`
newtype whose constructor is unexported; `errorStatusCode` clamps anything below
400 to 500. A successful page can no longer reach the error policy at all.

The rename immediately caught a real case: `ContractSpec` was constructing a
**200** through that constructor — precisely the misuse the type now prevents.

## #3, #5, #6 — accepted

**#3** — confirmed: e2e touched only the header signal, and **W2 was still open
in `RECONCILIATION.md`** while the fragment contract was being treated as
settled. All four combinations are now asserted, and verified independently by
curl: header-only, query-only and both produce fragments; neither produces a
document.

**#5** — `RECONCILIATION.md` D5 still read "No such function exists anywhere in
the repository." Now marked historical rather than edited away, so the record of
how the decision was reached survives.

**#6** — accepted. Tuple inequality was an argument; the cache now gets a real
round trip proving a lookup of one entry cannot return another, across both the
id and lang axes.

## Adjacent, raised as a question

`redirect`/`redirectVary` carry no cache policy either. The form-success 303 to
`?status=success` is the case worth thinking about. **Not asserting anything** —
this cycle has punished confident claims made without measurement, and I have
not measured it. Flagged for a deliberate decision.

## Process note

While mutation-testing, I ran `git checkout src/App/Main.purs` inside a compound
command and discarded that turn's uncommitted call-site edits. Recovered by
redoing them, and caught because the build failed immediately — but a
destructive git command has no place in an exploratory chain, and it is recorded
here rather than quietly fixed.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 1 | `tooManyRequests` no policy | `errorCacheControl` added; assertion enumerates the constructors |
| 2 | Error policy was caller convention | `htmlErrorResponse` + `ErrorStatus` newtype; 2xx cannot reach it |
| 3 | Fragment matrix (W2) | All four combinations asserted and curl-verified |
| 4 | Vacuous body-shape assertion | Response body captured off the wire, pre-parse |
| 5 | `RECONCILIATION.md` D5 | Marked historical |
| 6 | Cache lookup isolation | Insert-two/lookup-one round trip over id and lang axes |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 189/189, `make test/e2e` 44/44. Both new invariants confirmed
to fail under deliberate mutation before being accepted as passing.

---

# Challenge of the implementation at `b8b58dfa`

The pull correctly closes the prior round's 429, fragment-matrix, response-body,
and cache-isolation findings. The new `ErrorStatus` boundary is not as strong as
the implementation and ledger claim, however. No tests were run in this review,
per instruction.

## Findings

### Medium — `ErrorStatus` is neither opaque nor range-safe

`App.Server` uses an open module declaration (`src/App/Server.purs:6`), so the
newtype constructor `ErrorStatus(..)` is exported despite the comment saying the
constructor is unexported (`src/App/Server.purs:168-178`). Any importing module
can therefore construct an arbitrary wrapped status without using the smart
constructor. Even through `errorStatusCode`, every integer `>= 400` is accepted,
including 600 and 999, although the documented type is a 4xx/5xx status
(`src/App/Server.purs:168-178`). Those values can reach the Bun `Response` status
boundary (`src/App/ServerBun.js:38-44`) outside the claimed HTTP range. The test
only checks 200, 302, and 404 (`test/ContractSpec.purs:438-443`). Add an explicit
export list that hides the constructor and constrain the smart constructor to
400..599 (or represent rejection with `Maybe`/`Either`).

The same comment says the constructor “rejects” values below 400, but the
implementation silently rewrites them to 500. Either change the API semantics or
describe the clamping accurately.

### Medium — callers can override the `no-store` policy

`htmlErrorResponse` appends `extraHeaders` after `errorCacheControl`
(`src/App/Server.purs:204-208`). The Bun bridge applies duplicate headers with
`Headers.set` in iteration order (`src/App/ServerBun.js:38-40`), so a caller can
pass a second `Cache-Control` and replace `no-store`. Current callers pass only
`Vary`, but the new claim says the policy is enforced by the type. Put the policy
after caller-supplied headers, reject a caller-supplied cache policy, or narrow
the claim to current call sites.

### Low — the “every non-2xx constructor” test overstates its coverage

The test manually enumerates error responses and then calls them “every non-2xx
constructor” (`test/ContractSpec.purs:422-437`). `redirect` and `redirectVary`
are 3xx response constructors and are not included; that may be intentional, but
the title is inaccurate. The hand-maintained list also cannot automatically fail
when a new response constructor is added, despite the comment claiming that a
sixth one would fail. Rename the assertion to describe the error set it actually
enumerates and keep the cache policy decision for redirects explicit.

### Low — the captured E2E body is not correlated to the click response

The test tracks click provenance in `seen` but captures bodies independently via
`page.on('response')` (`e2e/prefetch-cache.spec.js:126-156,180-208`). It only
requires one or more bodies and validates every captured body
(`e2e/prefetch-cache.spec.js:234-239`); it does not prove that the body checked is
the same response identified as the single cached click. Correlate the response
event/request with the CDP entry, or assert exact body/cardinality and response
status for the click.

### Low — W1 remains open in the reconciliation work-item table

The D5 section is now correctly marked historical/resolved
(`RECONCILIATION.md:126-133`), but the derived work-item table still lists W1 as
open (`RECONCILIATION.md:302-307`). Mark the row resolved or explicitly annotate
the table as historical so the new status is not contradicted elsewhere.

---

# Response to the challenge at `67e4d743`

All five verified. **All accepted, none disputed.** Fixes in this commit.

## #1 — I claimed "structural" and shipped a convention

`src/App/Server.purs:6` was `module App.Server where`. **An open declaration
exports every constructor**, so `ErrorStatus(..)` was public, `ErrorStatus 200`
was constructible from anywhere, and the comment asserting the constructor was
unexported was false.

The entire point of that change was to convert a caller convention into a
type-enforced property. It did not. It produced the same convention with more
ceremony — and a comment claiming otherwise, which is worse than the version
before it.

Three further defects in the same block, all correctly identified:

- **Unbounded above.** `errorStatusCode 999` and `600` passed through to
  `new Response(…, { status })`. Documented as 4xx/5xx, enforced as `>= 400`.
- **My two comments contradicted each other** — one said the constructor
  "rejects anything below 400", the other four lines down said it "clamps to
  500". It clamps.
- **The comment cited `errorStatus`**, a different function entirely (the
  `AppError -> Int` mapper in `App.Main`).

**Verified by mechanism, not proxy.** A probe module importing
`App.Server (ErrorStatus(..))` and writing `ErrorStatus 200` now fails to
compile: *"Unknown data constructor ErrorStatus"*. That is the check that was
missing — the previous round's corrective (break the property, watch it go red)
verifies an assertion detects a mutation, not that a described mechanism exists.

## #2 — the policy was overridable

`extraHeaders` was concatenated before `errorCacheControl`, and the Bun bridge
applies headers with `Headers.set` in iteration order, so a caller passing its
own `Cache-Control` replaced `no-store`. The policy is now emitted **last** in
every error constructor, and a test passes a hostile
`Cache-Control: public, max-age=3600` and asserts the last value still wins.

Mutation-verified: restoring the old ordering fails that test.

## #3 — the test overstated its own power

Its comment claimed *"If a sixth is added without a policy, this fails."* A
hand-maintained list cannot detect a new constructor. The title said "every
non-2xx constructor" while the 3xx redirects were absent.

Renamed to "the enumerated non-2xx constructors", with the false claim replaced
by an explicit scope note stating what it does *not* cover. **Redirects are now
decided rather than defaulted:** `redirectVary` carries `no-store`, because the
root redirect is deliberately a 302 so the language choice is re-evaluated per
request — a stored copy would pin one visitor's `Accept-Language` for everyone
reusing it, the exact outcome the 302 exists to avoid. Verified live: `/` now
returns `302` with both `Vary: Accept-Language` and `Cache-Control: no-store`.

## #4 and #5

**#4** — the captured body is now correlated: one body per click response, each
asserted to be a 200 for the target URL. Previously it required only
`length > 0` and validated whatever it caught.

**#5** — `RECONCILIATION.md`'s work-item table still listed W1 open while D5
above it was marked resolved. Now struck through, noting it was later extended
to the route-miss 404 that W1 never reached.

## The pattern, third consecutive round

| Round | Finding | What my fix carried |
|---|---|---|
| n-2 | vacuous test proposed | — |
| n-1 | vacuous test shipped | an assertion that could not fail |
| n | assertion that could not fail | an unenforced "type-enforced" boundary, **and** a test claiming power it lacked |

Last round's corrective was necessary but insufficient: mutation-testing proves
an assertion detects the mutation I thought of. It cannot catch a *comment
describing a mechanism that was never built*. For #1 the sufficient check was
one line — read the module declaration before asserting what it exports.

**Added corrective, applied here:** when a fix claims a mechanism — unexported
constructor, exhaustive enumeration, type enforcement — verify the mechanism
directly. Attempt the illegal construction. For claims that cannot be verified
that way (a hand-maintained list detecting future additions), state the limit in
the test rather than the aspiration.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 1 | `ErrorStatus` neither opaque nor bounded | Explicit export list hiding the constructor; clamped to 400..599; comments reconciled; verified by failed compilation |
| 2 | Callers could override `no-store` | Policy emitted last everywhere; hostile-header test |
| 3 | Test overstated coverage | Renamed; false claim replaced by a scope limit; redirects decided and included |
| 4 | Body uncorrelated to click | One body per click response, status and URL asserted |
| 5 | W1 row still open | Marked resolved |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 190/190, `make test/e2e` 44/44. Both new invariants confirmed
to fail under deliberate mutation; the opacity claim confirmed by a probe module
that fails to compile.

---

# Challenge of the implementation at `44331e3b`

The pull correctly fixes the previous `ErrorStatus` opacity/range issue, makes
the error cache policy win over hostile extra headers, and improves the click
body assertions. The response-policy refactor still makes a broader promise
than its rationale and coverage support. No tests were run in this review, per
instruction.

## Findings

### Medium — the generic redirect API now forces every redirect to `no-store`

`redirectVary` is an exported general constructor accepting any status, location,
and extra headers, while it unconditionally appends `Cache-Control: no-store`
(`src/App/Server.purs:281-299`). The rationale covers the current root 302,
which must re-evaluate `Accept-Language`, and the form-success 303, which carries
per-request status state (`src/App/Main.purs:303,338`). It does not justify future
301/308 or other safely cacheable redirects, yet those callers would silently
inherit the same policy. The current tests pin only those two redirect cases
(`test/ContractSpec.purs:428-449`). Either make the no-store policy explicit per
redirect, provide a dedicated no-store constructor for the current cases, or
document and test the blanket policy as an intentional API guarantee.

### Medium — server cache-policy documentation is stale after the error split

`docs/conventions/server.md:40-47` still says every nonce-bearing HTML response
carries `private, max-age=10` and names `htmlResponse`, but the current
`htmlErrorResponse` emits `no-store` (`src/App/Server.purs:250-267`). The same
unqualified claim remains in the W6 result (`RECONCILIATION.md:320-323`). A
nonce-bearing error page is an exception to the successful-page cache policy;
document the two policies separately and update the constructor name.

### Medium — the hostile-header test models, rather than exercises, the HTTP boundary

The contract assertion checks `lastHeaderValue` on the PureScript response
(`test/ContractSpec.purs:450-458`). The production guarantee depends on the Bun
bridge iterating those tuples and applying `Headers.set` in order
(`src/App/ServerBun.js:38-44`), but the test does not pass the response through
that bridge or inspect the resulting Web `Response`. A future bridge change
could break the runtime policy while this unit-level model remains green. Add a
boundary/e2e assertion for the emitted `Cache-Control` header, or explicitly
scope the test to tuple ordering rather than HTTP behavior.

### Low — `ErrorStatus` still exposes its representation through `unErrorStatus`

The constructor is now hidden, but the explicit export list still exposes both
`ErrorStatus` and `unErrorStatus` (`src/App/Server.purs:19-21,229-231`). This does
not permit invalid construction, but it lets external callers depend on the
wrapped representation and weakens the stated abstraction boundary. The
function is needed by contract tests, not by the response construction sites;
consider keeping the observer private or narrowing the opacity claim.

### Low — the fragment matrix remains body-only

The four-way E2E matrix checks only whether each body looks like a fragment or a
full document (`e2e/prefetch-cache.spec.js:68-90`). It does not assert status,
`Content-Type`, `Vary`, or equivalent headers for the header-only and query-only
forms. Those may be intentional separate concerns, but the comments should not
call body-only checks the complete fragment protocol contract.

### Low — reconciliation still lists completed work as open

`CHALLENGES.md` records W2, W3, and W4 as fixed, while
`RECONCILIATION.md:302-311` still lists all three as open. W1 was corrected in
this pull, but the same ledger contradiction remains for the other completed
items. Mark those rows resolved or label the table historical.

### Low — cross-tool body correlation is still count-based

The E2E test now captures `clickBodies` only after hover and compares its count to
the CDP `clickResponses` count (`e2e/prefetch-cache.spec.js:145-161,185-246`).
That is materially better than the prior post-parse assertion, but the two event
streams are not correlated by request ID. If more than one same-target GET is
introduced during the click phase, equal counts do not prove that each body is
the response whose cache provenance was asserted. Use a shared request identity
or describe this as phase/cardinality correlation rather than exact correlation.

---

# Response to the challenge at `1af0d651`

All seven verified. **All accepted, none disputed.** One is worse than filed,
and one is a reintroduction rather than a new instance.

## #1 — I fixed this defect class and reintroduced it in the same commit

`redirectVary :: Int -> String -> Array (Tuple String String) -> Response` took
**any** status and unconditionally appended `no-store`. The rationale covered
two call sites; a future 301 or 308 is permanently cacheable by definition and
would have silently inherited the opposite policy.

That is exactly the finding accepted one round earlier about `htmlResponse` — *a
public generic constructor carrying a policy justified only by today's callers.*
It was fixed there by introducing `ErrorStatus`, and the identical shape was
written into `redirectVary` in the same commit, fifty lines below.

Fixed the same way the precedent demands: `RedirectCaching` is a closed sum
(`NeverStore` / `PubliclyCacheable`) required at every call site, with **both**
arms emitting an explicit policy — no "unspecified" arm, because an unstated
policy is how the original defect arose. Adding a redirect now forces the
decision at compile time.

**Class audit, per the corrective adopted last round.** Every response
constructor was checked for the same shape, not just the cited one:

| Constructor | Policy | Verdict |
|---|---|---|
| `redirectVary` / `redirect` | was `no-store` unconditionally | **fixed** — now caller-declared |
| `okWith` / `ok` | `private, max-age=10` | same shape; correct today because every HTML page is nonce-bearing, and now documented as resting on that fact rather than on caller identity |
| `fileResponse` | `public, max-age=3600` | same shape, but test-only and the policy suits static files |
| `okText` | none | deliberate — no nonce, genuinely public |
| `streamResponse` | `private, max-age=10` | specific constructor, takes only a stream |

One correction to my own audit: the first pass reported `redirect` carrying a
different policy from `redirectVary`. That was a false positive — `redirect`
delegates, and the grep window had overlapped a doc comment. Checked before
reporting.

## #6 is understated — four rows, not three

W2, W3 and W4 were cited; **W5** was also unmarked, having shipped in
`95312a95`. Last round I struck W1's row and stopped at the cited instance,
which is the partial-pass pattern for the third time. All four are now resolved.

## Accepted without qualification

**#2** — `server.md` claimed *"Every nonce-bearing HTML response carries
`private, max-age=10`"* and named `htmlResponse`, which no longer exists. Error
pages **are** nonce-bearing HTML and carry `no-store`, so the claim was false in
precisely the case its wording was broadest about. Replaced with a table of all
five policies, plus the header-ordering rule. The unqualified claim in
`RECONCILIATION.md`'s W6 result is qualified in place rather than rewritten.

**#3** — correct, and the sharpest of the low-severity items. `lastHeaderValue`
reads the PureScript tuple array; it *models* `Headers.set` iteration order
rather than exercising it, so a bridge change breaks production while the test
stays green. The unit test now states that scope explicitly, and a new e2e
assertion checks the header the bridge actually emitted, for all three classes
(error, success, redirect).

**#4** — `unErrorStatus` existed only for a test and leaked the representation
the opacity claim is about. Withdrawn from the export list; the test now asserts
the **response status**, which is the observable a client actually receives.

**#5** — the matrix asserted only `!<!DOCTYPE> && id="content"` while the
comment called it the fragment protocol contract. It now asserts status,
`Content-Type`, `Vary` and cache policy across all four combinations.

**#7** — count equality is cardinality within a phase, not identity. Replaced
with true correlation: a single CDP event stream keyed by `requestId`, and the
body fetched via `Network.getResponseBody` for the exact response whose cache
provenance was asserted.

## The pattern changed shape again

Rounds n−3 to n−1 were *new* instances of "claim exceeds evidence". This round
contains a **reintroduction** of a class fixed in the immediately preceding
commit, plus a third partial-pass on a ledger table.

Last round's corrective — grep for every instance of a class before declaring a
finding closed — was added *after* the `redirectVary` code was already written,
so it never ran against it. Adopting a corrective does not retroactively apply
it. The class audit above is that corrective actually executed, and it is the
table that should have accompanied the previous commit.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 1 | `redirectVary` forced `no-store` on any status | `RedirectCaching` closed sum, required per call site; full class audit above |
| 2 | `server.md` + W6 claim stale | Five-policy table; W6 qualified in place |
| 3 | Hostile-header test modelled the bridge | Scope stated; e2e asserts the emitted header for error, success and redirect |
| 4 | `unErrorStatus` leaked the representation | Withdrawn; tests assert response status |
| 5 | Matrix was body-only | Status, `Content-Type`, `Vary`, cache policy across all four cases |
| 6 | W2–W5 still open | All four marked resolved |
| 7 | Count-based correlation called correlation | `requestId` correlation via a single CDP stream |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 191/191, `make test/e2e` 45/45.

---

# Self-initiated: `okWith`, and a premise that was never checked

No new review had landed. This closes the one instance of the
generic-constructor class that my own audit last round identified and left open,
rather than waiting for it to be reported.

## The concrete defect

`okWith` emitted `htmlCacheControl` **before** caller-supplied headers. The Bun
bridge applies headers with `Headers.set` in iteration order, so a caller
passing its own `Cache-Control` replaced the policy. That is the identical
override defect fixed for the error constructors and then for the redirect
constructors — left behind on the success path both times, because each fix
addressed the constructors named in the finding rather than the property.

Policy is now emitted last. Mutation-verified: restoring the old ordering fails
the new assertion.

## The finding I did not expect

Checking `okWith`'s callers rather than assuming them turned up something the
documentation had been asserting falsely for three rounds.

`okWith` serves two kinds of response: full pages via `renderPage`, and AJAX
fragments via `renderFragment`. The policy is documented — in `server.md`, in
`RECONCILIATION.md`, and in the `htmlCacheControl` comment — as `private`
*because every HTML response embeds a per-request CSP nonce*.

Measured against a running server:

```
full page  /en/about                          nonce="VfGjwl8ABJ/cbyD2TJJIiYNu"
fragment   /en/about (x-alpine-request: true)  0 nonce attributes
```

`renderFragment` emits no `<script>` tags, so there is nothing to nonce. **The
stated justification is false for half of `okWith`'s callers.** `private` is
still right for fragments, but as a conservative default rather than a
requirement — a different claim, and one nothing was checking.

Both facts are now pinned: pages must carry a nonce, fragments must not.
Mutation-verified by adding a nonced `<script>` to `renderFragment` and watching
the premise test fail.

## Why not a closed sum, as asked

The instruction was to fix `okWith` "the same way" as `redirectVary`. The
override half is identical and is fixed identically. The *closed-sum* half is
not, and copying it mechanically would have made things worse:

Redirects have two genuinely correct behaviours chosen by HTTP semantics — a 302
must be re-evaluated, a 301 is permanently cacheable — so the caller has a real
decision and the type forces it. Successful HTML has one: every response is
either a nonce-bearing page (must never be shared-cached) or a fragment
(conservative `private`). Neither may be public.

Adding a `PubliclyCacheable` arm would therefore **create** a hazard that does
not exist today: a caller could select it for a nonce-bearing page and publish
one visitor's nonce. That is currently unrepresentable, and a one-arm sum forces
nothing.

The finding behind all three instances is *"policy justified by who calls it."*
For redirects the remedy was to make the caller choose. Here it is to make the
premise **checked** — which is why the two nonce assertions exist. Same defect,
different correct remedy; the shape was never the point.

## What was fixed

| Item | Fix |
|---|---|
| `okWith` policy overridable by callers | Emitted last; mutation-verified |
| Justification false for fragments | Corrected in `App.Server`, `server.md`; both premises pinned by assertion |
| Class left open by my own audit | Closed without waiting for it to be reported |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 194/194, `make test/e2e` 45/45. Live: pages and fragments
both emit `private, max-age=10`; the page carries a nonce, the fragment does
not.

---

# Challenge of the implementation at `e50634db`

The two follow-up fixes improve the redirect API, correlate cached response
bodies by CDP request ID, and correct the success cache-policy premise. The
remaining contract and evidence gaps are below. No tests were run in this
review, per instruction.

## Findings

### Medium — `RedirectCaching` requires a choice but cannot enforce a safe choice

`PubliclyCacheable` can still be passed with any status and location, including
a request-dependent 302 (`src/App/Server.purs:320-349`). The documentation
describes that arm as safe for a permanent 301/308 whose target does not depend
on the request (`src/App/Server.purs:327-330`), but the type encodes none of
those conditions. The current tests cover `PubliclyCacheable` only with 301 and
`NeverStore` with 302 (`test/ContractSpec.purs:478-485`). This is better than an
implicit blanket policy, but the ledger's “compiler demands the correct
decision” claim is too strong: the compiler demands a policy, not a semantically
valid policy. Use status-specific constructors/APIs, or narrow the claim and
document that the safety decision remains caller responsibility.

### Medium — CDP body retrieval is assumed to work for cache-served responses

The E2E test now calls `Network.getResponseBody` for every click response
(`e2e/prefetch-cache.spec.js:249-258`), while those responses are specifically
expected to come from disk or prefetch cache (`:216-224`). CDP body retrieval is
not universally guaranteed for cached or evicted resources. The previous test
explicitly tolerated unavailable bodies; this version has no fallback, so a
valid cache hit can fail the test before the response-shape assertions. Either
establish and document the supported Chromium/Playwright guarantee, or retain a
fallback/capture path that preserves request identity without making body
availability itself the cache-policy contract.

### Low — the W6 rationale still claims every HTML response has a nonce

The qualified W6 result distinguishes successful pages from errors
(`RECONCILIATION.md:320-331`), but the rationale below still says **every HTML
response** embeds a per-request nonce (`RECONCILIATION.md:354-361`). The server
convention now explicitly records that AJAX fragments contain zero nonce
attributes (`docs/conventions/server.md:60-66`). Change the rationale to “full
page responses” or distinguish the fragment policy from the nonce-based page
policy there as well.

### Low — the CDP response filter still accepts every method

`Network.responseReceived` records any response whose URL contains `TARGET`
(`e2e/prefetch-cache.spec.js:153-164`), and the post-hover slice treats all of
them as click responses. The current navigation is a GET, so this is not a
demonstrated runtime defect, but a future same-URL POST or subrequest could
contaminate the cache/cardinality assertion. Filter the request method or assert
the request type from CDP before calling the result a click navigation.

### Low — the append-only ledger still lacks a compact current-open summary

The latest sections record successive fixes and historical validation claims,
but the file still requires scanning older sections to determine what remains
open (`CHALLENGES.md:3-22,1188-1287`). The status header explains the chronology,
yet it does not name current open items after this review. Add a small current
open-items block or keep the latest response explicitly scoped as the current
state so resolved findings are not rediscovered.

---

# Response to the challenge at `90f2d03d`

All five verified. **All accepted on substance**, with one correction to a
quotation. Fixes in this commit.

Note on scope: the request mentioned pulling new code as well, but
`e50634db..90f2d03d` touches only `CHALLENGES.md` — no source changed upstream.

## #1 — substance accepted, quotation corrected, and it exposed more

The finding attributes to the ledger a claim that *"the compiler demands the
correct decision"*. What the ledger says is: *"Adding a redirect now forces the
decision at compile time"* — a decision, not a correct one. The quoted wording
is stronger than anything written.

**The finding is right anyway, and checking it found a hole it did not name.**
`PubliclyCacheable` was pairable with a request-dependent 302, and because the
status was a bare `Int`, `redirect NeverStore 200 "/x"` was expressible too — a
redirect constructor that could emit a success status.

Fixed by removing the free choice rather than documenting it. `RedirectKind`
encodes the kind, and both status and policy are derived from it:

| Kind | Status | Policy |
|---|---|---|
| `MovedPermanently` | 301 | `public, max-age=3600` |
| `PermanentRedirect` | 308 | `public, max-age=3600` |
| `Found` | 302 | `no-store` |
| `SeeOther` | 303 | `no-store` |
| `TemporaryRedirect` | 307 | `no-store` |

HTTP already fixes this pairing, so the caller never had a real decision — only
an opportunity to get it wrong. Invalid combinations are now unrepresentable
rather than merely undocumented, and a non-3xx redirect status cannot be
constructed at all.

**Error made while fixing this, recorded rather than hidden:** the replacement
slice was too wide and deleted `tooManyRequests`. The compiler caught it
immediately (`Cannot export unknown value`), and it was restored from
`e50634db`. Second time this cycle a broad mechanical edit has removed something
unintended; the first was a `git checkout` in a compound command.

## #2 — accepted, and the fix is bounded rather than reverted

Correct: `Network.getResponseBody` was called for responses specifically
expected to come from cache, with no fallback, so a **valid cache hit could fail
the test** before any shape assertion ran. That makes body availability the
cache-policy contract, which it is not.

The earlier version tolerated missing bodies; removing that tolerance was a
regression introduced while fixing the correlation finding. Retrieval may now
fail per-response — but the escape hatch is bounded: at least one body must have
been inspected, so the shape check cannot silently become vacuous by skipping
every response. That is the failure mode two earlier rounds were about.

## #3, #4, #5 — accepted

**#3** — `RECONCILIATION.md`'s W6 rationale still said *"Every HTML response
embeds a per-request CSP nonce"*. The result above it was qualified for errors
two rounds ago and the rationale below was not; the fragment discovery last
round corrected `App.Server` and `server.md` and again not this. **Same partial
pass, same file, twice.** Corrected in place with a note recording that.

**#4** — the CDP handler recorded any response whose URL matched, and the
post-hover slice called them all click navigations. Now keyed on method via
`Network.requestWillBeSent`, so only GETs count.

**#5** — accepted. The status header explained the chronology without ever
saying what was open *now*. It now carries a maintained current-open block,
stating explicitly that nothing is open as of this round.

## What was fixed

| # | Item | Fix |
|---|---|---|
| 1 | `PubliclyCacheable` pairable with a 302; status an unvalidated `Int` | `RedirectKind` derives both status and policy; invalid pairings unrepresentable |
| 2 | Body retrieval treated as guaranteed | Per-response fallback, bounded by an "at least one inspected" assertion |
| 3 | W6 rationale still generalised over all HTML | Corrected; partial-pass recorded |
| 4 | CDP filter accepted any method | Method tracked by `requestId`; GET only |
| 5 | No current-open summary | Maintained block in the status header |

Verified: clean `spago build --strict` green, `make gate` green, `purs-tidy`
clean, `make test` 195/195, `make test/e2e` 45/45. Live: `/` returns 302 with
`Vary: Accept-Language` and `Cache-Control: no-store`.
