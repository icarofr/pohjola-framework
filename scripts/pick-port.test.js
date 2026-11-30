import { createServer } from "node:net";
import { expect, test } from "bun:test";
import { PORT_START, listenFree, resolvePort } from "./pick-port.js";

test("listenFree sees a dual-stack (wildcard) Bun listener", async () => {
  const blocker = Bun.serve({
    port: 3098,
    fetch() {
      return new Response("busy");
    },
  });
  try {
    expect(await listenFree(3098)).toBe(false);
  } finally {
    blocker.stop(true);
  }
});

// Under Node — which is where Playwright loads `playwright.config.js`, and
// therefore where this check runs during `make test/e2e` — the earlier
// `Bun.serve` probe threw `ReferenceError`, the catch read that as "in use",
// and every port looked busy. The probe is runtime-agnostic now; these four
// listeners are the shapes a squatter can take on this platform.
test("listenFree sees an IPv4 loopback-only listener", async () => {
  const blocker = createServer(() => {});
  await new Promise((r) => blocker.listen(3097, "127.0.0.1", r));
  try {
    expect(await listenFree(3097)).toBe(false);
  } finally {
    await new Promise((r) => blocker.close(r));
  }
});

test("listenFree sees an IPv6 loopback-only listener", async () => {
  const blocker = createServer(() => {});
  await new Promise((r) => blocker.listen(3096, "::1", r));
  try {
    expect(await listenFree(3096)).toBe(false);
  } finally {
    await new Promise((r) => blocker.close(r));
  }
});

test("listenFree sees an IPv4 wildcard-only listener", async () => {
  const blocker = createServer(() => {});
  await new Promise((r) => blocker.listen(3095, "0.0.0.0", r));
  try {
    expect(await listenFree(3095)).toBe(false);
  } finally {
    await new Promise((r) => blocker.close(r));
  }
});

test("listenFree reports a genuinely free port as free", async () => {
  expect(await listenFree(3094)).toBe(true);
});

test("explicit PORT wins when free", async () => {
  const r = await resolvePort({ PORT: "3013" }, async () => true);
  expect(r).toEqual({ port: 3013, baseUrl: "http://localhost:3013" });
});

test("explicit PORT fails when busy", async () => {
  await expect(resolvePort({ PORT: "3000" }, async () => false)).rejects.toThrow(
    /already in use/,
  );
});

test("increments past busy 3000 and 3001", async () => {
  const r = await resolvePort({}, async (port) => port === 3002);
  expect(r).toEqual({ port: 3002, baseUrl: "http://localhost:3002" });
});

test("BASE_URL follows the bound port, not Makefile's default", async () => {
  const r = await resolvePort(
    { BASE_URL: "http://localhost:3000" },
    async (port) => port === PORT_START + 1,
  );
  expect(r.baseUrl).toBe("http://localhost:3001");
});

test("exhausted range throws", async () => {
  await expect(resolvePort({}, async () => false)).rejects.toThrow(/No free port/);
});
