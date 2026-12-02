// Build the browser bundle (ADR-017, ADR-019).
//
// ## Why the output name carries a content hash
//
// `static/assets/js/client.js` used to be a fixed name served through a CDN
// with `Cache-Control: public, max-age=31536000, immutable`. Those two facts
// cannot coexist: the name never changes, so every edge PoP keeps the first
// bundle it saw for a year — the HTML is current because the server bundle is
// not cached, while the JavaScript silently stays old.
//
// Hashing the name is what makes the header truthful: a new build is a new
// URL, so a purge is never needed and a stale PoP cannot serve old code.
// `client-manifest.json` records the current name; `App.Layout.Seo` reads it
// through a generated module so the markup and the file always agree.
import { build } from "esbuild";
import { mkdir, readdir, rm, writeFile } from "node:fs/promises";
import { createHash } from "node:crypto";
import { join } from "node:path";

const dir = "static/assets/js";
const manifestPath = join(dir, "client-manifest.json");

await mkdir(dir, { recursive: true });

const result = await build({
  entryPoints: ["scripts/client.js"],
  bundle: true,
  format: "iife",
  write: false,
  // `browser` is what makes esbuild honour `package.json`'s `browser` field,
  // which is how `ui-sdk-trees/tree.js` becomes the dom compile here (ADR-026).
  // `conditions` alone selects package *exports* conditions; it does not remap a
  // file. Without this flag the browser bundle silently got the ssr tree, and
  // the drawer then rendered nothing on open.
  platform: "browser",
  mainFields: ["browser", "module", "main"],
  conditions: ["browser"],
  target: ["es2020"],
  minify: true,
  legalComments: "none",
  logLevel: "info",
});

const code = result.outputFiles[0].contents;
const hash = createHash("sha256").update(code).digest("hex").slice(0, 10);
const name = `client-${hash}.js`;

// Drop previously hashed bundles. They are dead weight in the image and,
// unlike the manifest, nothing references them once a newer build exists.
for (const entry of await readdir(dir).catch(() => [])) {
  if (/^client(-[0-9a-f]+)?\.js$/.test(entry) && entry !== name) {
    await rm(join(dir, entry), { force: true });
  }
}

await writeFile(join(dir, name), code);
await writeFile(manifestPath, `${JSON.stringify({ file: name }, null, 2)}\n`);

console.log(`client bundle written to ${join(dir, name)}`);
