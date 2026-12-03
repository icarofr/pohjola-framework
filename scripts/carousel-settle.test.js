// Pins the carousel settle fix we carry in
// `patches/@ui-sdk%2Fcore@0.1.0-beta.23.patch`.
//
// The defect (vercel-labs/ui#819) cannot be seen through the browser: a real
// swipe's momentum is what exposes it, and neither a synthetic Playwright wheel
// nor a scripted `scrollLeft` has any. So this drives `createCarouselMotion`
// directly with a fake viewport whose clock we own, which is the only place the
// timing is both observable and reproducible.
//
// Against the unpatched package the first two tests fail: `onScrollEnd` is
// enough to rest the carousel immediately, and a still-moving scroll is rested
// as soon as an early `scrollend` arrives.

import { beforeEach, describe, expect, test } from "bun:test";

// Imported by path: `createCarouselMotion` is not in the package's export map,
// and this test is about the shipped file rather than the public surface.
const { createCarouselMotion } = await import(
  new URL(
    "../node_modules/@ui-sdk/core/dist/components/carousel/carousel-motion.js",
    import.meta.url
  ).href
);

// A viewport whose timers and animation frames we advance by hand. `scrollLeft`
// is ours to move, so a "scroll" is a state change the test makes deliberately.
function createViewport() {
  const listeners = new Map();
  const timers = new Map();
  const frames = new Map();
  let nextId = 1;
  let now = 0;

  const viewport = {
    scrollLeft: 0,
    scrollTop: 0,
    ownerDocument: {
      defaultView: {
        requestAnimationFrame(callback) {
          const id = nextId++;
          frames.set(id, callback);
          return id;
        },
        cancelAnimationFrame(id) {
          frames.delete(id);
        },
        setTimeout(callback, delay) {
          const id = nextId++;
          timers.set(id, { callback, at: now + delay });
          return id;
        },
        clearTimeout(id) {
          timers.delete(id);
        },
      },
    },
    addEventListener(type, handler) {
      const list = listeners.get(type) ?? [];
      list.push(handler);
      listeners.set(type, list);
    },
    removeEventListener(type, handler) {
      const list = listeners.get(type) ?? [];
      listeners.set(
        type,
        list.filter((existing) => existing !== handler)
      );
    },
  };

  return {
    viewport,
    scroll(to) {
      viewport.scrollLeft = to;
      for (const handler of listeners.get("scroll") ?? []) handler(new Event("scroll"));
    },
    // What Safari does mid-swipe: claim the scroll ended when it has not.
    scrollEnd() {
      for (const handler of listeners.get("scrollend") ?? []) handler(new Event("scrollend"));
    },
    touch(type) {
      for (const handler of listeners.get(type) ?? []) handler({});
    },
    // Advances the clock, firing every timer that comes due in order.
    async advance(ms) {
      const until = now + ms;
      while (true) {
        const due = [...timers.entries()]
          .filter(([, timer]) => timer.at <= until)
          .sort((a, b) => a[1].at - b[1].at);
        if (due.length === 0) break;
        const [id, timer] = due[0];
        timers.delete(id);
        now = timer.at;
        timer.callback();
        // Let promise continuations inside the engine run.
        await Promise.resolve();
      }
      now = until;
      await Promise.resolve();
    },
    get clock() {
      return now;
    },
  };
}

// Positions 0 / 400 / 800 on a 3-page carousel.
function createMotion() {
  const clock = createViewport();
  const rests = [];
  // The engine reads `performance.now()` for its quiet window, so the fake
  // clock has to drive that too or every off-page rest reschedules forever.
  const realPerformance = globalThis.performance;
  globalThis.performance = { now: () => clock.clock };
  const motion = createCarouselMotion({
    viewport: clock.viewport,
    content: () => undefined,
    axis: () => ({ vertical: false, rtl: false }),
    followDirection: () => {},
    positions: () => [0, 400, 800],
    maxScroll: () => 800,
    viewportSize: () => 400,
    physics: () => ({ response: 0.2, dampingRatio: 1, skipSnapPoints: false }),
    canDrag: () => true,
    dragFree: () => false,
    reducedMotion: () => true,
    setSnapping: () => {},
    onRelease: () => {},
    onScrollRest: (position) => rests.push(Math.round(position)),
    onSettle: () => {},
    onScroll: () => {},
  });
  return { motion, clock, rests, restore: () => (globalThis.performance = realPerformance) };
}

describe("carousel motion rest", () => {
  let harness;

  beforeEach(() => {
    harness = createMotion();
  });

  test("an early `scrollend` is momentum, not rest", async () => {
    const { clock, rests } = harness;

    clock.scroll(120);
    clock.scrollEnd();

    // Safari's mid-swipe signal: ~100ms into the gesture, at peak velocity.
    await clock.advance(140);
    expect(rests, "resting mid-momentum is the #819 defect").toEqual([]);

    // Nothing more happens: the scroll really was over, so it rests.
    await clock.advance(400);
    expect(rests).toEqual([120]);
  });

  test("a scroll that keeps moving is not rested mid-momentum", async () => {
    const { clock, rests } = harness;

    // Native deceleration: the viewport keeps advancing past the point
    // `scrollend` claimed the end. No gap reaches the quiet window, so no rest
    // may be taken mid-way.
    clock.scroll(100);
    clock.scrollEnd();
    for (const left of [160, 220, 280, 340, 400]) {
      await clock.advance(50);
      clock.scroll(left);
      clock.scrollEnd();
      expect(rests, `no rest while the scroll is at ${left}`).toEqual([]);
    }

    await clock.advance(400);
    expect(rests, "one rest, at the momentum's end").toEqual([400]);
  });

  test("a finger that lifts mid-bounce does not rest the carousel", async () => {
    const { clock, rests } = harness;

    // iOS: a `touchstart` lands during a bounce, `scrollend` follows ~10ms
    // later, and the rubber band keeps moving after the finger lifts.
    clock.touch("touchstart");
    clock.scroll(200);
    clock.scrollEnd();
    clock.touch("touchend");
    await clock.advance(60);
    expect(rests, "the bounce is still running").toEqual([]);

    // The bounce continues past the lift, so the rest must keep waiting.
    for (const left of [260, 320, 360]) {
      await clock.advance(60);
      clock.scroll(left);
      clock.scrollEnd();
      expect(rests, `no rest while the bounce is at ${left}`).toEqual([]);
    }

    await clock.advance(400);
    expect(rests, "it rests once the bounce is over").toEqual([360]);
  });

  test("a still scroll rests once, where it stopped", async () => {
    const { clock, rests } = harness;

    clock.scroll(400);
    await clock.advance(900);

    expect(rests, "it must rest, exactly once").toEqual([400]);
  });

  // `carousel-api` reads these two to decide whether the final position is the
  // browser's to line up or the carousel's to spring to. If either is wrong the
  // carousel fights the snap it just waited for, which is the defect again.
  test("it reports the user's scroll as live until it rests", async () => {
    const { motion, clock } = harness;

    expect(motion.isScrolling(), "nothing has scrolled yet").toBe(false);
    expect(motion.restedFromScroll(), "so nothing rested from a scroll").toBe(false);

    clock.scroll(180);
    expect(motion.isScrolling(), "a scroll in progress is live").toBe(true);
    expect(motion.restedFromScroll(), "and has not rested").toBe(false);

    // An early `scrollend` must not flip the flag that hands the position to
    // CSS snapping.
    clock.scrollEnd();
    await clock.advance(140);
    expect(motion.isScrolling(), "an early `scrollend` does not end the scroll").toBe(true);
    expect(motion.restedFromScroll(), "nor does it count as a rest").toBe(false);

    await clock.advance(400);
    expect(motion.isScrolling(), "it is no longer scrolling").toBe(false);
    expect(
      motion.restedFromScroll(),
      "the position is now the browser's to line up"
    ).toBe(true);
  });

  test("a programmatic move clears the rested-from-scroll claim", async () => {
    const { motion, clock } = harness;

    clock.scroll(400);
    await clock.advance(900);
    expect(motion.restedFromScroll()).toBe(true);

    // Paging by button springs from here, so the position is no longer the
    // browser's: `isLeftToBrowser` must stop vouching for it.
    motion.moveTo(2);
    expect(
      motion.restedFromScroll(),
      "a spring takes the position back from the browser"
    ).toBe(false);
    expect(motion.isScrolling(), "and it is not a user scroll").toBe(false);
  });

  test("a scroll off a page waits the whole quiet window", async () => {
    const { clock, rests } = harness;

    // 120px is not a page. A short gap may still be momentum, so the rest waits
    // for the full window instead of accepting the first pause.
    clock.scroll(120);
    clock.scrollEnd();
    await clock.advance(150);
    expect(rests, "150ms off a page is not yet rest").toEqual([]);

    await clock.advance(300);
    expect(rests, "it rests after the quiet window").toEqual([120]);
  });
});
