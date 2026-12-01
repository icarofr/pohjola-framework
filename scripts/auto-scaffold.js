#!/usr/bin/env bun
/**
 * Auto-wiring Feature Scaffolder (inspired by IHP code generators).
 *
 * Scaffolds feature directory structure and optionally auto-wires the feature into
 * Data.Route, App.Page, and Data.I18n with zero manual edits.
 *
 * Usage:
 *   bun scripts/auto-scaffold.js --name=Team [--type=static|data] [--slug-fr=equipe] [--slug-pt=equipe] [--wire]
 */

import { exists, readText, run, writeText } from "./lib/repo.js";
import {
  assertI18nLangs,
  langTagsFromI18n,
  titleWired,
  wireCanonicalRoute,
  wireI18nLangs,
  wireRouteCodecs,
  wireRouteTitle,
} from "./lib/wire-live-shape.js";

const args = process.argv.slice(2);
let name = "";
let type = "static";
let slugEn = "";
let slugFr = "";
let slugPt = "";
let wire = false;
let chrome = false;

for (const arg of args) {
  if (arg.startsWith("--name=")) name = arg.slice(7);
  else if (arg.startsWith("--type=")) type = arg.slice(7);
  else if (arg.startsWith("--slug-en=")) slugEn = arg.slice(10);
  else if (arg.startsWith("--slug-fr=")) slugFr = arg.slice(10);
  else if (arg.startsWith("--slug-pt=")) slugPt = arg.slice(10);
  else if (arg === "--wire" || arg === "-w") wire = true;
  else if (arg === "--chrome" || arg === "-c") chrome = true;
}

if (!name) {
  console.error("Error: --name is required (PascalCase, e.g. Team)");
  process.exit(1);
}

if (type !== "static" && type !== "data") {
  console.error(`Error: --type must be 'static' or 'data' (got: ${type})`);
  process.exit(1);
}

const lower = name.toLowerCase();
if (!slugEn) slugEn = lower;
if (!slugFr) slugFr = slugEn;
if (!slugPt) slugPt = slugEn;

async function main() {
const featureDir = `src/App/Features/${name}`;
if (await exists(featureDir)) {
  console.error(`Error: Feature directory already exists: ${featureDir}`);
  process.exit(1);
}

// --- 1. Generate Feature Files ----------------------------------------------

if (type === "static") {
  await writeText(
    `${featureDir}/Page.purs`,
    `-- | ${name} page — entry point (ADR-017).
-- |
-- | The page body for this route and nothing else: document chrome belongs to
-- | \`App.Layout.Page\`, so this returns the content the shell wraps.
-- |
-- | \`Aff (Either AppError JSX)\` is the uniform feature shape: \`App.Page\`
-- | keeps one arm per route, and a static route simply resolves right away
-- | instead of fetching. A \`Left\` is a fetch that failed; there is nothing
-- | to fail at here.
module App.Features.${name}.Page (render) where

import Prelude

import App.Error (AppError)
import App.Features.${name}.View (render${name})
import Data.Either (Either(..))
import Data.I18n (Lang)
import Effect.Aff (Aff)
import Solid.JSX (JSX)

render :: Lang -> Aff (Either AppError JSX)
render lang = pure (Right (render${name} lang))
`
  );

  await writeText(
    `${featureDir}/View.purs`,
    `-- | ${name} page view — fills Editorial template slots only.
module App.Features.${name}.View where

import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Render (renderPage)
import App.Ui.Templates.Types
  ( EditorialSlots
  , PageTemplate(..)
  , editorialSlots
  , emptyValue
  , valueSextuple
  , valuesSlots
  )
import Data.I18n (Lang, dict)
import Data.Maybe (Maybe(..))
import Data.Route (Route(..))
import Solid.JSX (JSX)

render${name} :: Lang -> JSX
render${name} lang =
  renderPage lang ${name} (Editorial (pageSlots lang))

pageSlots :: Lang -> EditorialSlots
pageSlots lang =
  let
    d = (dict lang).${lower}
    nav = (dict lang).nav
  in
    editorialSlots
      d.heading
      (Just d.body)
      { heading: d.heading
      , lead: d.body
      , body: d.body
      }
      (valuesSlots d.heading d.body (valueSextuple emptyValue emptyValue emptyValue emptyValue emptyValue emptyValue))
      [ PageHeader.breadcrumbHome lang nav.home
      , PageHeader.breadcrumbHere d.heading
      ]
`
  );
} else {
  // Data-backed feature — Types + Service + Page + View (exemplar: Posts/)
  await writeText(
    `${featureDir}/Types.purs`,
    `-- | ${name} domain type + JSON decoding.
module App.Features.${name}.Types where

import Prelude

import Data.Argonaut.Decode (class DecodeJson, decodeJson, (.:))
import Data.Newtype (class Newtype)

newtype ${name} = ${name}
  { id :: Int
  , title :: String
  , body :: String
  }

derive instance newtype${name} :: Newtype ${name} _
derive newtype instance eq${name} :: Eq ${name}
derive newtype instance show${name} :: Show ${name}

instance decodeJson${name} :: DecodeJson ${name} where
  decodeJson json = do
    obj <- decodeJson json
    id <- obj .: "id"
    title <- obj .: "title"
    body <- obj .: "body"
    pure (${name} { id, title, body })

${lower}Id :: ${name} -> Int
${lower}Id (${name} row) = row.id

${lower}Title :: ${name} -> String
${lower}Title (${name} row) = row.title

${lower}Body :: ${name} -> String
${lower}Body (${name} row) = row.body
`
  );

  await writeText(
    `${featureDir}/Service.purs`,
    `-- | ${name} data service — fetchJson boundary.
module App.Features.${name}.Service
  ( fetch${name}
  , fetch${name}s
  ) where

import Prelude

import App.Config (Config)
import App.Data.Fetch (fetchJson)
import App.Error (AppError)
import App.Features.${name}.Types (${name})
import Data.Either (Either)
import Effect.Aff (Aff)

fetch${name}s :: Config -> Aff (Either AppError (Array ${name}))
fetch${name}s cfg = fetchJson (cfg.postsApiBase <> "/posts")

fetch${name} :: Config -> Int -> Aff (Either AppError ${name})
fetch${name} cfg id = fetchJson (cfg.postsApiBase <> "/posts/" <> show id)
`
  );

  await writeText(
    `${featureDir}/Page.purs`,
    `-- | ${name} page — entry point with async data fetching (ADR-017).
-- |
-- | The fetch stays here, not in the view: a \`View.purs\` is a pure
-- | \`Lang -> JSX\` so it can be rendered from a cached tree, and a \`Left\`
-- | from the service becomes a \`Left\` here rather than a half-built page.
module App.Features.${name}.Page (renderDetail, renderList) where

import Prelude

import App.Config (Config)
import App.Error (AppError)
import App.Features.${name}.Service (fetch${name}, fetch${name}s)
import App.Features.${name}.View (render${name}Detail, render${name}Error, render${name}List)
import Data.Either (Either(..))
import Data.I18n (Lang)
import Effect.Aff (Aff)
import Solid.JSX (JSX)

renderList :: Config -> Lang -> Aff (Either AppError JSX)
renderList cfg lang = do
  result <- fetch${name}s cfg
  pure case result of
    Right items -> Right (render${name}List lang items)
    Left _ -> Right (render${name}Error lang)

renderDetail :: Config -> Lang -> Int -> Aff (Either AppError JSX)
renderDetail cfg lang id = do
  result <- fetch${name} cfg id
  pure case result of
    Right item -> Right (render${name}Detail lang item)
    Left err -> Left err
`
  );

  await writeText(
    `${featureDir}/View.purs`,
    `-- | ${name} feature views — Feed and Article templates.
module App.Features.${name}.View (render${name}Detail, render${name}Error, render${name}List) where

import Prelude

import App.Features.${name}.Types (${name}, ${lower}Body, ${lower}Id, ${lower}Title)
import App.Ui.Templates.PageHeader as PageHeader
import App.Ui.Templates.Render (renderPage)
import App.Ui.Templates.Types
  ( ActionTarget(..)
  , FeedCard
  , PageTemplate(..)
  , feedSlots
  )
import Data.I18n (Lang, dict)
import Data.Route (Route(..))
import Solid.JSX (JSX)

render${name}List :: Lang -> Array ${name} -> JSX
render${name}List lang items =
  let
    d = (dict lang).${lower}
    nav = (dict lang).nav
  in
    renderPage lang ${name}
      ( Feed
          ( feedSlots
              d.heading
              d.body
              [ PageHeader.breadcrumbHome lang nav.home
              , PageHeader.breadcrumbHere d.heading
              ]
              (map (toCard lang) items)
          )
      )

render${name}Detail :: Lang -> ${name} -> JSX
render${name}Detail lang item =
  let
    d = (dict lang).${lower}
    nav = (dict lang).nav
    idNum = ${lower}Id item
    title = ${lower}Title item
  in
    renderPage lang ${name}
      ( Article
          { metaTag: d.heading <> " #" <> show idNum
          , title
          , authorName: ""
          , date: d.heading <> " #" <> show idNum
          , body: ${lower}Body item
          , breadcrumbs:
              [ PageHeader.breadcrumbHome lang nav.home
              , PageHeader.breadcrumbLink lang ${name} d.heading
              , PageHeader.breadcrumbHere title
              ]
          }
      )

render${name}Error :: Lang -> JSX
render${name}Error lang = render${name}List lang []

toCard :: Lang -> ${name} -> FeedCard
toCard lang item =
  let
    d = (dict lang).${lower}
  in
    { imageUrl: ""
    , imageAlt: ${lower}Title item
    , date: ""
    , category: d.heading
    , title: ${lower}Title item
    , excerpt: ${lower}Body item
    , authorName: ""
    , target: Internal { lang, route: ${name} }
    }
`
  );
}

console.log(`✓ Created feature ${featureDir} (${type})`);

const requireMarker = (content, marker, file, description) => {
  if (!content.includes(marker)) {
    throw new Error(`Auto-wiring failed: ${description} was not inserted in ${file}.`);
  }
};

// --- 2. Auto-wiring ---------------------------------------------------------

if (wire) {
  console.log(`⚡ Auto-wiring ${name} across Data.Route, App.Page, and Data.I18n...`);

  // A. Update src/Data/Route.purs
  let routeContent = await readText("src/Data/Route.purs");

  // Sum type. Rebuilds the whole `data Route = ...` block from the
  // constructor names it finds, rather than textually appending to
  // whatever came before — purs-tidy collapses a single-constructor sum to
  // one line (`data Route = Home`), which a purely-textual "insert before
  // the anchor" replace can't reliably extend back to multi-line. Anchoring
  // on the constructor list itself instead of its formatting is robust to
  // that reformatting either way. `^…/m` (start-of-line, not start-of-file)
  // matters here specifically: this very doc comment says "data Route" in
  // backticks a few lines up, and without the anchor the regex matched
  // that prose instead of the real declaration.
  routeContent = routeContent.replace(
    /^data Route\b[\s\S]*?(?=\n\nderive instance genericRoute)/m,
    (match) => {
      // Capture the whole constructor declaration, arguments included. Taking
      // only the leading name rewrote `Project ProjectId` as `Project` and
      // destroyed a parameterized arm, which then failed to compile with
      // `Data constructor Project was given 1 arguments ... expected 0`.
      const ctors = [...match.matchAll(/(?:=|\|)\s*([A-Z]\w*(?:\s+[A-Z]\w*)*)/g)].map((m) =>
        m[1].trim().replace(/\s+/g, " "),
      );
      if (ctors.some((c) => c.split(" ")[0] === name)) return match;
      const allCtors = [...ctors, name];
      const lines = allCtors.map((c, i) => (i === 0 ? `  = ${c}` : `  | ${c}`));
      return `data Route\n${lines.join("\n")}`;
    }
  );

  // Show instance. Stop at `-- ==` or `routeCodec` so a missing separator
  // comment does not swallow the codecs.
  routeContent = routeContent.replace(
    /instance showRoute :: Show Route where\s*\n\s*show = case _ of\s*\n([\s\S]*?)(?=\n(?:-- ==|routeCodec ))/,
    (match, p1) => {
      if (p1.includes(`${name} ->`)) return match;
      return `instance showRoute :: Show Route where\n  show = case _ of\n${p1.trimEnd()}\n    ${name} -> "${name}"\n`;
    }
  );

  // Clone whatever codec shape this tree actually has (per-lang prefixes
  // and/or a unified `I18n.langTag` clause). Do not bake En/Fr/Pt here.
  routeContent = wireRouteCodecs(routeContent, name, { en: slugEn, fr: slugFr, pt: slugPt });
  routeContent = wireCanonicalRoute(routeContent, name);

  // routeFacts — one arm per route, carrying every per-route fact.
  //
  // This used to be three separate insertions (routeMeta's record, routeTitle's
  // arm, and a clone of each in App.Layout.Head/Seo). They converged into one
  // total match, so the generator writes ONE arm and derives nothing.
  //
  // The arm is generated field-by-field rather than cloned from the last arm,
  // because `RouteFacts` fields include `Lang -> String` functions whose text
  // cannot be substituted safely: a naive clone would give the new route the
  // previous route's title and description, which compiles and is wrong.
  routeContent = routeContent.replace(
    /routeFacts = case _ of\s*\n([\s\S]*?)(\n\n)/,
    (match, p1, p2) => {
      if (p1.includes(`${name} ->`)) return match;
      const isStatic = type === "static" ? "true" : "false";
      const inSitemap = isStatic;
      const arm = [
        `  ${name} ->`,
        `    { isStatic: ${isStatic}`,
        `    , inSitemap: ${inSitemap}`,
        `    , title: \\lang -> (dict lang).nav.${lower} <> " - " <> (dict lang).common.siteTitle`,
        `    , description: \\lang -> (dict lang).seo.${lower}Description`,
        `    }`,
      ].join("\n");
      return `routeFacts = case _ of\n${p1.trimEnd()}\n${arm}${p2}`;
    }
  );

  // `allRoutes` is NOT rewritten here: it is derived from `BoundedEnum Route`,
  // so a new constructor enumerates itself. `routeTitle` is NOT rewritten
  // either: it is a projection of `routeFacts`, so the arm above carries it.

  await writeText("src/Data/Route.purs", routeContent);
  for (const marker of [
    `| ${name}`,
    `${name} -> "${name}"`,
    `"${name}": "${slugEn}"`,
    `${name} ->\n    { isStatic: `,
  ]) requireMarker(routeContent, marker, "src/Data/Route.purs", `Route marker ${marker}`);
  if (slugFr !== slugEn && /routeCodec Fr =/.test(routeContent)) {
    requireMarker(routeContent, `"${name}": "${slugFr}"`, "src/Data/Route.purs", `Route marker "${name}": "${slugFr}"`);
  }
  if (slugPt !== slugEn && /routeCodec Pt =/.test(routeContent)) {
    requireMarker(routeContent, `"${name}": "${slugPt}"`, "src/Data/Route.purs", `Route marker "${name}": "${slugPt}"`);
  }
  if (!routeContent.includes(`(dict lang).nav.${lower}`)) {
    throw new Error(`Auto-wiring failed: routeFacts title for ${name} was not inserted in src/Data/Route.purs.`);
  }
  const expectedIsStatic = type === "static" ? "true" : "false";
  if (!routeContent.includes(`${name} ->\n    { isStatic: ${expectedIsStatic}`)) {
    throw new Error(`Auto-wiring failed: routeFacts' isStatic for ${name} was not set to ${expectedIsStatic} in src/Data/Route.purs.`);
  }
  console.log("  ✓ Updated src/Data/Route.purs");

  // B. Update src/App/Page.purs — the route→view dispatch both renderers use.
  //
  // Two total matches live here and both have to grow an arm (ADR-017):
  //
  //   renderRoute  — pure, the tree the browser hydrates
  //   pageRenderer — effectful, what the server calls
  //
  // Neither `App.Main` nor the browser entry has a route case any more, so a
  // new route is wired once and the compiler enforces the rest.
  let pageContent = await readText("src/App/Page.purs");

  const pageImport = `import App.Features.${name}.Page as ${name}Page`;
  const viewImport = `import App.Features.${name}.View as ${name}View`;

  for (const line of [pageImport, viewImport]) {
    if (!pageContent.includes(line)) {
      pageContent = pageContent.replace(
        /(import App\.Features\.[^\n]*\n)(?!import App\.Features)/,
        `$1${line}\n`
      );
    }
  }

  // The pure tree the browser hydrates. A data-backed feature cannot produce
  // it (its content depends on a fetch), so its route gets the feature's empty
  // state — the same tree `renderList` renders when the service returns no
  // items, which keeps hydration byte-identical to a real response.
  const renderRouteCase =
    type === "data"
      ? `  ${name} -> ${name}View.render${name}Error lang`
      : `  ${name} -> ${name}View.render${name} lang`;

  if (!pageContent.includes(renderRouteCase)) {
    pageContent = pageContent.replace(
      // A *capturing* `(\n\n|$)`, not a lookahead: with a lookahead the
      // fourth callback argument is the match offset, not the trailing text,
      // and `$` there silently appended a character count to the last arm.
      /(renderRoute route lang = case route of\n)([\s\S]*?)(\n\n|$)/,
      (match, header, cases, footer) => {
        if (cases.includes(renderRouteCase.trim())) return match;
        const trimmed = cases.endsWith("\n") ? cases : `${cases}\n`;
        return `${header}${trimmed}${renderRouteCase}${footer === "" ? "\n" : footer}`;
      }
    );
  }

  // Data pages need Config, so the binding is `cfg` for them and `_cfg` while
  // every route is static (an unused argument is a compiler warning here).
  const pageRenderCase =
    type === "data"
      ? `  ${name} -> ${name}Page.renderList cfg lang`
      : `  ${name} -> ${name}Page.render lang`;

  if (!pageContent.includes(pageRenderCase)) {
    pageContent = pageContent.replace(
      // `$` as the second alternative, not only the blank line: `pageRenderer`
      // is the last declaration in the module, so the case block can end at
      // EOF with a single trailing newline and no blank line after it.
      /(pageRenderer (?:_?cfg) _ctx route lang = case route of\n)([\s\S]*?)(\n\n|$)/,
      (match, header, cases, footer) => {
        if (cases.includes(pageRenderCase.trim())) return match;
        const trimmed = cases.endsWith("\n") ? cases : `${cases}\n`;
        return `${header}${trimmed}${pageRenderCase}${footer === "" ? "\n" : footer}`;
      }
    );
    if (type === "data") {
      pageContent = pageContent.replace(
        /pageRenderer _cfg _ctx route lang =/,
        "pageRenderer cfg _ctx route lang ="
      );
    }
  }

  await writeText("src/App/Page.purs", pageContent);
  requireMarker(pageContent, pageImport, "src/App/Page.purs", "feature Page import");
  requireMarker(pageContent, viewImport, "src/App/Page.purs", "feature View import");
  requireMarker(pageContent, renderRouteCase, "src/App/Page.purs", "renderRoute case");
  requireMarker(pageContent, pageRenderCase, "src/App/Page.purs", "pageRenderer case");
  console.log("  ✓ Updated src/App/Page.purs");

  // C. Update src/Data/I18n.purs
  let i18nContent = await readText("src/Data/I18n.purs");

  // 1. Dictionary nav
  i18nContent = i18nContent.replace(
    /(type Dictionary\s*=\s*\{\s*nav\s*::\s*\{[\s\S]*?)(\n\s*\})/,
    (match, p1, p2) => {
      if (p1.includes(`      , ${lower} :: String`)) return match;
      return `${p1}\n      , ${lower} :: String${p2}`;
    }
  );

  // 2. Dictionary section
  i18nContent = i18nContent.replace(
    /(type Dictionary\s*=\s*\{[\s\S]*?)(\n\s*,\s*common\s*::)/,
    (match, p1, p2) => {
      if (p1.includes(`  , ${lower} ::\n      { heading :: String`)) return match;
      return `${p1}\n  , ${lower} ::\n      { heading :: String\n      , body :: String\n      }${p2}`;
    }
  );

  const liveLangs = langTagsFromI18n(i18nContent);
  i18nContent = wireI18nLangs(i18nContent, name, lower, liveLangs);

  // `routeFacts` reads the dictionary's `seo` record for a route's meta
  // description, so the section to grow is the one that match consumes.
  const routePreview = await readText("src/Data/Route.purs");
  const routeFactsUsesSeo = /description: \\lang -> \(dict lang\)\.seo\.\w+Description/.test(routePreview);
  if (routeFactsUsesSeo && !i18nContent.includes(`${lower}Description :: String`)) {
    // `[^}]*` rather than the lazy `[\s\S]*?` used elsewhere in this file:
    // a `seo` record has no nested braces, so matching up to the FIRST `}`
    // is exact and correct whether purs-tidy printed it multi-line or
    // collapsed it to one line (`{ homeDescription: "..." }`) — the lazy
    // form's closing anchor (`\n\s*}\s*\n\s*, `) requires a newline right
    // before the brace, which a single-line record doesn't have, so it was
    // skipping straight past `seo`'s own close into the next record
    // (`footer`) and inserting there instead.
    i18nContent = i18nContent.replace(
      /(,\s*seo\s*::\s*\{[^}]*)(\})/,
      (match, p1, p2) => {
        if (p1.includes(`${lower}Description :: String`)) return match;
        return `${p1}\n      , ${lower}Description :: String\n      ${p2}`;
      }
    );
    i18nContent = i18nContent.replace(
      /(,\s*seo:\s*\{[^}]*)(\})/g,
      (match, p1, p2) => {
        if (p1.includes(`${lower}Description:`)) return match;
        return `${p1}\n      , ${lower}Description: "SEO for ${name}."\n      ${p2}`;
      }
    );
  }

  await writeText("src/Data/I18n.purs", i18nContent);
  for (const marker of [
    `      , ${lower} :: String`,
    `  , ${lower} ::\n      { heading :: String`,
    `      , ${lower}: "${name}"`,
    `  , ${lower}:\n      { heading: "${name}"`,
  ]) requireMarker(i18nContent, marker, "src/Data/I18n.purs", `I18n field ${marker}`);
  assertI18nLangs(i18nContent, lower, liveLangs);
  console.log("  ✓ Updated src/Data/I18n.purs");

  // D. `structuredData` is the one remaining exhaustive `Route` match outside
  // Data.Route.
  //
  // `seoDescription` and `ogImage` were wired here too before they converged
  // into `routeFacts`; they are projections now, so the arm inserted above
  // already describes the new route. Only the JSON-LD *shape* still needs an
  // arm of its own, and it stays a total match with no wildcard so a new route
  // is a compile error until someone decides what structured data it publishes.
  let headContent = await readText("src/App/Layout/Head.purs");
  const jsonLdCase = `    ${name} -> []`;
  if (!headContent.includes(jsonLdCase)) {
    const before = headContent;
    headContent = headContent.replace(
      /(structuredData baseUrl nonce lang route =\n  case route of\n)([\s\S]*?)(\n\n)/,
      (match, header, cases, footer) => {
        if (cases.includes(jsonLdCase.trim())) return match;
        const trimmed = cases.endsWith("\n") ? cases : `${cases}\n`;
        return `${header}${trimmed}${jsonLdCase}${footer}`;
      }
    );
    if (headContent === before) {
      throw new Error(
        "Auto-wiring failed: could not find the structuredData route case insertion point in src/App/Layout/Head.purs."
      );
    }
  }
  await writeText("src/App/Layout/Head.purs", headContent);
  requireMarker(headContent, jsonLdCase, "src/App/Layout/Head.purs", "structuredData route case");
  console.log("  ✓ Updated src/App/Layout/Head.purs");

  if (chrome) {
    // Chrome is `App.Layout.Shell`'s `navEntries` list plus one `Labels` field.
    // That is deliberately the whole seam: the desktop navbar, the mobile
    // drawer and the footer all map over `navEntries`, so a route wired here
    // appears in all three or in none. The retired transport needed three
    // separate `desktopNavLink`/`mobileNavLink`/`footerLink` insertions and
    // could drift; this cannot.
    console.log(`⚡ Auto-wiring chrome for ${name} in App/Layout/Shell.purs...`);
    const SHELL = "src/App/Layout/Shell.purs";
    let shellContent = await readText(SHELL);
    const labelField = `${lower}Label`;

    if (!shellContent.includes(`${labelField} :: String`)) {
      shellContent = shellContent.replace(
        /(type Labels =\n  \{[\s\S]*?)(\n  \})/,
        `$1\n  , ${labelField} :: String$2`,
      );
      if (!shellContent.includes(`${labelField} :: String`)) {
        throw new Error(
          `Auto-wiring failed: could not find the \`type Labels\` insertion point in ${SHELL}.`,
        );
      }
      shellContent = shellContent.replace(
        /(labelsFor lang =\n[\s\S]*?)(\n    \})/,
        `$1\n    , ${labelField}: d.nav.${lower}$2`,
      );
    }

    const navLine = `  , { route: ${name}, label: labels.${labelField} }`;
    if (!shellContent.includes(navLine.trim())) {
      const before = shellContent;
      shellContent = shellContent.replace(
        /(navEntries labels =\n  \[[\s\S]*?)(\n  \])/,
        `$1\n${navLine}$2`,
      );
      if (shellContent === before) {
        throw new Error(
          `Auto-wiring failed: could not find \`navEntries\` in ${SHELL}.`,
        );
      }
    }

    await writeText(SHELL, shellContent);
    for (const marker of [
      `${labelField} :: String`,
      `${labelField}: d.nav.${lower}`,
      navLine.trim(),
    ]) {
      requireMarker(shellContent, marker, SHELL, `chrome ${marker}`);
    }
    console.log(`  ✓ Updated ${SHELL} (chrome: navEntries + Labels)`);
  }

  // Format code
  try {
    run(
      [
        "bun",
        "x",
        "purs-tidy",
        "format-in-place",
        "src/**/*.purs",
        "test/**/*.purs",
      ],
      { throwOnError: true },
    );
    console.log("  ✓ Formatted with purs-tidy");
  } catch (error) {
    console.error("✘ Formatting failed; refusing to complete auto-wiring.");
    throw error;
  }

  console.log("\n⚡ Auto-wiring complete! Validating with Spago build...");
  if (!chrome) {
    console.log("  → Add nav links: make new-feature NAME=... WIRE=1 CHROME=1 (or docs/conventions/chrome-checklist.md)");
  }
  try {
    run(["bun", "x", "spago", "build", "--strict"], { throwOnError: true });
    console.log("✓ Built successfully with zero compiler errors!");
  } catch (error) {
    console.error("✘ Build check failed. Inspect generated changes.");
    throw error;
  }
} else if (chrome) {
  console.error("Error: --chrome requires --wire (CHROME=1 implies WIRE=1)");
  process.exit(1);
}
}

await main();
