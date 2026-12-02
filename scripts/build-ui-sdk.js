// Compile @ui-sdk/solid's .jsx with Solid 2's own compiler (ADR-019).
//
// ui-sdk ships its Solid build as raw `.jsx` under the `solid` export
// condition. esbuild cannot compile it on its own: Solid 2 moved the JSX
// runtime to `@solidjs/web`, whose `jsx-runtime` entry does not export `jsx`
// for a generic esbuild pass — the JSX has to go through `@solidjs/compiler`,
// the same Oxc pipeline `@solidjs/vite-plugin` uses.
//
// ## Two trees (`ssr/` and `dom/`), the same split `purs-solid` uses
//
// `purs-solid`'s own Vite plugin (`vite/compile.mjs`) compiles views twice:
// `generate: server ? "ssr" : "dom"`, with `hydratable: true`. That is the
// upstream contract, and this file follows it.
//
// It previously compiled once with `generate: "universal"`, on the theory that
// one output would remove the class of bug where two trees "look" identical.
// The theory does not hold: `universal` emits `createElement`, `createTextNode`
// and `insertNode`, and *no* build of `@solidjs/web` exports any of those names
// (the `dom` pass emits `template`/`getNextElement`, the `ssr` pass `ssr`/
// `ssrHydrationKey`, and both sets exist in both bundles). So every component
// whose closure reaches `popup.js` — dialog, drawer, menu, popover, tooltip —
// failed to import at all, on the server, with
// `Export named 'createElement' not found`. Carousel and collapsible escaped
// only because they never pull in `popup.js`.
//
// The hydration bug the `universal` comment blamed on the two-tree split was a
// real bug, but the cause was a build detail, not the split: the client bundle
// resolved `#ui-sdk/*` through a build-side resolver of its own instead of the
// package scope, so it bundled a `dom` compile while the server shipped `ssr`.
// That duplicate resolution is gone (see `scripts/build-client.js`), and the
// tree each bundle gets is now chosen by the specifier it imports.
//
// Generated output lands next to the compiled adapter:
//   output/App.Ui.Sdk.Generated/ssr/  -> imported by the server bundle
//   output/App.Ui.Sdk.Generated/dom/  -> imported by the browser bundle
// `App.Ui.Sdk.js` picks with `isServer`, exactly like any other Solid import.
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

// A stale tree from an older build would be picked up by a stale import, so
// both are rebuilt from scratch rather than merged.
for (const tree of ["ssr", "dom"]) rmSync(join(OUT, tree), { recursive: true, force: true });

// `isServer` comes from `@solidjs/web`, and purs-solid resolves it through the
// same package condition the bundles are built with, so the adapter and the
// tree it loads agree by construction.
for (const [tree, generate] of [["ssr", "ssr"], ["dom", "dom"]]) {
  let compiled = 0;
  for (const rel of targets) {
    const src = readFileSync(join(SRC, rel), "utf8");
    const dest = join(OUT, tree, rel.replace(/\.jsx$/, ".js"));
    mkdirSync(dirname(dest), { recursive: true });

    if (rel.endsWith(".js")) {
      writeFileSync(dest, src);
      continue;
    }

    const res = await transformAsync(src, {
      filename: rel,
      generate,
      hydratable: true,
    });
    // The compiler rewrites JSX but leaves relative `.jsx` specifiers alone;
    // they must point at the compiled `.js` beside them.
    writeFileSync(dest, res.code.replace(/(from\s+["'][^"']+)\.jsx(["'])/g, "$1.js$2"));
    compiled++;
  }
  console.log(`ui-sdk ${tree} tree: ${compiled} jsx of ${targets.size} files`);
}

// The generated tree needs no package scope: the adapter imports it through a
// plain relative specifier, which resolves from both `src/App/Ui/` and
// `output/App.Ui.Sdk/` because both are two levels below the repo root.
// Stale scopes from earlier layouts are removed so nothing shadows it.
rmSync(join("output", "package.json"), { force: true });
rmSync(join("output", "App.Ui.Sdk", "package.json"), { force: true });
rmSync(join(OUT, "package.json"), { force: true });
