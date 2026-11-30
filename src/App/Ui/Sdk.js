// The ui-sdk adapter (ADR-019). Plumbing only.
//
// One arm, one behavior: the carousel. This file binds `Layer.Carousel` to
// ui-sdk's Carousel parts and composes them with `createComponent` — the call
// `purs-solid` itself uses (`Solid.Internal.View.componentElement`), which is
// why context providers work across the seam. Calling a part function
// directly loses the context and throws `"The content part must be used
// inside its primitive's root."`; that is the one non-obvious rule here.
//
// Props are read through getters so ui-sdk sees live values rather than the
// snapshot captured at render time. On the client a stale `page` would make
// the pager disagree with the scroll position it just produced.
//
// ## One compiled tree, not two
//
// ui-sdk ships raw `.jsx` under the `solid` export condition, and esbuild
// cannot compile it: Solid 2 moved the JSX runtime behind `@solidjs/web`,
// whose `jsx-runtime` entry does not export `jsx` for a generic pass.
// `scripts/build-ui-sdk.js` runs `@solidjs/compiler` once with
// `generate: "universal"`, which is Solid 2's single output for a tree that
// renders to a string on the server and hydrates in the browser.
//
// Compiling `ssr` and `dom` separately — the previous approach — produced
// byte-identical *markup* and still broke hydration: the two builds emit
// different instructions, and ui-sdk's parts branch on `isServer`/
// `isHydrating` internally. `/en/marine` logged `hydration-ok` and then
// emptied `<body>`. One tree removes the class of bug rather than the symptom,
// so this file no longer imports `isServer` and no longer chooses a module.
//
// ## What is deliberately absent
//
// Dialog, Drawer, Menu and Preferences were spiked and measured, and none is
// used. The drawer is CSS-only (DaisyUI opens it with no JavaScript at all)
// and the lightbox opens through native `command` / `commandfor`, so neither
// needed JS behavior; the cost of carrying them is real, measured against a
// 228 kB app-only bundle:
//
//   carousel only ................ 361 kB (113 kB gzip)
//   carousel + dialog ............ 459 kB (148 kB gzip)
//   all four ..................... 552 kB (176 kB gzip)
//
// ADR-019 records the decision: adopt where a behavior is already JS-only, not
// where CSS already owns it.
import { createComponent } from "solid-js";
// purs-solid's element representation is not a Solid `JSX.Element`: it is a
// lazily-realized `El` object, and `realize` turns one into the node Solid can
// insert. Handing an `El` straight to `createComponent` inserts nothing,
// because Solid sees an ordinary object. Passing it through `realize` is what
// makes the two JSX dialects compose.
import { realize } from "../../output/Solid.Internal.View/foreign.js";
// A plain relative specifier, not a `#ui-sdk/*` subpath import. Both depths
// this file occupies are two levels below the repo root — `src/App/Ui/` in the
// source tree and `output/App.Ui.Sdk/` after spago copies it — so this one
// path resolves from either. A subpath import would need a package scope under
// `output/`, and spago owns `output/package.json`: it rewrote it and the
// server died with `Cannot find module '#ui-sdk/carousel.js'` right after a
// clean build.
import * as carousel from "../../output/App.Ui.Sdk.Generated/carousel.js";

export const renderBehavior = ({ behavior, slides, chrome }) => {
  // A string, never `constructor.name`. Minification renames constructor
  // functions, so an identity check passes in development and throws
  // `no adapter for n` in the served bundle — which aborted hydration on
  // `/en/marine` while the server markup still looked perfect.
  if (behavior.layer !== "carousel") {
    throw new Error(`App.Ui.Sdk: no adapter for ${behavior.layer}`);
  }
  // `Maybe Int` is not `Int | undefined`: `Nothing` compiles to a singleton
  // *object*, so `page ?? undefined` hands ui-sdk an object, it treats the
  // carousel as controlled, writes that object into state, and `stepPage`
  // then returns the page unchanged — the pager looked alive and every press
  // was a no-op. `Just` carries `value0`; anything else means uncontrolled.
  const page = behavior.page;
  const pageValue = page != null && typeof page === "object" && "value0" in page ? page.value0 : undefined;
  return createComponent(carousel.Carousel, {
    get "aria-label"() {
      return behavior.label;
    },
    get class() {
      return behavior.rootClass;
    },
    // Only when controlled. Passing a constant page makes ui-sdk re-assert
    // it on every press, so the carousel snaps back and `scrollLeft` never
    // moves — the symptom was a pager that looked live and did nothing.
    get page() {
      return pageValue;
    },
    // ui-sdk reports the settled page through `onPageChangeComplete`, not
    // `onPageChange`: the latter is only consulted when `page` is controlled,
    // and this carousel deliberately leaves the page to the primitive (a
    // constant `page` would undo every press). `onPageChangeComplete` fires
    // once the scroll settles, which is exactly when the app's mirror should
    // update — a mid-gesture value would fight the animation.
    //
    // The trailing `()` is load-bearing: a PureScript `Effect Unit` is a
    // thunk, so `behavior.onPageChange(value)` only *builds* the effect. Not
    // running it silently discarded every page change — the scroll moved and
    // the status text stayed at `01 / 12`.
    //
    // `value - 1` is the other half: ui-sdk counts pages from 1 (`page: 1` is
    // the first slide) and this seam's `page` is a 0-based index like every
    // other index in the app. Reporting ui-sdk's number unchanged made the
    // pager read `01 / 12` → `03 / 12` on the first press, off by one for the
    // rest of the run.
    onPageChangeComplete: (value) => behavior.onPageChange(value - 1)(),
    get children() {
      return [
        createComponent(carousel.CarouselViewport, {
          get class() {
            return behavior.viewportClass;
          },
          get children() {
            return createComponent(carousel.CarouselContent, {
              get children() {
                return slides.map((slide) =>
                  createComponent(carousel.CarouselItem, {
                    get children() {
                      return realize(slide);
                    },
                  }),
                );
              },
            });
          },
        }),
        // The step buttons are ui-sdk's, not the app's: they carry the
        // `aria-controls` wiring to the content id, the `aria-disabled` state
        // and the click-to-page behavior. Rendering them by hand is how the
        // pager went missing while the slides survived — the seam composed
        // the region without its controls.
        createComponent(carousel.CarouselPrevious, {
          get "aria-label"() {
            return behavior.prevLabel;
          },
          get class() {
            return behavior.prevClass;
          },
        }),
        createComponent(carousel.CarouselNext, {
          get "aria-label"() {
            return behavior.nextLabel;
          },
          get class() {
            return behavior.nextClass;
          },
        }),
        // The thumbnail strip is ui-sdk's indicator group, not an app-built
        // row of buttons. That is what makes it keyboard-navigable: the group
        // is a `tablist` with one tab stop, each indicator a `tab` carrying
        // `aria-selected`, `aria-controls` and the Arrow/Home/End roving that
        // the primitive owns. Hand-rolling the strip is how a carousel ends up
        // reachable only by mouse and by a fixed set of arrow keys.
        //
        // Rendered before the app's chrome so the strip sits with the slides it
        // controls, and only when there is something to show: an indicator
        // group for one slide is noise.
        ...(behavior.thumbs.length === 0
          ? []
          : [
              createComponent(carousel.CarouselIndicatorGroup, {
                get "aria-label"() {
                  return behavior.thumbGroupLabel;
                },
                get class() {
                  return behavior.thumbClass;
                },
                get children() {
                  return behavior.thumbs.map((thumb) =>
                    createComponent(carousel.CarouselIndicator, {
                      get children() {
                        return realize(thumb);
                      },
                    }),
                  );
                },
              }),
            ]),
        ...chrome.map(realize),
      ];
    },
  });
};

export const isAvailable = true;
