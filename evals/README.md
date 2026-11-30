# Agent Evals

Agent evals for Pohjola. Each eval is a prompt + assertion pair: a
user-shaped task in `PROMPT.md`, and checks in `check.sh` or `check.js` that
verify the agent followed our conventions. The JS checks (04, 08, 10, 11, 12)
use the shared helpers in `evals/lib/`; the rest are shell.

Structural policy: `Policy.Law` names catalog inhabitants; `Policy.Contract`
owns the scan-config lists. `make gate` enforces both. Eval checks call
`make gate` for shared laws and keep only eval-unique assertions (refusal cases
the gate does not cover).

The point: find places where agents get the conventions wrong, then fix it by
improving the docs in `docs/conventions/` and `AGENTS.md`.

## How it works

Each eval is a directory under `evals/evals/`:

```
evals/evals/01-add-page/
├── PROMPT.md   # what you'd type into the agent (user-shaped, not "use X")
└── check.sh    # assertions — or check.js, for the ones using evals/lib/
```

The runner is `evals/run-eval.js`. It shows the prompt, lets the agent work,
then runs the assertions:

```bash
# Show the prompt
make eval EVAL=01-add-page

# After implementing, run the checks
make eval EVAL=01-add-page CHECK=1
```

GNU/BSD Make treat `--check` as a Make flag/unknown option; it does **not** reach the recipe.

Or directly (prefer `make eval … CHECK=1` above; if `bun` is not on PATH, use `~/.bun/bin/bun` or `command -v bun`):

```bash
bun evals/run-eval.js 01-add-page          # show prompt
bun evals/run-eval.js 01-add-page --check  # run assertions
```

## Workflow

1. **Read the prompt.** `PROMPT.md` describes a user-facing task. Write it like
   a real user would: describe the goal, not the API.

2. **Implement.** Make the change in the repo following the conventions.

3. **Check.** Run `make eval EVAL=<name> CHECK=1`. All assertions must pass.
   If any fail, read the convention doc the assertion encodes, fix, re-check.

4. **Run `make check`.** The eval checks conventions; `make check` verifies the
   build compiles, tests pass, gate is green, formatting is clean.

## Writing an eval

Copy an existing eval and take the next free number:

```bash
cp -r evals/evals/01-add-page evals/evals/06-your-thing
```

Then edit two files:

**`PROMPT.md`** — what you'd type into the agent. Write it like a real user:
"Add a /team page with a heading and placeholder text" is good. "Use
`staticPage` from `App.Layout.Page`" is not — you're testing whether the agent
knows the convention, not whether it can pattern-match a name you handed it.

**`check.js`** (or `check.sh`, for the older fixtures) — verify the agent
followed conventions. Prefer delegating to canonical enforcement instead of
duplicating the rules:

```js
// Structural + behavioral policy (see evals/evals/10-ui-archetypes/check.js)
await sh("make gate");
await sh("make test");
```

Task-specific facts get a targeted assertion from the shared helpers
(`evals/lib/assert.js`, `evals/lib/repo-facts.js`), which read the repo rather
than shelling out to grep:

```js
ok(facts.viewUsesTemplate("Team"), "View uses Templates.Render");
ok(facts.pageUsesStaticPage("Team"), "Page uses Layout.Page");
ok((await readText("src/Data/Route.purs")).includes("Team"), "route added");
```

Checks are JS (`check.js`) so they can use those helpers and fail with a message
that names the file and the missing fact.

## Layout

```
evals/
├── evals/          # eval fixtures (PROMPT.md + check.sh or check.js each)
├── lib/            # assert.js + repo-facts.js shared by the checks
├── run-eval.js     # runner
└── README.md       # this file
```

## Why not a sandbox?

The Next.js repo runs evals in a sandbox with baseline-vs-agents-md comparison
to measure whether bundled docs improve agent outcomes. That's the gold
standard for a framework with millions of users and stale training data.

For a starter template, the repo IS the fixture. The evals serve as:

1. **Self-check for agents** — run the check after completing the task.
2. **Documentation of "correct"** — the assertions encode the conventions.
3. **Validation for doc changes** — change a convention, run the evals, see if
   they still pass.
4. **Repo-law CI** — `make eval-repo-law` runs evals that must pass on a clean master (`04-add-ffi`, `05-add-auth`, `08-browser-interactivity`, `09-script-security`, `12-add-ui-component`). Do **not** CI `01`/`02`/`03`: those fail until an agent implements the prompt.

Post-feature evals (`01-add-page`, `02-add-data-page`, `03-add-form`, `10-ui-archetypes`, `11-edit-chrome`) stay local: run `CHECK=1` after doing the task.
