# ADR-027: A locale switch keeps the scroll position

**Status:** Accepted — implemented in `App.Layout.LangScroll`.

## Context

ADR-017 retired the Datastar client router. Its hand-rolled replacement for
`hx-boost` had a deliberate exception to its own "forward navigation scrolls to
top" rule:

```purescript
-- | Marker dsLangLink puts on language <a>s so dsShellRouterScript keeps
-- | window scroll — a locale swap is the same view, not a new one.
keepScrollAttr :: String
keepScrollAttr = "data-keep-scroll"
```

Every `dsLangLink` carried it. The purs-solid port deleted the router and, with
it, this contract — in this framework and in both forks (`vog` at `d414281`,
`enora-chartier` at `4805df3`). Nothing replaced it, no test noticed, and it
survived through several rounds of navigation work.

Measured before the fix, on all three trees: a visitor 900px down `/en` who
switches language lands at `scrollY 0`. The page is the same page, in another
language, and it throws them to the top.

## Why the browser cannot fix this

ADR-021 says scroll belongs to the browser on a document swap, and that is
still right. It does not help here: the browser cannot tell a locale switch from
a new page. Both are a `GET` of a document. It applies the correct rule for the
common case — a new page starts at the top — and that rule is wrong for this
one case. The distinction is *intent*, and intent is not in the HTTP exchange.

## Decision

Express the intent in markup, and act on it once.

### The marker

`RadioItem` grows `keepScroll`, rendered by the ui-sdk seam as
`data-keep-scroll` on the item's anchor. Only the language menu sets it. The
theme menu items are the same `RadioItem` shape with `keepScroll: false`.

### The carry

`App.Layout.LangScroll` observes a **capture-phase** `click` on a marked anchor
— before the navigation starts — and records `window.scrollY` under the
destination URL. On the next document, if the entry point matches the URL just
recorded, it scrolls back to that offset instead of the top.

The offset is **clamped to the new document's height**. Locales are not the same
height; without the clamp a visitor who was at the end of a long English page
would be asked to scroll to a position a shorter French page does not have.

### `sessionStorage`, not `history.state`

The value belongs to the navigation that is happening, and the new document's
history entry is the browser's to write. Writing it would reintroduce exactly
the history ownership ADR-021 removed.

## Consequences

### Gains

- **The common case is unchanged.** No marker, no behaviour: an ordinary
  navigation is untouched, `history.scrollRestoration` stays the browser's, and
  back/forward still restore natively.
- **Three lines of intent, one small script.** No router, no interception, no
  second rendering model.
- **Pinned.** `e2e/lang-scroll.spec.js` asserts the keep, the ordinary
  navigation landing at top, back navigation restoring, and a direct visit
  unmoved. `ContractSpec` asserts the marker and the script ship.

### Losses and risks

- **It is a judgement, not a browser behaviour.** Any future navigation that
  should *not* start at the top needs the marker; anything that should, must not
  have it.
- **`sessionStorage` is per-tab.** Correct here — this is one tab's scroll — but
  it means a locale switch that opens a new tab does not carry.
- **The guarantee is scoped to scripting, and the scope is deliberate.** There
  are two language paths. The ui-sdk menu carries `data-keep-scroll` and keeps
  the position; the `<noscript>` anchors do not, so a reader with JavaScript off
  lands at the top of the new locale. That is not an oversight in the markup but
  a limit of the mechanism: the contract is a capture-phase listener, and there
  is no listener without scripting. The no-JS path therefore promises something
  narrower and older — *the other language is reachable* — which `nojs.spec.js`
  asserts on the raw markup. Do not "fix" the missing marker by adding it there;
  it would read as a guarantee the mechanism cannot keep.
- **A stale marker would be invisible.** The script reads the URL back, so a
  marker on a link that does not navigate (e.g. the current language, which both
  forks list) is a harmless no-op rather than a jump.

## Wiring trap worth recording

Both the framework and `enora-chartier` build the served document in
`Page.renderDocumentExtraHeadWith`, which passes its **own** `scripts: []` to
`documentHtml`. `Seo.documentOptions` builds the head, not the served document's
script list. Wiring the script into `Seo` alone therefore ships **nothing**,
while every unit test that checks the head still passes — the fix looks applied
and the behaviour does not change. `vog` has no `Page` module and renders
straight from `Seo.documentOptions`, so the same edit is correct there and wrong
in the other two. There is no test that catches this class of mistake; the only
reliable check is to measure the scroll in a browser after wiring.
