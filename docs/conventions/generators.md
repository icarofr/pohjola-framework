# Generators — scaffolding & codegen contracts

## Scaffold a new feature

`scripts/auto-scaffold.js` is the canonical feature generator (Bun). Invoke it via
`make new-feature` — do not add parallel shell generators.

```bash
make new-feature NAME=Team                    # static page (default)
make new-feature NAME=Products TYPE=data      # data-backed page
make new-feature NAME=Team WIRE=1             # auto-wire into Route, Main, I18n, and Head!
make new-feature NAME=Team WIRE=1 CHROME=1    # also wire App.Layout.Shell nav (desktop, mobile, footer)
make new-feature NAME=Team SLUG_FR=equipe     # custom FR slug
```

Creates `src/App/Features/<Name>/` with the standard file split. `WIRE=1` adds
the route constructor and codec in `Data.Route`, both total matches in
`App.Page` (`renderRoute` and `pageRenderer`), the `routeFacts` row, and the
dictionary entries for every language in `allLangs`, then compiles immediately.

**Navigation:** `CHROME=1` with `WIRE=1` adds one entry to `navEntries` in
`App/Layout/Shell.purs` — the desktop navbar, drawer and footer all map over
that list, so there is no second place to edit. Without it, add the entry by
hand per [`chrome-checklist.md`](chrome-checklist.md).

Generated views consume `App.Ui.Templates` (`renderPage` + slot records). Pick the template from
[`page-architectures`](../specs/2026-08-31-page-architectures.md) before editing the scaffold default (`Editorial`).
Do not add raw Tailwind utility chains to feature views; DaisyUI/layout utilities belong inside Templates / `App.Ui`.

`make generator-policy` validates the canonical generator and its boundary
contract. It is not a full proof of the CSS/type system; existing feature views
may still require migration to current recipes.

## Generate PureScript types from SQL Schema

`src/App/Cli/GenSql.purs` is the canonical SQL codegen entrypoint. `make gen-sql`
builds it and runs the CLI under Bun:

```bash
make gen-sql                                  # generate from migrations/ directory
make gen-sql FILE=migrations/001.sql          # generate from specific file
make gen-sql TABLE=comments OUT=src/App/Features/Comments/Types.purs
```

Inspects PostgreSQL DDL `CREATE TABLE` definitions and automatically generates type-safe PureScript domain types, Argonaute `DecodeJson`/`EncodeJson` codecs, and row record mappings.

## File layout

- Static: Page.purs + View.purs (exemplar: About/)
- Data-backed: Types.purs, Service.purs, Page.purs, View.purs (no exemplar
  currently in the tree — see `docs/conventions/data-layer.md`)

ContractSpec enforces feature isolation — see `test/ContractSpec.purs`.

## Decision rule

- Presence of `Service.purs` ⇒ data-backed feature.
- Data-backed ⇒ `Types.purs` must exist.
- `About/` (static, `Page.purs` + `View.purs` only) is the exemplar to diff
  a new feature against, data-backed or not.

## Checklist after scaffolding

- `make gate && bun x spago build && make test` passes.
- No new cross-feature imports (ContractSpec isolation test).
- `make check` passes (lint + formatting).

**Done when**: `make check` is green and the feature renders at each language
prefix (`/en/…`, `/fr/…`, `/pt/…` by default).
