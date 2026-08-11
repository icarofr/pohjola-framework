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
   (Exception: `streamResponseImpl` in `ServerBun.js` orchestrates the
   `ReadableStream` lifecycle, including fetching data and calling PS render
   callbacks, because the Bun `ReadableStream` API requires the producer logic
   to run inside the JS `start` callback).
3. Decode at the boundary (`Foreign` / `open-foreign-generic`); return
   `Aff (Either AppError a)`. Never throw across the boundary.
4. An allowlist entry (gate-enforced) + an ADR per tamed library. The
   allowlist has **two dimensions** — see below.

## Allowlist dimensions: server vs browser

A single flat allowlist made "add a browser adapter" a one-line edit
indistinguishable from "add a server FFI module", despite the two having
completely different blast radii. The Makefile therefore keeps two lists:

| | `FFI_ALLOWLIST_SERVER` | `FFI_ALLOWLIST_BROWSER` |
|---|---|---|
| Runs in | the Bun process | the page sandbox |
| Can reach | filesystem, network, env, DB, the response | DOM and fetch only |
| Primary risks | privilege, injection, undecoded data | bundle cost, CSP, third-party origins, mount/dispose leaks |
| Review bar | ADR + boundary decoder + reachability review | ADR-010 island contract + CSP/asset review |
| Location | `src/App/…` | `src/App/Features/<Name>/Browser/` |
| Current entries | `ServerBun`, `FetchBun`, `Bun`, `Data/SQL` | none |

`FFI_ALLOWLIST_GREP` is derived from the union of the two, so a new entry
cannot be added without declaring which side it belongs to.

Two gate checks enforce this: any `foreign import` outside the union fails, and
any FFI module under a `Browser/` directory that is not under
`src/App/Features/<Name>/Browser/` fails. The second check exists because a
shared browser runtime is an application-wide architecture decision, not a
feature seam — it must not arrive by someone creating `src/App/Browser/`.

**The browser list is empty and must stay empty until ADR-010 is accepted.**
ADR-010 is a proposal; adding a browser entry while ADR-000 (no custom browser
JS) still stands unamended is a review failure, not a judgement call.

## Consequences

- The gate fails any `foreign import` outside the allowlist.
- Adding browser FFI requires amending ADR-000 and accepting ADR-010 first —
  the gate makes that ordering visible rather than relying on reviewer memory.
- `docs/GUARANTEES.md` clause 3 scopes the runtime-safety claim: it covers
  PureScript code + allowlisted boundaries with decoders.
- One tamed module that skips decoding voids the claim — the recipe is
  mandatory, not advisory.
