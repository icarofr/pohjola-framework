#!/usr/bin/env bun
/**
 * Pick a local-dev origin port by binding, not by connecting.
 * Unset PORT: try 3000, then 3001, … up to 3099.
 * Set PORT: that port or fail. BASE_URL always follows the bound port.
 *
 * The free test is a real listen, because a connect test cannot see what it is
 * looking at: a process that answers on one address family looks free to a
 * probe of the other, and a listener that accepts but never answers (an
 * orphaned server mid-shutdown) looks free to a short-timeout connect.
 *
 * One implementation, not one per runtime. `bun` runs `scripts/dev.js` and
 * `scripts/verify-origin.mjs`, while Node runs `playwright.config.js` even when
 * Playwright is launched with bun — and the earlier `Bun.serve`-based check
 * made every port look busy under Node: `Bun` was undefined, the `catch` read
 * the ReferenceError as "in use", and Playwright reported
 * `No free port in 3000–3099` on an idle machine. `node:net` is present in
 * both runtimes, so there is nothing left to diverge.
 */

import { createServer } from "node:net";

export const PORT_START = 3000;
export const PORT_SPAN = 100;

// Wildcards cover a real wildcard listener; the loopback pair is needed
// separately because on macOS/BSD a wildcard bind does not collide with a
// listener bound only to `127.0.0.1` (or only to `::1`). Probing just the
// wildcards would report such a squatter's port as free, which is the same
// class of mistake as a connect test.
const PROBE_HOSTS = ["0.0.0.0", "::", "127.0.0.1", "::1"];

function bindOnce(port, host) {
  return new Promise((resolve) => {
    const server = createServer();
    server.once("error", () => resolve(false));
    server.listen({ port, host, ipv6Only: false }, () => {
      server.close(() => resolve(true));
    });
  });
}

/** True when this process can bind every address a server would need. */
export async function listenFree(port) {
  for (const host of PROBE_HOSTS) {
    if (!(await bindOnce(port, host))) return false;
  }
  return true;
}

export async function resolvePort(env = process.env, isFree = listenFree) {
  const explicit = env.PORT?.trim() ?? "";
  if (explicit !== "") {
    const port = Number(explicit);
    if (!Number.isInteger(port) || port <= 0) {
      throw new Error(`Invalid PORT: ${explicit}`);
    }
    if (!(await isFree(port))) {
      throw new Error(`Port ${port} is already in use`);
    }
    return { port, baseUrl: `http://localhost:${port}` };
  }

  const last = PORT_START + PORT_SPAN - 1;
  for (let port = PORT_START; port <= last; port++) {
    if (await isFree(port)) {
      if (port !== PORT_START) {
        console.error(`[pohjola] Port ${PORT_START} busy — using ${port}`);
      }
      return { port, baseUrl: `http://localhost:${port}` };
    }
  }

  throw new Error(`No free port in ${PORT_START}–${last}`);
}

async function main() {
  const { port, baseUrl } = await resolvePort();
  if (process.argv.includes("--export")) {
    console.log(`export PORT=${port}`);
    console.log(`export BASE_URL=${baseUrl}`);
  } else {
    console.log(String(port));
  }
}

if (import.meta.main) {
  main().catch((err) => {
    console.error(err.message);
    process.exit(1);
  });
}
