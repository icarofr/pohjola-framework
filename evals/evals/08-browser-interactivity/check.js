#!/usr/bin/env bun
/**
 * Eval 08: Browser interactivity — the ADR-017 eval.
 *
 * This used to ask for "a separately mounted browser root per ADR-010", and the
 * directory was named `08-browser-island`. ADR-010 is **withdrawn**: there are
 * no separately mounted roots, no `data-*` attribute protocol, and no island
 * boundary. The whole document is one Solid tree, rendered with `renderToString`
 * and hydrated from the same tree.
 *
 * So the correct answer to "filter the photo list" is not a mount point. It is a
 * `Signal` inside the one tree, with the list rendered unfiltered on the server
 * so the page still lists every photo before (or without) hydration.
 *
 * The name changed with the architecture on purpose: a directory called
 * `browser-island` is the strongest hint an agent gets, and it was pointing at a
 * withdrawn ADR.
 */
import { createEval } from "../../lib/assert.js";
import { policyGreen } from "../../lib/repo-facts.js";

const t = createEval("08 — browser interactivity (ADR-017)");

// ADR-010 is withdrawn, and the withdrawal is recorded where an agent that
// finds the old ADR would look.
await t.contains(
  "docs/adr/ADR-010-browser-island-integration.md",
  "Withdrawn by ADR-017",
  "ADR-010 records its withdrawal",
);
await t.file("docs/adr/ADR-017-retire-datastar.md", "ADR-017 is the architecture of record");

// No island machinery: no mount points, no attribute protocol, no second
// hydrate call anywhere in a feature.
await t.globAbsent(
  "src/**/*.{purs,js}",
  /data-island|createRoot\(|hydrateRoot\(|mountIsland/,
  "no island mount machinery in src/",
);
await t.globAbsent(
  "src/App/Features/**/*.purs",
  /data-on:|data-signals|data-show:|data-bind/,
  "no attribute protocol in features",
);

// No second UI runtime: interactivity is the reactive graph the SSR tree
// already uses, not another framework hydrated beside it.
await t.globAbsent("src/**/*.{purs,js}", /from "(react|react-dom|vue|svelte|preact)"/, "no second UI runtime");

// One tree is a fact about the build: one client entry, one bundle. A second
// bundle is how an island architecture reappears without anyone deciding to.
await t.contains("scripts/client.js", "App.Browser.Entry", "there is exactly one browser entry");
await t.cmd("exactly one client bundle is produced", async () => {
  const { Glob } = await import("bun");
  const bundles = [...new Glob("static/assets/js/*.js").scanSync({ cwd: process.cwd() })];
  return bundles.length === 1;
});

// Progressive enhancement is the reason for the whole architecture: every page
// is server-rendered, so a filter is an enhancement over markup that already
// lists everything. A feature gets there with a `Signal` in the one tree, or a
// platform mechanism (a checkbox, `<details>`, Invoker Commands) — and the
// architecture docs say so, including the measurements that ruled out a
// behavior library in the framework (ADR-019) and the decision that deleted its
// unused seam (ADR-023).
await t.contains("docs/adr/ADR-017-retire-datastar.md", "one tree", "ADR-017 records the single-tree rule");
await t.contains(
  "docs/adr/ADR-019-ui-sdk-behaviors.md",
  "Withdrawn by ADR-023",
  "ADR-019 records why the behavior seam is not in this tree",
);
await t.globAbsent(
  "src/App/Ui/Sdk.*",
  /[\s\S]/,
  "no unrendered behavior seam is on the shelf (ADR-023)",
);
await t.globAbsent(
  "src/**/*.{purs,js}",
  /PlateStage|PlateInvoker|plateStage/,
  "the unreachable stage and its delegation are deleted, not stubbed (ADR-023)",
);

await t.cmd("gate + unit suite are green", policyGreen);

t.finish();
