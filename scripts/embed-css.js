#!/usr/bin/env bun
/**
 * Compile the one stylesheet and embed it into PureScript.
 *
 * The document inlines this string in production, so there is no
 * render-blocking `<link>` on the critical path. Dev links the file instead
 * (see `App.Layout.Head.stylesheetSolid`) so live-reload can swap it.
 *
 * Two failure modes are worth failing the build for:
 *   - an empty or near-empty sheet, which renders an unstyled page while every
 *     other check stays green;
 *   - a sheet that lost a Daisy recipe the templates actually emit, which is
 *     the same bug one step later.
 */
import { unlinkSync } from "node:fs";
import { join } from "node:path";
import { file } from "bun";
import { ROOT, globSync, readText, run, writeText } from "./lib/repo.js";

const distCss = join(ROOT, "dist/css");
const fullPath = join(distCss, "styles.css");
const outPath = join(ROOT, "src/App/Layout/Styles.purs");
const budget = 180000;

run(["bun", "scripts/write-daisy-includes.js"]);
run([
  "bun",
  "x",
  "@tailwindcss/cli",
  "-i",
  "css/input.css",
  "-o",
  fullPath,
  "--minify",
]);

const fullCss = (await file(fullPath).exists()) ? (await readText(fullPath)).trim() : "";
if (
  fullCss.length < 8000 ||
  fullCss.length > budget ||
  !fullCss.includes(".hero") ||
  !fullCss.includes(".drawer")
) {
  throw new Error(
    `[embed-css] stylesheet is ${fullCss.length}B; need .hero and .drawer, under ${budget}B`,
  );
}

// A superseded split sheet would still be linked by a stale dev document.
for (const stale of globSync("dist/css/styles.*.css")) {
  unlinkSync(stale);
}
for (const stale of globSync("dist/css/critical.css")) {
  unlinkSync(stale);
}

const purs = `-- | The one compiled stylesheet, inlined in production. Dev links /css/styles.css.
module App.Layout.Styles (stylesCss) where

stylesCss :: String
stylesCss = ${JSON.stringify(fullCss)}
`;

await writeText(outPath, purs);
console.log(`[embed-css] ${fullCss.length}B inlined`);
