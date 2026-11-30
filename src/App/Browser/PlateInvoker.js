// | One document-level delegation for the photo tiles.
// |
// | A tile is `command="show-modal" commandfor="atelier-lightbox" value="3"`.
// | The native Invoker Command opens the dialog with no script; this only adds
// | the argument the command cannot carry, so the lightbox lands on the plate
// | whose tile was clicked instead of on the first one.
// |
// | Why delegate instead of wiring each tile: the tiles are server markup and
// | may be in the document before any bundle runs, may hydrate later, and are
// | re-created on every navigation. One listener on `document` survives all
// | three, and there is no per-element state to lose.
// |
// | Why scrolling the viewport instead of pressing the indicator: ui-sdk owns
// | the page, the scroll position and `aria-selected`, and it listens to this
// | very viewport, so a `scrollTo` lands through the same reader a gesture
// | would. An indicator press would also be correct, but it animates a spring;
// | this is a dialog that just opened on a photo the visitor picked, so the
// | photo should already be there on the first frame, with no animation to
// | lose a keypress inside.

let pendingPlate = null;

// Curried: PureScript calls `impl(a)()`. An uncurried `(a) => () => {}` is
// what this needs to be; an uncurried `(a, b) => () => {}` compiles, links,
// and throws `TypeError: ... is not a function` at the call site the first
// time it runs, which is how this shipped broken once.
export const installPlateInvokerImpl = (plateSelector) => () => {
  if (globalThis.__plateInvokerInstalled) return;
  globalThis.__plateInvokerInstalled = true;

  // Which plate the next open should land on. Captured in the capture phase so
  // it is recorded before the Invoker Command's own activation behavior opens
  // the dialog: by the time `toggle` fires, the click is long over.
  document.addEventListener(
    "click",
    (event) => {
      const tile = event.target.closest?.(plateSelector);
      if (!tile) return;
      const plate = Number.parseInt(tile.value, 10);
      if (Number.isFinite(plate)) pendingPlate = plate;
    },
    true,
  );

  // Both the dialog and a `<details>` fire `toggle`; only the dialog matters.
  document.addEventListener("toggle", (event) => {
    const dialog = event.target;
    if (!dialog.matches?.("dialog[open]")) return;
    const plate = pendingPlate;
    pendingPlate = null;
    // `0` is the first photo, not "no plate": the hero tile and "show all"
    // both carry it. It has to be handled rather than skipped, because the
    // dialog keeps its scroll position when it closes, so reopening on the
    // hero after paging to the fourth photo must come back to the first.
    if (plate === null || !Number.isFinite(plate)) return;

    const viewport = dialog.querySelector("[data-slot='carousel-viewport']");
    if (!viewport) return;
    const slide = dialog.querySelector("[data-slot='carousel-item']");
    // `clientWidth`, not a `getBoundingClientRect` on the slide: `.closed` has
    // already been removed by the time `toggle` fires, so the dialog is laid
    // out on this tick and the scroller has its real size. Sizing this any
    // later is what made an immediate arrow keypress get lost - see below.
    const width = slide?.getBoundingClientRect().width || viewport.clientWidth;
    // `instant`, not the `auto` default: `auto` resolves to the computed
    // `scroll-behavior`, which the stylesheet could set to smooth and quietly
    // reintroduce the animation this exists to avoid.
    if (width > 0) {
      viewport.scrollTo({ left: plate * width, behavior: "instant" });
    }

    // ui-sdk does not see this write as its own (only its `write` sets the
    // flag), so it reads the jump back exactly as it reads a swipe: the page,
    // the pager, `aria-selected` and the live region all move, once, to where
    // the visitor clicked. That is the whole point of going through the
    // scroller instead of writing the primitive's state.
    //
    // This used to press the matching thumbnail *two frames later*, and that
    // was the bug behind "the carousel has no keyboard accessibility": the
    // press started a spring, and ui-sdk drops arrow keys while one runs, so
    // a visitor who opened a tile and immediately pressed ArrowRight had the
    // key silently eaten by an animation they never asked for. Both keypresses
    // in that window landed, and the carousel ended up one page from where it
    // started instead of two. Jumping here, synchronously, leaves no window.
    //
    // Focus is deferred for a different, unavoidable race: a modal `<dialog>`
    // runs its own focusing steps after it is shown, which lands on the close
    // button. This fires after them and puts a keyboard user on the carousel
    // viewport - the element carrying the arrow / Home / End handling -
    // instead of on "Close".
    requestAnimationFrame(() => {
      viewport.focus({ preventScroll: true });
    });
  }, true);
};
