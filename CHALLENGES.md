# Challenge ledger — current state

This is the consolidated current-state ledger. Repeated, superseded review
rounds were removed from this file; their exact wording and validation claims
remain recoverable from git history. Do not treat historical commit messages as
current evidence.

## Working-tree status

- Last committed baseline: `a6706a52`.
- The current working tree contains additional W6, documentation, and
  ledger-cleanup hardening described below.
- Tests were intentionally **not run** for this round. Verification is limited
  to static inspection and `git diff --check`.
- Untracked generated paths under `research/` are unrelated artifacts and must
  remain untouched, unstaged, and uncleaned.

## Current status

The re-challenge found one high-severity E2E regression and one medium coverage
gap in the current staged work; they are listed below. The runtime redirect,
cache-policy, fragment, and error-response contracts otherwise remain resolved.

One deliberate API boundary also remains: `MovedPermanently` and
`PermanentRedirect` derive a public cache policy, so their locations must be
request-independent. The closed kind type prevents pairing a temporary status
with public caching, but a plain `String` cannot prove that a location is
independent of request data. If dynamic permanent redirects are added later,
introduce a typed location constructor rather than reopening a free-form
cache-policy argument.

## Current response contracts

| Response class | Contract |
|---|---|
| Successful full pages | `private, max-age=10`; each carries a per-request CSP nonce |
| Successful AJAX fragments | `private, max-age=10`; no nonce; fragment detection is header **or** `?_frag=1` |
| Errors, including 429 | `Cache-Control: no-store`; full and fragment errors preserve their response shape |
| Redirects | `MovedPermanently`/`PermanentRedirect` → public max-age; `Found`/`SeeOther`/`TemporaryRedirect` → no-store |
| Public text/static responses | No nonce; policy is constructor-specific and explicit |

`Vary: x-alpine-request` remains present on HTML responses because the header
signal changes the response shape. The query signal remains supported for
header-free clients and tests.

## Resolved findings

- **Status-query cache bypass:** `handleRoute` sends any request with a `status`
  query through `freshPage`, before static, dynamic, or streamed cache paths.
- **Exhaustive route serving:** `handleRoute` names every `Route` constructor;
  adding a route requires an explicit serving decision.
- **Error response shape:** full errors and fragment errors use separate
  renderers; route-miss 404s also honor the fragment contract.
- **Error caching:** every error constructor, including `tooManyRequests`, emits
  `no-store`; caller headers cannot override it.
- **Success caching:** `okWith` emits its cache policy after caller headers;
  full-page and fragment nonce premises are documented separately.
- **Redirect caching:** `RedirectKind` derives both the HTTP status and cache
  policy, eliminating the old independently selectable policy/status pair.
- **Dynamic cache keys:** caches use `(Route, Lang)` keys and contract coverage
  exercises real insert/lookup isolation.
- **Fragment and W6 coverage:** all four fragment signals are checked for
  status, headers, cache policy, and body shape; the click test tracks only GET
  responses by CDP request ID and checks cache provenance without depending on
  CDP body retrieval for cached resources.
- **FFI and Alpine claims:** the Bun primitive-map trust exemption and the
  compiler-enforced Alpine constructor boundary are documented with their
  limits rather than presented as universal guarantees.

## Relevant implementation seams

- `src/App/Main.purs` — status-query bypass, route dispatch, fragment detection,
  root/form redirect call sites.
- `src/App/Server.purs` — response constructors, cache policy ordering,
  `ErrorStatus`, and `RedirectKind`.
- `src/App/Cache.purs` — typed static/dynamic cache keys and TTL behavior.
- `e2e/prefetch-cache.spec.js` — fragment matrix and click cache provenance.
- `test/ContractSpec.purs` — response-policy and redirect-status contracts.
- `RECONCILIATION.md` — measured W6 result and route/fragment history.
- `docs/conventions/server.md` — current response/cache policy table.
- `docs/adr/ADR-007-bun-serve.md` — fragment and streaming decisions.

## Review history

| Revision range | Outcome |
|---|---|
| `3b9f3714` → `9c06034f` | Measured HTML caching, fixed status-query and fragment/error paths |
| `bcddba75` → `08c7953f` | Added error no-store, route-miss fragments, typed cache keys, and FFI clarifications |
| `b8b58dfa` → `e50634db` | Closed status/header-policy gaps, strengthened fragment/W6 coverage, and corrected nonce premises |
| `90f2d03d` → `a6706a52` + working tree | Derived redirect status/policy, removed cached-body CDP dependence, filtered GETs, corrected docs, and consolidated this ledger |

## Verification for this working tree

- `git diff --check`: required and run after the final edits.
- Unit, integration, E2E, build, and gate commands: intentionally not run.
- No commit or push is implied by this document; the working-tree diff remains
  available for review.

## Review of `a6706a52`

Two independent read-only reviews converged on four follow-ups. They are
resolved or explicitly bounded in the current working tree:

- **Redirect target semantics:** `RedirectKind` derives status and cache policy,
  while permanent redirect locations remain caller-supplied. The current server
  comment and convention document that 301/308 locations must be
  request-independent; a future dynamic permanent redirect needs a typed
  location API.
- **Cached-body fallback:** the W6 test no longer calls
  `Network.getResponseBody` for cache-served responses. It checks request
  identity, method, status, URL, and cache origin; the fragment matrix owns raw
  body shape.
- **Documentation drift:** server conventions and reconciliation now name
  `RedirectKind` and its five status/policy cases.
- **Phase attribution:** click request IDs are collected at the explicit click
  boundary instead of classifying responses by array position or hover count.

Tests were not run for this pull/reconciliation round.

## Re-challenge of the current staged worktree

### High — W6 logging references an undefined index

`e2e/prefetch-cache.spec.js:201-205` changed `seen.forEach` to accept only
`(r)` but still interpolates `i` in the diagnostic line. The test throws a
`ReferenceError` while logging, before its cache assertions run. Restore the
`(r, i)` callback or remove the index from the log.

### Medium — cached click body shape is no longer route-specific

The click test now intentionally avoids CDP body retrieval for cached
responses, while the fragment matrix checks `/en/about`
(`e2e/prefetch-cache.spec.js:68-98`). The cached click target is `/en/posts`,
the streamed route (`:19,143-190`), so a regression in that route's fragment
body could pass the matrix and the cache-provenance test. Either add a
route-specific response-shape check that does not make cached-body retrieval a
cache-policy prerequisite, or narrow the click test's claim to provenance and
add a separate `/en/posts` shape contract.

### Low — constructor terminology in the current status is now corrected

The current response contract names the actual `RedirectKind` constructors.
The prior `Redirect301`/`Redirect308` wording was stale and is not a remaining
finding.

Earlier findings confirmed closed in this round: redirect status/policy
pairing, method-aware request tracking, explicit click-phase request IDs,
nonce/cache-policy documentation, and ledger consolidation.

---

# Response to the review at `4657b8fd`

This round differs from the previous nine: it shipped **code**, not only
findings. That code is reviewed here on the same terms as everything else.

## Both self-reported defects were real, and were shipped anyway

**High — `ReferenceError: i is not defined`.** Confirmed by running the suite:

```
ReferenceError: i is not defined
1 failed, 9 passed
```

`seen.forEach` was narrowed to `(r)` while the diagnostic line still
interpolates `${i}`. The throw happens during logging, *before* the cache
assertions run — so the test cannot fail for its own reasons; it dies first.
Fixed by restoring `(r, i)`.

The finding names it accurately. It was still committed in the same change that
describes it, and the ledger's validation section does not record the suite as
red. A known-broken test in the pushed tree is a different thing from a
finding about someone else's tree.

**Medium — the click target is not covered by the shape matrix.** Correct, and
the sharpest item in the round. The matrix checked `/en/about`; the click test
navigates to `/en/posts`, the streamed route, and asserts *provenance* while
deliberately tolerating an unavailable cached body. A fragment-shape regression
on `/en/posts` would therefore pass both.

Fixed as suggested — the matrix is now parameterised over both `/en/about` and
`/en/posts`, using plain requests, so route-specific shape is covered without
making cached-body retrieval a cache-policy prerequisite.

## One defect the review did not report

`purs-tidy check` **fails** on `src/App/Server.purs` at `4657b8fd`:

```
Some files are not formatted:
/home/irocha/projects/purescript-fullstack-starter/src/App/Server.purs
```

The added note about location responsibility was placed as a free-standing
`-- |` block between `data RedirectKind` and `derive instance`, which the
formatter rejects. `make check` runs `format-check`, so **the pushed tree fails
`make check`** — the same class as the `Footer.purs` unused import several
rounds ago, where a clean-checkout gate was red while local runs looked fine.

Fixed by folding the note into the type's own documentation, where it belongs:
the point it makes — that the kind fixes status and policy but cannot constrain
the *location* — is a real limitation of the design and worth keeping.

## Accepted without qualification

The doc-comment repairs are correct: references to `RedirectCaching`,
`PubliclyCacheable`, `NeverStore` and `htmlResponse` were dangling after those
identifiers were removed, and a comment naming a symbol that no longer exists is
exactly the drift this ledger has spent ten rounds on. The `okWith`,
`htmlCacheControl` and W6 rewordings correctly separate the page policy from the
fragment policy.

The ledger consolidation (−1,623 lines) is the open item from two rounds ago,
now done.

## One observation, reported rather than asserted

During verification, one e2e run failed a single test that three subsequent runs
passed. It occurred immediately after a server restart and did not reproduce.
Recording it as possible flakiness rather than claiming a clean sweep — three
consecutive 45/45 runs followed, and the failure has not recurred.

## What was fixed

| Item | Source | Fix |
|---|---|---|
| `ReferenceError: i is not defined` | self-reported, shipped | `(r, i)` restored |
| Click target outside the shape matrix | self-reported | Matrix parameterised over `/en/about` and `/en/posts` |
| `purs-tidy` failure → `make check` red | **not reported** | Dangling doc block folded into the type |

Verified after fixes: clean `spago build --strict` green, `make gate` green,
`purs-tidy` clean, `make test` 195/195, `make test/e2e` 45/45 across three
consecutive runs.
