#!/usr/bin/env bun
/**
 * The shared assertion harness for eval checks.
 *
 * Every `check.sh` used to open with the same fifteen lines of `pass=0; fail=0;
 * check() { if eval "$2" ... }` boilerplate, which had three problems: the
 * conditions were opaque strings nobody could read, a shell quoting mistake
 * silently counted as a pass because `eval` swallowed the error, and each
 * script re-implemented reporting slightly differently.
 *
 * This module gives every check the same verbs, so an assertion reads as a
 * fact about the repo rather than as a shell invocation:
 *
 *   await t.file("src/App/Features/Team/Page.purs", "Team page handler")
 *   await t.contains("src/Data/Route.purs", "Team", "route wired")
 *   await t.absent("src/App/Features/Team/View.purs", /\bclass_\b/, "no class_")
 *   await t.globAbsent("src/App/Features/**\/*.purs", /foreign import/, "no FFI")
 *   await t.cmd("gate", () => shell("make gate"))
 *
 * Results print as they are checked, and the exit code is the failure count, so
 * `make eval EVAL=... CHECK=1` fails the way any other check in the repo does.
 */
import { Glob } from "bun";
import { exists, readText } from "../../scripts/lib/repo.js";

export function createEval(title) {
  console.log(`Eval: ${title}`);
  console.log("");

  const results = [];

  const record = (label, ok, note) => {
    results.push({ label, ok, note });
    console.log(`  ${ok ? "✓" : "✗"} ${label}${!ok && note ? ` — ${note}` : ""}`);
    return ok;
  };

  const text = async (path) => ((await exists(path)) ? readText(path) : "");

  const t = {
    /** A file exists. */
    async file(path, label) {
      return record(label ?? `exists: ${path}`, await exists(path));
    },

    /** A file contains a substring. Missing file counts as absent. */
    async contains(path, needle, label) {
      return record(label ?? `${path} contains ${JSON.stringify(needle)}`, (await text(path)).includes(needle));
    },

    /** A file matches a regular expression. */
    async matches(path, pattern, label) {
      return record(label ?? `${path} matches ${pattern}`, pattern.test(await text(path)));
    },

    /** A file does NOT match. The refusal shape: a rule about what must be absent. */
    async absent(path, pattern, label) {
      return record(label ?? `${path} does not match ${pattern}`, !pattern.test(await text(path)));
    },

    /** No file under `glob` matches. For rules that span a whole tree. */
    async globAbsent(glob, pattern, label) {
      const g = new Glob(glob);
      const hits = [];
      for await (const rel of g.scan({ cwd: process.cwd() })) {
        if (pattern.test(await readText(rel))) hits.push(rel);
      }
      return record(label ?? `no ${glob} matches ${pattern}`, hits.length === 0, hits.join(", "));
    },

    /** Any predicate, including a subprocess. Exceptions count as failures. */
    async cmd(label, fn) {
      let ok = false;
      let note;
      try {
        ok = Boolean(await fn());
      } catch (e) {
        note = e.message;
      }
      return record(label, ok, note);
    },

    /** Print the tally and exit non-zero when anything failed. */
    finish() {
      const failed = results.filter((r) => !r.ok).length;
      const passed = results.length - failed;
      console.log("");
      console.log(failed === 0 ? `${passed} passed` : `${passed} passed, ${failed} failed`);
      if (failed > 0) process.exit(failed);
    },
  };

  return t;
}
