# ADR-003: Taming JS libraries via FFI — pattern and rules

**Status:** Accepted
**Date:** 2026-08

## Context

PureScript's native ecosystem is thin; npm's is vast — and we run 100% on
Bun, whose native API surface (`Bun.password`, `Bun.file`, `bun:sqlite`,
`Bun.sql`) is itself a taming target. Uncontrolled FFI would erode every
guarantee in `docs/GUARANTEES.md`. Controlled FFI is how we get the JS
ecosystem's coverage without giving up compulsory strictness.

## Decision

All FFI follows `docs/ffi-taming-guide.md`:

1. **Target priority:** PS-first library → Node built-in → Bun-native (when
   it offers something Node doesn't) → npm package.
2. The `.purs` signature is the contract; the `.js` side calls library
   functions and returns primitives/plain objects. **No app logic in JS.**
   (Exception: the `POHJOLA_DEV` live-reload SSE stream in `ServerBun.js` — a
   held `ReadableStream` the browser keeps open, not a response body. ADR-017
   removed the other streaming exception: `streamResponseImpl` existed to
   interleave a shell with fetched content, and there are no fragments left to
   interleave, so every response `App.Server` produces is one complete document
   string. A second exception covers `cachedAsset`/`isUnsafeRel`/`devStaticPath`,
   also in `ServerBun.js`: `Bun.serve`'s `routes` table requires a plain JS
   function value per path, and `Bun.file`/`Response`/`ETag` construction are
   native JS-object operations with nothing on the PS side to decode into.
   `isUnsafeRel`'s path-traversal check is the one piece of real decision logic
   here — narrow, single-purpose, called from both functions rather than
   duplicated, not the open-ended app logic this rule guards against.)
3. Decode at the boundary (`Foreign` / `open-foreign-generic`); return
   `Aff (Either AppError a)`. Never throw across the boundary. One named
   exception exists — primitives produced by `Bun.serve` itself — bounded in
   `docs/GUARANTEES.md` § "FFI marshalling". It does not extend to library
   output or any third-party data.
4. `ffiAllowlist` entry in `Policy.Contract` (gate-enforced) + an ADR per tamed
   library. The entry ships with its caller: ADR-023 deleted two entries
   (`App.Ui.Sdk`, `App.Browser.PlateInvoker`) together with the modules that
   used them, and a listed module with no caller is a claim the tree does not
   support.

## Consequences

- The gate fails any `foreign import` outside the allowlist.
- `docs/GUARANTEES.md` clause 3 scopes the runtime-safety claim: it covers
  PureScript code + allowlisted boundaries with decoders.
- One tamed module that skips decoding voids the claim — the recipe is
  mandatory, not advisory.
