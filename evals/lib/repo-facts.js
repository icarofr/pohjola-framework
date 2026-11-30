#!/usr/bin/env bun
/**
 * Shared facts about this repo that more than one eval asserts.
 *
 * Per-eval checks should say what *that task* must do differently. Anything
 * true of every correct feature — the gate is green, a route has an arm in the
 * one dispatch, the allowlist and its mirror agree — lives here, so a change to
 * the rule is one edit rather than twelve.
 */
import { spawnSync } from "bun";
import { exists, readText, ROOT } from "../../scripts/lib/repo.js";

/**
 * Run a command and return whether it exited 0, capturing output.
 *
 * The first version inherited stdio, which made a failing eval print two
 * thousand lines of `make test` output between the assertion being checked and
 * its result — the assertion looked like it had produced the spam, and the
 * actual failure scrolled off the top. Output is captured now: an eval reports
 * pass/fail, and the command's own log is available on failure only.
 */
export function shell(argv, { quiet = true } = {}) {
  const proc = spawnSync(argv, {
    cwd: ROOT,
    stdout: quiet ? "pipe" : "inherit",
    stderr: quiet ? "pipe" : "inherit",
    stdin: "ignore",
    env: process.env,
  });
  const ok = proc.exitCode === 0;
  if (!ok && quiet) {
    const tail = (proc.stdout.toString() + proc.stderr.toString())
      .trim()
      .split("\n")
      .slice(-25)
      .join("\n");
    console.log(`    ↳ ${argv.join(" ")} failed:\n${tail.replace(/^/gm, "      ")}`);
  }
  return ok;
}

/**
 * The composed rule: structural gate over `src/`, then the unit suite.
 *
 * `make gate` alone catches the static rules (no `class_` in a feature view,
 * closed template set, FFI allowlist, …). `make test` is what proves the
 * generated code compiles against the template algebra and that the contract
 * markers survived. A feature satisfying the gate but not the tests is broken.
 */
export function policyGreen() {
  return shell(["make", "gate"]) && shell(["make", "test"]);
}

/** The modules `Policy.Contract.ffiAllowlist` names, in order. */
export async function ffiAllowlist() {
  const contract = await readText("src/Policy/Contract.purs");
  // Slice from the *definition*, not the export list: the first occurrence of
  // the name is the `( , ffiAllowlist` line in the module header, and matching
  // there included `scriptAllowlist`, `envReadAllowlist`, and the banned
  // substrings — every quoted path in the file after that point.
  const start = contract.indexOf("ffiAllowlist =");
  const end = contract.indexOf("scriptAllowlist =", start);
  const block = contract.slice(start, end);
  return [...block.matchAll(/"([^"]+\.purs)"/g)].map((m) => m[1]);
}

/**
 * A feature's handler must be reachable from the one route dispatch.
 *
 * `App.Page` is the only function the server calls per route; a feature whose
 * module exists but has no arm there renders nothing and 404s at runtime while
 * every grep-based check still passes. This reads the arm, not the file.
 */
export async function dispatchHas(feature) {
  if (!(await exists("src/App/Page.purs"))) return false;
  const page = await readText("src/App/Page.purs");
  return page.includes(`App.Features.${feature}.Page`) || page.includes(`App.Features.${feature}.View`);
}

/**
 * A route constructor must appear in *both* halves of the routing-duplex
 * codec: the `data Route` sum and the `G.sum` record that encodes it. One
 * without the other is a route that parses and never prints, or prints and
 * never parses.
 */
export async function routeWired(constructor) {
  if (!(await exists("src/Data/Route.purs"))) return false;
  const route = await readText("src/Data/Route.purs");
  const inType = new RegExp(`\\|\\s*${constructor}\\b`).test(route);
  const inCodec = new RegExp(`"${constructor}"\\s*:`).test(route);
  return inType && inCodec;
}

/** Copy for a feature must exist in the single dictionary record. */
export async function i18nHas(key) {
  if (!(await exists("src/Data/I18n.purs"))) return false;
  const i18n = await readText("src/Data/I18n.purs");
  return new RegExp(`\\b${key}\\s*:`).test(i18n);
}
