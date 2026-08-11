# ADR-011: Distribution model — fork-and-delete template, not an extracted package

**Status:** Accepted
**Date:** 2026-08-11

## Context

The framework and the demo application live in one repository. `App.Html`,
`App.Server`, `App.RoutePolicy`, the FFI modules, the gate, and ContractSpec are
reusable infrastructure. `App.Features.{Home,About,Contact,Legal,Posts}`,
`Data.Content`, and the EN/FR dictionary are one specific site.

Starting a new application therefore begins with deletion: remove four or five
features, strip the copy, rewrite `Data.Route`. That is unremarkable once and
tedious by the fourth time. The question was raised while assessing whether this
repository is fit to be the base for all future applications, so it deserves an
explicit answer rather than a default.

## Options considered

### 1. Fork-and-delete template (chosen)

The repository is a template. `make new-app` documents the deletion sequence;
the infrastructure is copied wholesale into each new project and diverges from
that point.

### 2. Extract `App.*` into a Spago package

Publish the infrastructure as a dependency. New applications depend on it and
contain only `Features/`, routes, and content.

### 3. Monorepo with a shared workspace package

One repository, multiple applications, shared local package.

## Decision

**Fork-and-delete template.** Deletion is a documented step, not an accident.

The deciding argument is that at ~4,600 LOC the infrastructure's most valuable
property is that one developer can read all of it in an afternoon. That property
is what makes the project safe to build on — more than any documentation does.
Extraction actively erodes it:

- A published package's internals stop being read. The moment `App.Html` is a
  dependency rather than a file in the tree, nobody opens it, and the
  auditability that justifies a hand-rolled ADT (ADR-001) becomes theoretical.
- Extraction forces premature API decisions. Which of `RoutePolicy`,
  `RequestCtx`, and `StreamSpec` are public? Every answer freezes a shape that
  has existed for weeks and been exercised by exactly one application.
- Versioning cost lands immediately and benefits arrive later. With one
  application there is nothing to share; the package overhead is pure loss until
  application three or four exists.
- Divergence is a feature at this stage. Application two will want the
  infrastructure *changed*, not parameterised. A template lets it fork and
  change freely; a package turns that into an upstream negotiation, and the
  usual result is a config option nobody else needs.

Option 3 was rejected for the same reason as 2, plus a shared workspace couples
release cycles across unrelated applications.

## Consequences

- `docs/SETUP.md` gains a "starting a new application" section: what to delete,
  in what order, and what must be rewritten (routes, dictionary, content,
  `policyFor`, `navigationFor`).
- Infrastructure improvements do **not** propagate to already-forked
  applications. Accepted cost. Improvements that are genuinely general get
  backported by hand, which is honest work rather than hidden coupling.
- Each application owns its own gate and ContractSpec, so it can tighten or
  relax guarantees for its own context without asking anyone.
- **Revisit when:** a third application exists AND at least two want the same
  infrastructure change. Two applications is coincidence; three with a shared
  need is a package. Until then, extraction is speculative generality — the
  thing this repository's ADRs otherwise consistently refuse.
