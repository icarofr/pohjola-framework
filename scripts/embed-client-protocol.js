#!/usr/bin/env bun
/**
 * Compiles App.Datastar.Protocol (the pure SSE patch wire-protocol shared
 * with the server, see that module's doc comment) to a small browser-safe
 * JS bundle and embeds it into a generated PureScript string constant,
 * mirroring embed-css.js's pattern for Tailwind output.
 *
 * App.Layout.Scripts inlines the result into the one already-allowlisted
 * DsShellRouter <script> (ADR-000: no new script tag, no script src, no CSP
 * change) instead of hand-typing the marker/Content-Type parsing logic that
 * caused two real bugs this session.
 */
import { join } from "node:path";
import { ROOT, readText, writeText, run, mkdtemp, rmRecursive } from "./lib/repo.js";

const outPath = join(ROOT, "src/App/Layout/CompiledProtocol.purs");

const scratchDir = await mkdtemp("pohjola-client-protocol-");
const bundleOut = join(scratchDir, "protocol.browser.js");

try {
  run([
    "bun",
    "x",
    "spago",
    "bundle",
    "--platform",
    "browser",
    "--bundle-type",
    "module",
    "--module",
    "App.Datastar.Protocol",
    "--outfile",
    bundleOut,
    "--pure",
    "--minify",
    "--bundler-args",
    "--format=iife",
    "--bundler-args",
    "--global-name=PohjolaProtocol",
  ]);

  const js = (await readText(bundleOut)).trim();
  const escaped = JSON.stringify(js);

  const purs = `-- | Compiled browser bundle of App.Datastar.Protocol — generated at build
-- | time by scripts/embed-client-protocol.js (same pattern as Styles.purs
-- | embeds compiled CSS). Do not hand-edit; run \`make client-protocol\`.
module App.Layout.CompiledProtocol (compiledProtocolJs) where

compiledProtocolJs :: String
compiledProtocolJs = ${escaped}
`;

  await writeText(outPath, purs);
  console.log(`[embed-client-protocol] Embedded ${js.length} bytes into ${outPath}`);
} finally {
  await rmRecursive(scratchDir);
}
