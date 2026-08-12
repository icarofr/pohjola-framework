# Reconciliation — accepted ADRs vs. the code that exists

Produced after a full read of all 11 ADRs, all 8 convention docs, the FFI
guide, `AGENT_CONTEXT.md`, the eval suite, CI, and the venom/Playwright test
inventory.

The finding that motivates this document: almost every defect in
`CHALLENGES.md` traces back to **an accepted ADR describing a system slightly
different from the one that exists** — not to code quality. The work is
therefore reconciliation: for each conflict, decide whether the ADR or the code
is right, then change the other one.

Each decision below states the conflict, the options, a recommendation, and the
reasoning.

**Status: D1–D7 were accepted and implemented** in `74319b92` (documentation
reconciliation) and `95312a95` (D3, the closed `Flag` type). W1, W3, W4 and W6
followed. This preamble previously read "Nothing here is implemented", which
survived the implementation commits unchanged — the document whose purpose is
tracking documentation-versus-code drift had drifted about its own status.

---

## D1 — ADR-000's CSP statement contradicts its own addendum

**Conflict.** `ADR-000:28` (Consequences) states the CSP is
`script-src 'self' 'unsafe-inline' 'unsafe-eval'`. The addendum at `:69`
records that `unsafe-inline` was dropped in favour of per-request nonces.
`src/App/Server.purs:108` and `test/ContractSpec.purs:108` implement the
addendum.

**Options.**
- (a) Update the Consequences section to match the addendum.
- (b) Fold the addendum into the ADR body and rewrite it as one coherent
  document, keeping a dated note of the original policy.

**Recommendation: (b).**

An ADR whose Consequences contradict its own addendum will keep misleading
anyone who reads top-down — which is what agents do. The addendum is newer,
correct, and better argued; it should *be* the decision rather than a
postscript. The dated note preserves the history without leaving a false
statement in the document.

---

## D2 — ADR-000's threat model cites a deleted mechanism

**Conflict.** `ADR-000:42` states "The unsafe HTML constructor is gate-banned
outside 6 allowlisted modules", and Vector A describes "an unsafe-HTML call
inside an allowlisted module passing user-influenced data". That constructor
was removed entirely in `ae78c5b8`; the gate now bans the *word* anywhere in
`src/`, and GUARANTEES clause 4 states the ADT has no escape hatch. Vector A
describes something structurally impossible.

**Options.**
- (a) Delete Vector A.
- (b) Rewrite it as *closed — no such constructor exists*, preserving the
  reasoning and the fact that it was considered.

**Recommendation: (b).**

Vector A being closed *by construction* is a stronger security claim than the
ADR currently makes. Deleting it would lose the record that the vector was
analysed. This is the repository's posture having improved without the
documentation noticing.

---

## D3 — Vector B: closed by convention, not by construction

**Conflict.** `ADR-000` names Vector B — "user data flowing into an Alpine
constructor argument (currently doesn't happen, but `xData :: String -> Attr`
accepts anything)" — and partially rests its acceptance of `unsafe-eval` on it:

> The vector `unsafe-eval` amplifies (Vector B) is already closed by the
> absence of user data in Alpine constructor arguments.

Nothing structurally prevents Vector B. It is closed by convention only. This
is the same issue reported as Medium #3 in `CHALLENGES.md`, which was filed
without knowledge that the ADR had already named it.

**Options.**
- (a) Leave as-is; ensure no document claims a stronger boundary than exists.
- (b) Close it structurally — an abstract expression type plus a **closed**
  `Flag` sum type, so identifiers cannot carry expression syntax — then amend
  ADR-000 to "closed by construction".

**Recommendation: (b)**, with one correction to an earlier claim of mine.

**Closing Vector B does not reopen the `unsafe-eval` decision.** Alpine's
standard build evaluates *all* attribute expressions through `new Function()`
regardless of how those expressions were constructed, and the CSP build cannot
call `fetch`, which `prefetchHover` requires. That reasoning is untouched by
this change. The benefit is narrower and still worth having: ADR-000 stops
depending on a convention holding, and the guarantee becomes checkable by the
compiler rather than by reviewer vigilance.

A closed `Flag` type is preferred over validating strings: a `Maybe Flag` smart
constructor pushes `Maybe` handling into views for no benefit, whereas a closed
sum type is total, needs no validation, and matches how `Route` already works.

---

## D4 — ADR-007 documents `this.href`; the test suite forbids it

**Conflict.** `ADR-007:27` documents `spaLink` as emitting
`@mouseenter="fetch(this.href)"`. `test/ContractSpec.purs:407` asserts the
rendered output **must not** contain `fetch(this.href)` and **must** contain
`$el.href`, with a comment explaining the entity-escaping involved.

**Options.**
- (a) Amend the ADR to `$el.href`.
- (b) Change the code to `this.href`.

**Recommendation: (a), decisively.**

`$el` is Alpine's documented element reference and is correct inside attribute
expressions; `this` is not reliable there. The test is deliberate and reasoned.
This is a one-word amendment that removes the sharpest form of drift in the
repository — a test actively defending against its own ADR. Anyone
implementing ADR-007 as written today gets a red build.

---

## D5 — ADR-007's `renderErrorFragment` does not exist (but the behavior does)

> **HISTORICAL — resolved.** `renderErrorFragment` now exists
> (`src/App/Layout/Page.purs:124`) and is used by `handleFragment` and the
> route-miss 404. The conflict below describes the state *before* W1
> (`df7c1040`); it is kept as the record of how the decision was reached, not
> as current state.

**Conflict (as it stood).** `ADR-007:45` named `renderErrorFragment` as the
mitigation for streamed-status risk. No such function existed at the time.

**Verified:** the behavior it describes *does* exist under a different name.
`renderListContent` (`src/App/Features/Posts/Page.purs:58-69`) returns
`renderPostsError` — a `container` div, genuinely fragment-shaped — for
non-2xx, decode failure, and network error alike, injected between the shell
halves. The streaming error path works as the ADR intends.

**Options.**
- (a) Amend the ADR to name the real mechanism.
- (b) Rename the code to match the ADR.

**Recommendation: (a).**

Nothing is broken. This is a naming ghost, not a missing feature — and
mistaking it for a missing feature would produce a duplicate implementation of
working behavior.

**A separate, real bug surfaced here — since fixed (W1, `df7c1040`).**
`handleFragment`'s error path returned a **full document** via
`renderErrorPage`, so a failed Alpine AJAX fragment request swapped an entire
`<!DOCTYPE>` document into `#content`. The route-miss 404 had the same defect
and was missed by W1, because that path runs before any `Route` exists; it was
fixed subsequently. ADR-007's fragment-shaped-error
principle is right; it was simply never applied to this second path. Tracked as
work item W1 below.

---

## D6 — ADR-007's prefetch claim is not achievable as designed

**Conflict.** `ADR-007:13` claims that moving to `?_frag=1` URL-based fragments
"enables reliable browser-native prefetching". `renderPrefetch`
(`src/App/Layout/Page.purs:143-149`) emits the plain `routeUrl`, and the
comment above it argues the opposite position without amending the ADR.

**Analysis — the code comment is correct.** `spaLink` navigation fetches the
anchor's `href` *with the `x-alpine-request` header*, not the `?_frag=1` URL. A
prefetched `?_frag=1` entry would therefore never be hit by a click. Making the
click fetch `?_frag=1` would push that query string into the history entry,
because `x-target.push` uses the href for both the fetch and the history state.

**Options.**
- (a) Amend ADR-007 to strike the browser-native-prefetch claim, keeping
  `?_frag=1` for its other justified uses.
- (b) Redesign `spaLink` so fragment URLs are prefetchable.

**Recommendation: (a).**

The claim is aspirational and unreachable with the current design. `?_frag=1`
still earns its place — header-free fragment requests for `curl`, tests,
non-header clients, and CDN-friendly caching that does not depend on `Vary`.
Only the prefetch sentence should go.

**This decision is entangled with the cache finding in the appendix.** Read
that before signing off on D6.

---

## D7 — `server.md` propagates the stale CSP claim

**Conflict.** `docs/conventions/server.md` states that the CSP allows
`'unsafe-inline'` because "inline head scripts need inline". Nonces replaced
that.

**Recommendation:** update to match D1. Mechanical; no judgement required.

---

## Appendix — cache header measurement

Run against a local production build (`make build`, Bun 1.4.0) with `curl`.

**Every HTML response carries zero cache directives and zero validators** — no
`Cache-Control`, `ETag`, `Last-Modified`, or `Expires`. Verified on `/en`,
`/en/about`, `/en/posts`, `/en/posts/1`, and on fragment responses (both
header-triggered and `?_frag=1`).

For contrast, a static asset served by Bun's `routes: { dir }`:

```
last-modified: Tue, 11 Aug 2026 18:36:37 GMT
etag: W/"23c16-6a7b6bb5"
```

Bun supplies validators automatically for files it serves; the hand-built PS
responses get none. **The asymmetry is accidental, not a deliberate no-store
policy** — which matters, because it means no one decided this.

### Consequence — MEASURED, and it corrected my reasoning

The header evidence above led me to predict that hover prefetch was wasted work.
**That prediction was wrong.** Measured in Chromium via CDP
(`e2e/prefetch-cache.spec.js`, run in the official Playwright container):

| # | Phase | Served from cache | What it is |
|---|---|---|---|
| 0 | page load | no | `<link rel="prefetch">` fetching `/en/posts` |
| 1 | hover | **yes** (`fromDiskCache` + `fromPrefetchCache`) | hover fetch served from the prefetch cache |
| 2 | click | no | network |
| 3 | click | no | network |

Two corrections fall out:

1. **`<link rel="prefetch">` populates Chromium's prefetch cache even with no
   `Cache-Control` and no validator.** The prefetch cache does not follow
   ordinary HTTP cache-reuse rules here. Reasoning from response headers alone
   predicted the opposite.
2. **The hover fetch is nearly free** — it is served from that prefetch entry
   rather than hitting the network. `prefetchHover` is not the overhead I
   claimed.

**The real defect is the one neither the headers nor the ADR predicted: the
click reuses nothing, and issues _two_ network requests for the same URL.**
That is backwards — the click is precisely what the optimisation exists to
accelerate. The prefetch entry is consumed by the hover, and nothing makes the
response storable for the click that follows.

**Answered.** Isolated by comparing a real mouse click against a programmatic
one that never moves the pointer:

| Scenario | Requests after the click |
|---|---|
| Programmatic click, pointer never moves | **1** — the navigation |
| Hover, move pointer away, programmatic click | **2** — + the hover prefetch |
| Real hover + real click | **3** — + a post-swap re-fire |

A click necessarily follows a hover, so the hover fetch is inherent — that one
is the optimisation working as designed.

The third is not. After the AJAX swap re-renders the header, the new link lands
under the stationary cursor, `mouseenter` fires again, and `prefetchHover`
fetches **the route the user has just navigated to**. Every navigation pays one
wholly redundant request for the page already on screen.

**Fixed.** `App.Alpine.navLink` omits hover prefetch when `target == current`.
It takes a record (`{ lang, current, target }`) rather than two adjacent
`Route` positionals, which would silently invert the behavior if swapped with
nothing to catch it. `spaLink` is unchanged and stays correct for links that
structurally cannot self-target — a post card, a back-link, a CTA.

Applied everywhere a link is rendered from a route that could equal the current
one: header nav (desktop + mobile), footer nav, and the header logo. The logo
was missed on the first pass and caught by the new ContractSpec assertion — on
the home page it points at `Home`, so it self-prefetched. `Footer.render` now
takes the current route in order to make the comparison.

Re-measured in Chromium after the fix:

| | before | after |
|---|---|---|
| total requests for the target route | 4 | **3** |
| during the click phase | 2 | **1** |

`e2e/prefetch-cache.spec.js` now asserts the click costs exactly one request, so
a regression fails the suite rather than quietly costing a request per
navigation.

This still outranks every item in `CHALLENGES.md` — a navigation optimisation
that accelerates the hover but not the click, while issuing two requests per
click, is a larger practical defect than any correctness item filed there. But
note how it was found: the characterization test caught my own incorrect
prediction on its first real run. The lesson is the one this whole document is
about — measure the system rather than reasoning about what its headers imply.

---

## Derived work items (blocked on D1–D7)

| # | Item | Depends on |
|---|---|---|
| ~~W1~~ | ~~Fragment-shaped error for `handleFragment`~~ — **done** (`df7c1040`), and later extended to the route-miss 404, which W1 did not reach because that path runs before a `Route` exists | D5 |
| ~~W2~~ | ~~`?_frag=1` tests~~ — **done**: all four combinations asserted, with status/Content-Type/Vary, in `e2e/prefetch-cache.spec.js` | D6 |
| ~~W3~~ | ~~Promote the cache harness~~ — **done** (`b7ff183b`); the evidence it produced decided W6 | appendix |
| ~~W4~~ | ~~`buttonLink` route-awareness~~ — **done** (`adc57cec`) | none |
| ~~W5~~ | ~~Closed `Flag` type + ADR-000 amendment~~ — **done** (`95312a95`) | D3 |
| W6 | ~~`Vary` on streamed responses~~ — **done**, plus the cache policy it depended on. See "W6 outcome" below | D6, W3 |

*(Superseded: W3 ran first as suggested, and W6 followed on its evidence. Both
are done — see "W6 outcome" below. This ordering advice is kept only as a record
of how the sequence was chosen.)*


---

# W6 outcome — cache policy, decided by measurement

**Result: `Cache-Control: private, max-age=10` on every nonce-bearing HTML
*success* response, plus the missing `Vary: x-alpine-request` on the streamed
one.**

*(Later qualified: errors are also nonce-bearing HTML and carry `no-store`
instead — a transient 5xx must never answer a retry from cache. Redirects
require an explicit `RedirectCaching` choice. The unqualified "every
nonce-bearing HTML response" wording above was accurate when written and false
once the error split landed; the full table is in
`docs/conventions/server.md`.)*

Three measurements were needed, because reasoning about the headers predicted
the wrong answer twice. Each row is a real Chromium run reading CDP's
`fromDiskCache` / `fromPrefetchCache`:

| Policy | Hover | **Click** |
|---|---|---|
| No `Cache-Control` (original) | served from prefetch cache | network |
| `private` alone | network | network |
| `private, max-age=10` | network | **served from disk cache** |

The middle row is the one worth remembering. Adding `private` on its own — the
obviously-correct security fix — made performance *worse*: an explicit
directive with no freshness lifetime and no validator means the response is
never fresh and cannot be revalidated, so nothing is reused and the hover
prefetch becomes pure overhead. Shipping that alone would have been a
regression justified by a security argument, and nobody would have noticed
without the harness.

The final row is what the prefetch design was always supposed to achieve and
never had: the **click** — the thing the user waits on — comes from cache.

## Why each part

**`private` is not negotiable for a full page.** Those embed a per-request CSP
nonce (`renderPage`, `renderShellOpen`, `renderErrorPage`). A shared cache
storing one would replay a single visitor's nonce to every other visitor. CSP
would not break — the cached response carries its own matching header — but the
guarantee would be hollow, since a nonce's whole value is being unpredictable
per response.

*(Later corrected: this originally read "Every HTML response embeds a
per-request CSP nonce", which is false — `renderFragment` emits no `<script>`
tags and so carries no nonce at all. Fragments take `private` as a conservative
default rather than a requirement. The W6 result above was qualified for errors
in an earlier round and this rationale was not, which is the same partial pass.
Both premises are now pinned by ContractSpec.)*

**`max-age=10` is the trade, and it is small.** Within that window the
visitor's own browser reuses one nonce. That is only exploitable by an attacker
who already knows the nonce, and knowing it requires reading the response —
which same-origin policy already prevents, and which would let them inject
immediately anyway. Ten seconds comfortably covers hover-to-click while
bounding staleness on a mostly-static site.

**`Vary` on the streamed route** was the originally-filed W6. `/en/posts` was
the one HTML response missing it, so a cache could serve the full streamed
document to a request that asked for a fragment — the two differ only by that
request header.

**This also settles ADR-007's `Vary`-is-fragile worry.** With `private`, shared
caches do not store these responses at all, so the CDN mishandling that
motivated the concern cannot arise. `Vary` now only guards the browser's own
cache, which handles it correctly.

**`okText` is deliberately untouched.** robots.txt, sitemap.xml, and healthz
carry no nonce and are genuinely public; marking them `private` would cost
shared caching for no benefit.

## Pinned

`e2e/prefetch-cache.spec.js` asserts the exact policy string, that the click is
served from cache, that the streamed route varies on the Alpine header, and
that public documents are *not* marked private. ContractSpec asserts the
constructors carry it. Changing the policy fails both suites — deliberately, so
it is a visible decision rather than a silent shift.
