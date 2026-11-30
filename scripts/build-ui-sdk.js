// Compile @ui-sdk/solid's .jsx with Solid 2's own compiler (ADR-019).
//
// ui-sdk ships its Solid build as raw `.jsx` under the `solid` export
// condition. esbuild cannot compile it on its own: Solid 2 moved the JSX
// runtime to `@solidjs/web`, whose `jsx-runtime` entry does not export `jsx`
// for a generic esbuild pass — the JSX has to go through `@solidjs/compiler`,
// the same Oxc pipeline `@solidjs/vite-plugin` uses.
//
// ## One compile, one tree (`generate: "universal"`)
//
// This used to compile twice — `ssr` for the server bundle, `dom` for the
// client bundle — and the adapter picked between them with `isServer`. That
// is exactly the split `App.Layout.Document` warns about: two trees that only
// *look* the same. They did look the same: rendered side by side, the server
// and client versions of the carousel produced byte-identical markup with
// identical `_hk` keys. The difference was the *instructions*: the `dom` build
// emits `createRenderEffect`/`insert` calls that claim nodes, the `ssr` build
// emits strings, and ui-sdk's parts use `isHydrating()`/`isServer()` branches
// internally that resolve differently between the two. Result: `/en/marine`
// hydrated "successfully" and then emptied `<body>` to 0 bytes.
//
// `universal` is Solid 2's answer: one output that renders to a string on the
// server and hydrates in the browser, with the same call shape on both sides.
// Both bundles import the same file, so the server cannot emit a tree the
// client does not expect. The adapter no longer needs `isServer`, and the
// "two halves" comment in `App.Ui.Sdk` is obsolete.
//
// Generated output lands in `output/App.Ui.Sdk.Generated/` and is imported
// through the `#ui-sdk/*` subpath aliases in `package.json`.
import { transformAsync } from "@solidjs/compiler";
import { mkdirSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";

const SRC = "node_modules/@ui-sdk/solid/dist/solid";
const OUT = "output/App.Ui.Sdk.Generated";

// Only the components the app actually adopts. Compiling all 66 would ship
// behaviors for dialogs, pickers and waterfalls nobody uses; the seam is
// closed on purpose, exactly like `App.Ui.Templates` is a closed set.
const COMPONENTS = [
  "dialog",
  "drawer",
  "menu",
  "carousel",
  "popover",
  "preferences",
  "collapsible",
  "tooltip",
];

/** Files a component needs, discovered by following its relative imports. */
function closure(entry) {
  const seen = new Set();
  const queue = [entry];
  while (queue.length > 0) {
    const rel = queue.pop();
    if (seen.has(rel)) continue;
    seen.add(rel);
    if (!Bun.file(join(SRC, rel)).size) continue;
    const src = readFileSync(join(SRC, rel), "utf8");
    for (const m of src.matchAll(/from\s+["']\.\/([^"']+)["']/g)) {
      const spec = m[1];
      for (const cand of [spec, `${spec}.js`, `${spec}.jsx`]) {
        if (Bun.file(join(SRC, cand)).size) {
          queue.push(cand);
          break;
        }
      }
    }
  }
  return [...seen];
}

const targets = new Set();
for (const name of COMPONENTS) {
  for (const rel of closure(`${name}.jsx`)) targets.add(rel);
}

// One output tree. A stale `ssr/` or `dom/` from an older build would be
// picked up by a stale alias, so both are removed rather than merely unused.
for (const stale of ["ssr", "dom"]) rmSync(join(OUT, stale), { recursive: true, force: true });

let compiled = 0;
for (const rel of targets) {
  const src = readFileSync(join(SRC, rel), "utf8");
  const dest = join(OUT, rel.replace(/\.jsx$/, ".js"));
  mkdirSync(dirname(dest), { recursive: true });

  if (rel.endsWith(".js")) {
    writeFileSync(dest, src);
    continue;
  }

  const res = await transformAsync(src, {
    filename: rel,
    generate: "universal",
    hydratable: true,
  });
  // The compiler rewrites JSX but leaves relative `.jsx` specifiers alone;
  // they must point at the compiled `.js` beside them.
  writeFileSync(dest, res.code.replace(/(from\s+["'][^"']+)\.jsx(["'])/g, "$1.js$2"));
  compiled++;
}

console.log(`ui-sdk compiled (universal): ${compiled} jsx of ${targets.size} files`);

// The generated tree needs no package scope: the adapter imports it through a
// plain relative specifier, which resolves from both `src/App/Ui/` and
// `output/App.Ui.Sdk/` because both are two levels below the repo root.
// Stale scopes from earlier layouts are removed so nothing shadows it.
rmSync(join("output", "package.json"), { force: true });
rmSync(join("output", "App.Ui.Sdk", "package.json"), { force: true });
rmSync(join(OUT, "package.json"), { force: true });
