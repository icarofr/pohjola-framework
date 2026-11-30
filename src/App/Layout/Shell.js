// | The shell needs one thing the `web-*` packages do not expose: a way to
// | run an effect after the browser finishes the task that triggered it.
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
