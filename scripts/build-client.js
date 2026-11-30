// Build the browser bundle (ADR-017, ADR-019).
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
// `#ui-sdk/*` needs no plugin. esbuild resolves subpath imports through the
// enclosing package scope, and `output/App.Ui.Sdk/package.json` — written by
// `scripts/build-ui-sdk.js` — gives the copied adapter one. When this file
// carried its own resolver, it silently resolved the alias to a path esbuild
// then bundled from `src/`, which produced a client bundle built from the
// `dom` compile while the server shipped the `ssr` one. Same markup, different
// instructions, `<body>` emptied on hydration. The alias now has exactly one
// definition per scope and no build-side duplicate.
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
