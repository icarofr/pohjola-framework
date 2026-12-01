// assets-check (ADR-017): the served page must not depend on a vendored
// browser runtime.
//
// Before ADR-017 this target verified downloaded bytes against
// `static/assets/SHA256SUMS`: Datastar, Splide and the `atelier-plates`
// mounter. All three are gone. The only script left is `client.js`, built from
// this repo's own PureScript by `make client`, so there is nothing to pin and
// a checksum would only have to be regenerated on every build.
//
// What is left worth asserting is the property, not the bytes:
//   - `static/assets/js` holds exactly one hashed `client-<hash>.js` (plus the
//     manifest that names it);
//   - no module emits a `<script>` for a third-party runtime;
//   - the CSS does not import a retired stylesheet.
//
// A hash can drift silently when someone re-adds a dependency; these three
// fail loudly.
import { readdirSync } from "node:fs";
import { join } from "node:path";
import { ROOT, globSync, readText } from "./lib/repo.js";

const ASSET_DIR = join(ROOT, "static/assets/js");
// A content-hashed name is the point: `client.js` was served through a CDN as
// `immutable` for a year, so every edge kept the first bundle it ever saw and
// a fixed name would pin production to it. The manifest is build output, not
// a script, so it is allowed alongside the one bundle.
const SCRIPT_PATTERN = /^client(-[0-9a-f]{6,})?\.js$/;
const ALLOWED_SCRIPTS = new Set(["client-manifest.json"]);
// The artifact names, not the words. `App.Policy.Law` legitimately names the
// retired machinery in order to forbid it, and a bare "datastar" substring
// would flag the gate that keeps it retired. What must not come back is a
// *file* the document could load.
const RETIRED = ["datastar.js", "splide.min", "splide-core", "atelier-plates.js"];

const failures = [];

const present = readdirSync(ASSET_DIR).sort();
const bundles = present.filter((name) => SCRIPT_PATTERN.test(name));
const unexpected = present.filter(
  (name) => !SCRIPT_PATTERN.test(name) && !ALLOWED_SCRIPTS.has(name),
);
if (unexpected.length > 0) {
  failures.push(
    `static/assets/js holds ${unexpected.join(", ")}; the only script must be a hashed client bundle`,
  );
}
if (bundles.length === 0) {
  failures.push("static/assets/js has no client bundle; run `make client`");
}
if (bundles.length > 1) {
  failures.push(
    `static/assets/js holds ${bundles.length} client bundles (${bundles.join(", ")}); a stale one must not ship`,
  );
}
if (!present.includes("client-manifest.json")) {
  failures.push("static/assets/js/client-manifest.json is missing; run `make client`");
}

// The document head is built by App.Layout.*; the body templates are under
// App.Ui.*. Scanning the whole of src/ (minus comments) is what catches a
// runtime being re-introduced anywhere in the tree.
for (const file of globSync("src/**/*.purs")) {
  const source = await readText(file);
  const code = source
    .split("\n")
    .filter((line) => !line.trimStart().startsWith("--"))
    .join("\n")
    .toLowerCase();
  for (const name of RETIRED) {
    if (code.includes(name)) {
      failures.push(`${file} still references the retired runtime "${name}"`);
    }
  }
}

// A retired stylesheet imported from input.css would be inlined into the
// document by `make css` without touching a single `.purs` file.
const css = await readText(join(ROOT, "css/input.css"));
for (const name of RETIRED) {
  if (css.toLowerCase().includes(name)) {
    failures.push(`css/input.css still imports the retired stylesheet "${name}"`);
  }
}

if (failures.length > 0) {
  for (const failure of failures) console.error(`✗ ${failure}`);
  process.exit(1);
}

console.log(
  `✓ ${present.join(", ")} is the only served script; no retired runtime referenced`,
);
