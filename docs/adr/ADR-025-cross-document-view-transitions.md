# ADR-025: Cross-document View Transitions, behind a flag

**Status:** Accepted — merged and deployed, **off by default**, enabled per
deployment with `VIEW_TRANSITIONS=true`.

## Context

ADR-017 retired the Datastar client router. It bought a lot — one type-checked
rendering tree, no `'unsafe-eval'`, native history and scroll restoration — and
it cost one thing that ADR-021 acknowledged but did not replace: **continuity**.
The old router replaced `#content` in place, so a navigation never tore the
document down. Today every click is a cross-document navigation, and the browser
paints a blank frame between the old and the new document.

The obvious move is to reintroduce a router. That was rejected for the reasons
ADR-021 gives in full: a router means intercepting a navigation the browser
already does well, a second path grammar, and a second rendering model. None of
those costs are actually about the *transition* — they are about *interception*.

This ADR records the alternative that pays for continuity without interception.

## Decision

Use **cross-document View Transitions**. `@view-transition { navigation: auto }`
tells the browser to apply a transition to a navigation it is already
performing. Nothing is intercepted: the click is a real request, the browser
replaces the document, and the transition is a paint-level decoration applied
afterwards.

It is implemented behind `VIEW_TRANSITIONS` (`src/App/Layout/ViewTransition.purs`),
**off by default**. The flag gates emission of both the ruleset and the header's
`data-site-shell` name, so flipping it off is a real revert rather than a
comment-out — asserted in `test/ContractSpec.purs`.

### The flag is configuration, not a source constant

The first prototype hardcoded the flag as `false` in both `productionChrome` and
`devChrome`, reachable only by editing source and rebuilding. That made the
"off by default" claim trivially true and the "on" path untestable in the place
that mattered: a deployment. `chromeFor` took a single Boolean (dev or not),
conflating two independent questions — *is this a development server* and
*should navigations cross-fade* — with the result that no production process
could ever obtain a `Chrome` with the flag on.

`VIEW_TRANSITIONS=true` now answers the second question on the live server, on
the error pages, and in the static export, through one parser and one
constructor (`chromeForConfig`). It is deliberately orthogonal to
`POHJOLA_DEV`: live-reload stays a development affordance and is not reachable
through an environment variable, while the transition flag does not require a
dev server to test. Parsing is **fail-closed** — `1`, `yes`, and `on` are
plausible things to type, and all of them warn and stay off, because the failure
mode of a stray flag must not be a silent change to how every page paints.
`test/ViewTransitionsSpec.purs` pins the combination that used to be impossible
(`pohjolaDev: false`, `viewTransitions: true`) and the parser's fail-closed
behaviour.

### The sticky shell is named, the content is not

`[data-site-shell] { view-transition-name: site-shell }` snapshots the header as
its own group, so it morphs in place across the navigation instead of
cross-fading with the body. That single declaration is what makes the shell read
as *persistent* rather than *redrawn*, which is the specific property of the old
router that was worth keeping.

### Duration and motion

180ms, and none under `prefers-reduced-motion: reduce`. The transition exists to
cover the document commit, not to be noticed.

## Consequences

### Gains

- **Continuity without a router.** No click interception, no second rendering
  model, no history ownership, no `'unsafe-eval'`. The document model of
  ADR-021 is untouched, which is why this composes with Speculation Rules rather
  than competing with it: the prefetch gets the response ready, the transition
  covers the swap.
- **A real revert path.** The flag is off, tested in both states, and costs
  nothing when off.
- **A deployment can turn it on.** `VIEW_TRANSITIONS=true` covers the live
  server, error pages, and the static export through one parser, so "evaluate
  this in production" is a configuration change rather than a code change. The
  static export reads the same variable, so a prerendered host and a server
  cannot disagree about what is shipped.
- **Zero JS.** Two Head events (`pageswap`, `pagereveal`) are observed but no
  client code is shipped for it.

### Losses and risks

- **Opt-in deprecation.** Cross-document View Transitions ship in Chromium;
  Firefox and Safari treat the rule as unknown and navigate normally. Degradation
  is graceful but the effect is Chromium-only today.
- **Global `view-transition-name` is exclusive.** Two named groups with the same
  name in one document is a spec error, so any future named element must not
  collide with `site-shell`.
- **It is not the router.** In-place DOM persistence is still gone: form state in
  `#content`, focus, and scroll position inside a swapped section are not
  preserved across a real navigation. The flash is hidden; the teardown is not.

## Alternatives considered

| Option | Why not |
|---|---|
| Reintroduce a client router | Reverses ADR-021 for a paint-level gain; costs a second rendering model and click interception. |
| `rel=prefetch` at load | Measured and deleted before (ADR-007 amendment): fetches every route for a visitor who may click none. |
| Do nothing | Defensible, and it is the current shipped state: off by default until the 180ms cross-fade is judged in a real deployment, which `VIEW_TRANSITIONS=true` now makes possible without a code change. The ADR exists so the next person does not re-derive the trade. |
| Hardcode the flag in `Chrome` records | What the prototype did first. It makes "off by default" unfalsifiable and leaves no way to judge the effect where it matters, so the feature can only ever be evaluated by the people who can edit and rebuild it. |
