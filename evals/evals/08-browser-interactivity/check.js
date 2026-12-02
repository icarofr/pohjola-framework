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
// lists everything. A feature gets there with a `Signal` in the one tree, a
// platform mechanism (Invoker Commands, `<dialog>`, `<noscript>` anchors), or a
// `@ui-sdk/solid` primitive behind `App.Ui.Sdk` — never a hand-written
// reimplementation of one.
//
// The seam's history is the point of these next assertions, and it went
// accepted → withdrawn → accepted. ADR-023 withdrew it when the photo stage (its
// only caller) was deleted. ADR-024 restored it when the chrome adopted the same
// primitives, which is why an assertion that pinned "no seam on the shelf" is
// now the wrong fact to assert: it encoded a state, not a law. What is a law is
// that whatever the seam binds has a caller, and that the deleted stage stays
// deleted.
await t.contains("docs/adr/ADR-017-retire-datastar.md", "one tree", "ADR-017 records the single-tree rule");
await t.contains(
  "docs/adr/ADR-019-ui-sdk-behaviors.md",
  "restored in scope by ADR-024",
  "ADR-019 records the withdrawal AND the restoration",
);
await t.contains(
  "docs/adr/ADR-024-ui-sdk-for-all-chrome-behaviors.md",
  "ADR-024",
  "ADR-024 is the decision that restored the seam",
);
// The seam exists, and it is not decorative: something in the chrome imports it.
await t.cmd("the ui-sdk seam has a caller in the chrome", async () => {
  const shell = await (await import("../../../scripts/lib/repo.js")).readText("src/App/Layout/Shell.purs");
  return /Sdk\.(renderDrawer|renderMenu|chromePreferences)/.test(shell);
});
await t.globAbsent(
  "src/**/*.{purs,js}",
  /PlateStage|PlateInvoker|plateStage/,
  "the unreachable stage and its delegation are deleted, not stubbed (ADR-023)",
);

await t.cmd("gate + unit suite are green", policyGreen);

t.finish();
