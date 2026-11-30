// Build the browser bundle (ADR-017).
//
// The entry is `scripts/client.js`, which is one line: it imports
// `App.Browser.Entry.main` and calls it. All the real work is PureScript, and
// the bundle exists so the served page can ship one deferred module instead of
// an inline script per behaviour.
//
// `conditions: ["browser"]` matters: `purs-solid` resolves `isServer` through
// package conditions, and the browser build must take the client branch. Build
// this AFTER `spago build`, because it consumes `output/`.
//
// The bundle is the whole client: `purs-solid` plus the modules the entry
// reaches. Nothing else is compiled for the browser, so there is no second
// instruction set to disagree with the server's tree.
import { build } from "esbuild";
import { mkdir } from "node:fs/promises";

const out = "static/assets/js/client.js";
await mkdir("static/assets/js", { recursive: true });

await build({
  entryPoints: ["scripts/client.js"],
  bundle: true,
  format: "iife",
  outfile: out,
  conditions: ["browser"],
  target: ["es2020"],
  minify: true,
  legalComments: "none",
  logLevel: "info",
});

console.log(`client bundle written to ${out}`);
