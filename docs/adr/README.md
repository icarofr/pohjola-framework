# ADRs

| ADR | Title | Status |
|-----|-------|--------|
| [000](ADR-000-no-custom-browser-js.md) | No custom browser JS | Accepted (amended by 017: the seam is `App.Layout.Shell`, not a data-attribute vocabulary; the CSP story now rests on nonce + `'self'` with no `unsafe-eval`) |
| [001](ADR-001-hand-rolled-html-adt.md) | Hand-rolled Html ADT | Accepted (amended by 017: the ADT and its `el`/`attr` builder are deleted; the escaping guarantee now lives in Solid's value boundary plus an `innerHTML` ban, and every module emits typed `Solid.DOM.HTML`) |
| [002](ADR-002-auth-shape.md) | Auth shape | Accepted — session lifecycle implemented; CSRF is `sameOriginOk` on mutating POST |
| [003](ADR-003-ffi-taming.md) | FFI taming | Accepted |
| [004](ADR-004-sessions.md) | Sessions | Accepted (superseded by 002's Amendment — different, incompatible shape; implemented) |
| [005](ADR-005-csrf.md) | CSRF | Accepted — `Sec-Fetch-Site` primary, `Origin` secondary, implemented as `App.Server.sameOriginOk` |
| [006](ADR-006-middleware-shape.md) | Middleware shape | Accepted |
| [007](ADR-007-bun-serve.md) | Bun.serve | Accepted |
| [008](ADR-008-component-architecture.md) | Component architecture | Accepted (Layout amendment superseded by 012) |
| [009](ADR-009-bun-sql-data-layer.md) | Bun.sql data layer | Accepted — Phase 3A; 3B pending |
| [010](ADR-010-browser-island-integration.md) | Browser-island integration | Withdrawn by 017 — never implemented |
| [011](ADR-011-alpine-ajax-frozen-transport.md) | Alpine AJAX frozen transport | Superseded by 015, which 017 supersedes in turn |
| [012](ADR-012-semantic-ui-contracts.md) | Semantic UI contracts | Accepted |
| [013](ADR-013-compiler-first-policy.md) | Compiler-first policy | Accepted |
| [014](ADR-014-deferred-splits-and-csp.md) | Defer I18n splits, package splits, and a CSP-safe build | Accepted (deferral) — the CSP half is resolved by 017; the I18n and package deferrals stand |
| [015](ADR-015-datastar-transport-migration.md) | Datastar transport migration | Superseded by 017 — the measurement it recorded is why 017 could argue from numbers |
| [017](ADR-017-retire-datastar.md) | Retire Datastar; render every document with `purs-solid` | Accepted — one tree, server to browser; `script-src 'nonce-…' 'self'` |
| [018](ADR-018-one-stylesheet.md) | One stylesheet | Accepted — one `css/input.css` entry, inlined in production, linked in dev |
| [019](ADR-019-ui-sdk-behaviors.md) | ui-sdk behaviors behind a PureScript seam | Withdrawn by 023, restored in full scope by 024 — 024's chrome adoption proved the seam's cost argument wrong for this repo |
| [020](ADR-020-prefetch-is-request-shaped.md) | Prefetch is request-flavoured, not router-flavoured | Superseded by 021 — kept as the measurement record |
| [021](ADR-021-navigation-is-a-document-request.md) | Navigation is a document request; the "SPA feel" is prefetch | Accepted — an MPA with one nonced Speculation Rules block, `eagerness: "moderate"`, no router |
| [022](ADR-022-dashboard-data-seam.md) | A rich dashboard is a document; its data seam is the form contract | Accepted — no JSON sibling, no client-owned fetch; `Serializable` ADT rule fixed for any future wire seam |
| [023](ADR-023-delete-unreachable-stage.md) | Delete the unreachable photo stage, its invoker, and the ui-sdk seam | Superseded by 024 on the ui-sdk half — the seam returns because the chrome needs it; the stage deletion stands. **Re-checked 2026-12-01, still holds:** every ui-sdk disclosure omits its panel from server markup while closed, so `Menu`/`Collapsible` would break the no-JS language switcher. **Numbering note:** `vog` carries its own ADR-023 (`vog/docs/adr/ADR-023-photo-stage-stays.md`) keeping the same three modules, because there the Stay page renders them. Same number, same question, opposite evidence — read the repo's own copy. |
| [024](ADR-024-ui-sdk-for-all-chrome-behaviors.md) | ui-sdk primitives for all chrome behaviors | Accepted — every interactive chrome control (drawer, theme menu, language menu, theme preference) is a ui-sdk primitive behind `App.Ui.Sdk`; supersedes the ui-sdk half of 023 |
<<<<<<< HEAD
| [027](ADR-027-language-switch-keeps-scroll.md) | A locale switch keeps the scroll position | Accepted — `data-keep-scroll` on the language anchors plus `App.Layout.LangScroll`; restores the contract ADR-017 deleted, in all three repos. Index note: 026 is the ui-sdk component trees and is cited from `App.Ui.Sdk`, so this row comes after it in number but not in this table |
||||||| parent of d5f10db62 (proto(view-transitions): cross-document transitions behind a flag, off by default)
=======
| [025](ADR-025-cross-document-view-transitions.md) | Cross-document View Transitions, behind a flag | Accepted — `@view-transition { navigation: auto }` recovers navigation continuity without reintroducing a router; implemented in `App.Layout.ViewTransition`, **off by default**, enabled with `VIEW_TRANSITIONS=true` |
>>>>>>> d5f10db62 (proto(view-transitions): cross-document transitions behind a flag, off by default)

No ADR-016 here: that number is taken by an application-specific page-template
decision in the tree this architecture was proven in, and the framework has no
equivalent template to add. The framework's closed template set is
`Policy.Contract.uiTemplateModules` plus ADR-012.
