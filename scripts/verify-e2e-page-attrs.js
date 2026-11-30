#!/usr/bin/env bun
/**
 * e2e/src drift gate for the data-page-* document contract.
 *
 * App.Layout.Shell emits `data-page-title` and `data-page-lang` on `#content`,
 * and the e2e specs assert on them to prove a navigation landed on the right
 * document. Nothing statically stops a spec from asserting on an attribute the
 * app no longer emits, which is exactly how e2e/i18n.spec.js broke CI once: it
 * kept asserting on synced metadata after the sync was removed.
 *
 * This catches that one mechanical slice — a dead data-page-* reference. It
 * does NOT catch behavioural drift (an attribute that still exists but whose
 * value no longer changes the way a test expects); that class needs a real
 * browser and stays Playwright's job.
 *
 * The source of truth moved with the architecture: ADR-017 retired
 * App.Datastar (and with it the fragment-swap contract) and moved these
 * attributes onto the shell, so the scan follows them there.
 */
import { globSync, ok, readText, rel, ROOT } from "./lib/repo.js";

const SHELL_PURS = `${ROOT}/src/App/Layout/Shell.purs`;

const shellSource = await readText(SHELL_PURS);
const definedAttrs = new Set(shellSource.match(/"(data-page-[a-z-]+)"/g)?.map((m) => m.replaceAll('"', "")) ?? []);

if (definedAttrs.size === 0) {
  console.error(
    `Error: found no "data-page-..." attribute in ${SHELL_PURS}. ` +
      "Either the shell moved/was renamed, or this script's pattern needs updating.",
  );
  process.exit(1);
}

const specFiles = globSync("e2e/*.spec.js").sort();
const unknownRefs = [];

for (const file of specFiles) {
  const content = await readText(file);
  const found = new Set(content.match(/data-page-[a-z-]+/g) ?? []);
  for (const attr of found) {
    if (!definedAttrs.has(attr)) {
      unknownRefs.push({ file: rel(file), attr });
    }
  }
}

if (unknownRefs.length === 0) {
  ok(
    `e2e specs only reference live data-page-* attributes (${[...definedAttrs].join(", ")}).`,
  );
} else {
  console.error(
    "e2e spec(s) reference a data-page-* attribute App.Layout.Shell no longer emits:",
  );
  for (const { file, attr } of unknownRefs) {
    console.error(`  ${file}: "${attr}"`);
  }
  console.error(
    `Currently emitted: ${[...definedAttrs].join(", ") || "(none)"}. ` +
      "Update the spec to match the current contract, or restore the attribute if this was unintentional.",
  );
  process.exit(1);
}
