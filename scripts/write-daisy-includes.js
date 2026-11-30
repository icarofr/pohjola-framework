#!/usr/bin/env bun
import { unlinkSync } from "node:fs";
import { join } from "node:path";
import { daisyInclude, pluginCss } from "./lib/daisy-include.js";
import { ROOT, writeText } from "./lib/repo.js";

const outPath = join(ROOT, "css/daisy.css");
await writeText(outPath, pluginCss(daisyInclude));
for (const stale of ["css/daisy-critical.css", "css/daisy-full.css"]) {
  try {
    unlinkSync(join(ROOT, stale));
  } catch {
    /* already gone */
  }
}
console.log("[daisy] wrote css/daisy.css");
