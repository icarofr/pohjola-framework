# ADR-014: Defer I18n splits, package splits, and a CSP-safe build

**Status:** Accepted (deferral) — **two-thirds still in force.** The third
deferral below (keep `script-src 'unsafe-eval'`) is **resolved by ADR-017** and
no longer describes the tree: there is no expression evaluator left to licence,
and `src/` contains neither `unsafe-eval` nor `strict-dynamic`. The I18n split
and the package split are untouched and remain deferred.

## Decision
- Keep Data.I18n as one Dictionary until a private-fork merge conflict forces a split.
- Keep a single package (template copy + git upstream). No Spago split this quarter.
- ~~Keep `script-src 'unsafe-eval'` while Datastar's expression evaluation uses
  `new Function`.~~ **Resolved by ADR-017 (2026-11-30).** The evaluator is gone
  with the transport, so the policy is now `script-src 'nonce-<random>' 'self'`
  and `ContractSpec` fails if either banned directive reappears. What this
  bullet got right survives it: a CSP change still may not land as a silent
  `ContractSpec` edit — it needs an ADR, which is how ADR-017 paid for this one.

## Consequences
Head-sync and chrome copy already derive from `allLangs` / `dict`. That is the
10×-language mitigation for this quarter, and the reason the I18n split can keep
waiting: a new language is a `RouteFacts` row plus dictionary entries, and both
are exhaustive by type.
