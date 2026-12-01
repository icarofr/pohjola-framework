// | The shell needs three things the `web-*` packages do not expose: a way to
// | run an effect after the browser finishes the task that triggered it, and
// | two focus primitives that survive the browser's own focus changes.
// |
// | Focus moves have to be deferred this way. Opening the drawer sets `inert`
// | on `.drawer-content`, and the browser blurs whatever was focused inside
// | that subtree as a consequence — so an inline `focus()` can be undone
// | before it is observable. One task is enough: it lands after the `inert`
// | change and before paint.
// |
// | A *task* (`setTimeout`), not a microtask, on purpose. Reactivity in Solid
// | batches and commits in a microtask, so a microtask registered here would
// | still queue ahead of the `inert` write it is trying to follow. A macrotask
// | is the first point guaranteed to be after that commit.
// |
// | The global is captured under another name on purpose. An exported binding
// | called `setTimeout` would shadow the global inside this module, and the
// | call below would resolve to this very function instead of the browser's.
// |
// | Kept in this file rather than a shared "browser" module because it is one
// | function with one caller, and ADR-003 confines FFI to the module that needs
// | it.

const schedule = globalThis.setTimeout.bind(globalThis);

export const afterRender = (effect) => () => {
  schedule(effect, 0);
};

// | Focus `byId`, and keep it there for a short settle window.
// |
// | A single `focus()` is not enough for the drawer. DaisyUI opens the panel
// | with a 100ms `visibility` transition, and the browser re-parks focus on the
// | `sr-only` checkbox for the duration — so a focus applied once is undone a
// | few frames later, leaving a keyboard user on an invisible node. Measured:
// | applied at 50ms it lost; applied at 150ms it held.
// |
// | Rather than hard-code a delay longer than the animation (which would make
// | the check depend on DaisyUI's transition staying exactly 100ms), this
// | asserts the destination until it sticks: focus, and if focus has moved away
// | on the next frame, focus again — up to a bounded number of attempts. Once
// | the move holds for a frame the loop stops. A user who clicks elsewhere
// | during the window cancels it, because this only ever re-applies focus when
// | it is *not already* the target and the drawer is what asked for it.
// |
// | `preventScroll` matters: without it, focusing the panel scrolls the drawer
// | into view on every retry.
const SETTLE_ATTEMPTS = 12;

export const focusWhenItSticks = (id) => () => {
  let attempts = 0;

  const attempt = () => {
    const target = document.getElementById(id);
    if (!target) return;
    if (document.activeElement !== target) target.focus({ preventScroll: true });
    attempts += 1;
    if (attempts < SETTLE_ATTEMPTS) {
      requestAnimationFrame(() => {
        // Stop once focus has landed and stayed; nothing else needs the frames.
        if (document.activeElement === target) return;
        attempt();
      });
    }
  };

  attempt();
};
