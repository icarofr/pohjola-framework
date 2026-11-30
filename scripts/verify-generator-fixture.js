#!/usr/bin/env bun
/**
 * Exercise auto-scaffold.js in isolated temp copies — idempotence + strict build.
 */
import { join } from "node:path";
import {
  ROOT,
  cpRecursive,
  listDir,
  mkdtemp,
  readText,
  rmRecursive,
  run,
} from "./lib/repo.js";
import { langTagsFromI18n, minCodecInsertions } from "./lib/wire-live-shape.js";

function assertIncludes(haystack, needle, label) {
  if (!haystack.includes(needle)) {
    console.error(`Missing ${label}: ${needle}`);
    process.exit(1);
  }
}

function assertIncludesAny(haystack, needles, label) {
  if (!needles.some((needle) => haystack.includes(needle))) {
    console.error(`Missing ${label}: ${needles[0]}`);
    process.exit(1);
  }
}

async function runFixture(cwd, name, type, slug, { chrome = false } = {}) {
  const lower = name.toLowerCase();
  run(
    [
      "bun",
      "scripts/auto-scaffold.js",
      `--name=${name}`,
      `--type=${type}`,
      `--slug-en=${slug}`,
      `--slug-fr=${slug}`,
      `--slug-pt=${slug}`,
      "--wire",
      ...(chrome ? ["--chrome"] : []),
    ],
    { cwd },
  );

  const route = await readText(join(cwd, "src/Data/Route.purs"));
  const pageWiring = await readText(join(cwd, "src/App/Page.purs"));
  const i18n = await readText(join(cwd, "src/Data/I18n.purs"));
  const head = await readText(join(cwd, "src/App/Layout/Head.purs"));

  for (const marker of [
    `| ${name}`,
    `${name} -> "${name}"`,
    `"${name}": "${slug}"`,
    `${name} ->\n    { isStatic: `,
  ]) {
    assertIncludes(route, marker, `Route insertion (${name})`);
  }

  const codecCount = route.split(`"${name}": "${slug}"`).length - 1;
  const minCodecs = minCodecInsertions(route);
  if (codecCount < minCodecs) {
    console.error(`Missing Route codec insertion(s): ${name} (expected at least ${minCodecs}, got ${codecCount})`);
    process.exit(1);
  }

  // routeFacts' isStatic drives handleRoute (blanket, no per-route case) as
  // well as staticRoutes and sitemap inclusion — one place to get it right.
  // The arm is multi-line since routeMeta/title/description converged into one
  // record, so the needle matches whitespace rather than a brace on one line.
  const expectedIsStatic = type === "data" ? "false" : "true";
  if (!new RegExp(`${name} ->\\s*\\{[^}]*isStatic: ${expectedIsStatic}`).test(route)) {
    console.error(`Missing Route isStatic (${name}): expected isStatic: ${expectedIsStatic}`);
    process.exit(1);
  }

  // The title is a field of the `routeFacts` arm, so the needle is the record
  // field rather than a standalone `routeTitle` arm.
  assertIncludes(route, `(dict lang).nav.${lower}`, `RouteFacts title (${name})`);
  assertIncludes(pageWiring, `${name} ->`, `App.Page insertion (${name})`);
  assertIncludes(pageWiring, `${name}.`, `App.Page renderer (${name})`);
  assertIncludes(i18n, `${lower} :: String`, `I18n type (${name})`);
  assertIncludes(i18n, `${lower}: "${name}"`, `I18n English (${name})`);

  const i18nCount = i18n.split(`${lower}: "${name}"`).length - 1;
  const langs = langTagsFromI18n(i18n);
  if (i18nCount < langs.length) {
    console.error(`Missing I18n language insertion(s): ${name} (expected ${langs.length} langs, got ${i18nCount})`);
    process.exit(1);
  }

  assertIncludes(i18n, `  , ${lower}:`, `I18n dictionary (${name})`);
  // The description is a `routeFacts` field now; only the JSON-LD shape still
  // lives in Head, and both are total matches that have to grow an arm.
  assertIncludes(
    route,
    `description: \\lang -> (dict lang).seo.${lower}Description`,
    `RouteFacts description (${name})`,
  );
  assertIncludes(head, `${name} -> []`, `Structured-data insertion (${name})`);

  const view = await readText(join(cwd, `src/App/Features/${name}/View.purs`));
  assertIncludes(view, "App.Ui.Templates.Render", `View Templates.Render (${name})`);
  assertIncludes(view, "renderPage", `View renderPage (${name})`);

  const page = await readText(join(cwd, `src/App/Features/${name}/Page.purs`));
  if (page.includes("editorialSlots") || page.includes("feedSlots")) {
    console.error(`Slots must live in View.purs, not Page.purs (${name})`);
    process.exit(1);
  }

  // A view is a pure function of language; only a Page may be effectful.
  // Document chrome (including the form-status banner) belongs to
  // `App.Layout.Page`, so no view takes `FormStatus` on either kind of route.
  assertIncludes(view, "Lang -> Html", `View returns Html (${name})`);
  if (view.includes("FormStatus")) {
    console.error(`View must not take FormStatus (${name})`);
    process.exit(1);
  }

  // A page's uniform shape is `Aff (Either AppError Html)`: the dispatch
  // (`App.Page.pageRenderer`) keeps one arm per route, so a static route
  // resolves immediately rather than having its own synchronous signature.
  assertIncludes(page, "Aff (Either AppError Html)", `Page is effectful (${name})`);

  // `--chrome` wires the route into `App.Layout.Shell`'s single `navEntries`
  // list plus one `Labels` field. That list feeds the desktop navbar, the
  // mobile drawer and the footer, so all three surfaces are proven here by
  // one insertion — the retired transport needed three separate ones and
  // could advertise a route from the footer while missing it in the navbar.
  if (chrome) {
    const shell = await readText(join(cwd, "src/App/Layout/Shell.purs"));
    assertIncludes(shell, `${lower}Label :: String`, `Shell Labels type (${name})`);
    assertIncludes(shell, `${lower}Label: d.nav.${lower}`, `Shell Labels value (${name})`);
    assertIncludes(
      shell,
      `{ route: ${name}, label: labels.${lower}Label }`,
      `Shell navEntries (${name})`,
    );
  }
}

async function runCopy(copy) {
  await runFixture(copy, "FixtureStatic", "static", "fixture-static");
  await runFixture(copy, "FixtureData", "data", "fixture-data");
  await runFixture(copy, "FixtureChrome", "static", "fixture-chrome", { chrome: true });
  run(["bun", "x", "spago", "build", "--pure", "--strict"], { cwd: copy });
}

const tmp = await mkdtemp("pohjola-generator.");
const tmpSecond = await mkdtemp("pohjola-generator.");

try {
  await cpRecursive(ROOT, tmp);
  await cpRecursive(ROOT, tmpSecond);

  await runCopy(tmp);
  await runCopy(tmpSecond);

  for (const wired of [
    "src/Data/Route.purs",
    "src/App/Page.purs",
    "src/Data/I18n.purs",
    "src/App/Layout/Head.purs",
    "src/App/Layout/Shell.purs",
  ]) {
    const a = await readText(join(tmp, wired));
    const b = await readText(join(tmpSecond, wired));
    if (a !== b) {
      console.error(`Generator is not idempotent: ${wired}`);
      process.exit(1);
    }
  }

  for (const feature of ["FixtureStatic", "FixtureData", "FixtureChrome"]) {
    const featurePath = join("src/App/Features", feature);
    const aDir = join(tmp, featurePath);
    const bDir = join(tmpSecond, featurePath);
    const aFiles = listDir(aDir);
    const bFiles = listDir(bDir);
    if (aFiles.join() !== bFiles.join()) {
      console.error(`Generator is not idempotent: ${featurePath} (file list)`);
      process.exit(1);
    }
    for (const entry of aFiles) {
      const a = await readText(join(aDir, entry));
      const b = await readText(join(bDir, entry));
      if (a !== b) {
        console.error(`Generator is not idempotent: ${featurePath}/${entry}`);
        process.exit(1);
      }
    }
  }

  console.log(
    "Generator policy OK (static/data clean-copy fixtures, strict build, idempotence)",
  );
} finally {
  await rmRecursive(tmp);
  await rmRecursive(tmpSecond);
}
