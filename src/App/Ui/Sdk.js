// The ui-sdk adapter (ADR-019, ADR-026). Plumbing only.
//
// This file binds PureScript records to `@ui-sdk/solid` parts and composes
// them with `createComponent` — the call `purs-solid` itself uses
// (`Solid.Internal.View.componentElement`), which is why context providers
// work across the seam. Calling a part function directly loses the context and
// throws `"The content part must be used inside its primitive's root."`; that
// is the one non-obvious rule here.
//
// Props are read through getters so ui-sdk sees live values rather than the
// snapshot captured at render time. On the client a stale `open` would leave
// the trigger's `aria-expanded` disagreeing with the sheet.
//
// ## What is deliberately absent
//
// No key handling, no scroll arithmetic, no state mirroring. Each primitive
// owns its behavior and documents the callback for it. The two bugs this rule
// exists to prevent: a `forwardKeysToViewport` that re-dispatched `keydown` and
// duplicated the viewport's own handling, and a `plate * slideWidth` scroll
// write that landed between snap points.
import { createComponent } from "solid-js";
// ui-sdk's `render` contract expects the props to be spread onto a real
// element, and the element is built with this — the same helper ui-sdk uses
// internally (`dynamic(() => tag, { static: true })` in `use-primitive.js`).
// `createComponent("a", …)` is not equivalent: a string is treated as a
// component and the tag is never created.
import { dynamic } from "@solidjs/web";
// purs-solid's element representation is not a Solid `JSX.Element`: it is a
// lazily-realized `El` object, and `realize` turns one into the node Solid can
// insert. Handing an `El` straight to `createComponent` inserts nothing,
// because Solid sees an ordinary object. Passing it through `realize` is what
// makes the two JSX dialects compose.
import { realize } from "../../output/Solid.Internal.View/foreign.js";
// A plain relative specifier, not a `#ui-sdk/*` subpath import. Both depths
// this file occupies are two levels below the repo root — `src/App/Ui/` in the
// source tree and `output/App.Ui.Sdk/` after spago copies it — so this one path
// resolves from either. A subpath import would need a package scope under
// `output/`, and spago owns `output/package.json`.
//
// Two trees, chosen the way ui-sdk itself is: the server bundle resolves
// `@solidjs/web` to its server build and must get the `ssr` compile, the
// browser bundle resolves it to the DOM build and must get `dom`. `isServer` is
// the same flag `@solidjs/web` uses, so the two cannot disagree.
// The tree comes from `ui-sdk-trees/tree.js`, which `package.json`'s `browser`
// field remaps to the dom compile for the browser bundle. The bundler picks
// once, so each bundle contains one tree and never evaluates the other — a
// runtime `isServer ? ssr : dom` on two static imports does not work, because
// ESM hoists both and the dom tree throws at module scope on the server.
import * as tree from "../../ui-sdk-trees/tree.js";
// `@ui-sdk/core` is framework-agnostic (no JSX), so it needs no tree split: one
// import serves both bundles. The preference store, its storage adapter and the
// pre-paint script generator all live here.
import {
  createLocalStorage,
  createPreference,
} from "@ui-sdk/core";

const carousel = tree.carousel;
const drawer = tree.drawer;
const menu = tree.menu;
const preferencesLib = tree.preferences;

// `Maybe Int` is not `Int | undefined`: `Nothing` compiles to a singleton
// *object*, so `page ?? undefined` hands ui-sdk an object, it treats the
// carousel as controlled, writes that object into state, and `stepPage` then
// returns the page unchanged — a pager that looks alive and does nothing.
// `Just` carries `value0`; anything else means uncontrolled.
const pageOf = (page) =>
  page != null && typeof page === "object" && "value0" in page
    ? page.value0
    : undefined;

export const renderBehavior = ({ behavior, slides, chrome }) => {
  // A string, never `constructor.name`. See `App.Ui.Sdk.layerName`.
  if (behavior.layer !== "carousel") {
    throw new Error(`App.Ui.Sdk: no carousel adapter for ${behavior.layer}`);
  }

  const controller = carousel.createCarouselController();
  behavior.onController(controller)();

  return createComponent(carousel.Carousel, {
    get controller() {
      return controller;
    },
    get "aria-label"() {
      return behavior.label;
    },
    get class() {
      return behavior.rootClass;
    },
    // Only when controlled. Passing a constant page makes ui-sdk re-assert it
    // on every press, so the carousel snaps back and `scrollLeft` never moves.
    get page() {
      return pageOf(behavior.page);
    },
    // Both callbacks, and the ordering matters.
    //
    // `onPageChange` fires synchronously from `change()` the moment the
    // primitive decides on a new page. `onPageChangeComplete` fires later, from
    // `rested()`, once the scroll has stopped.
    //
    // Wiring only the first leaves the mirror wrong after a gesture resolves
    // backwards: a swipe that returns to its origin ends on a page the live
    // callback never reported, so a caption or pager keeps the number the
    // aborted gesture produced. The complete write re-asserts the truth after
    // the settle, which is the only moment the final page is known.
    //
    // Wiring only the *second* was the original desync: `aria-selected` moved
    // in the same frame while the pager and caption stayed on the old number
    // through the whole spring — about 900ms — then jumped a whole page.
    //
    // The trailing `()` is load-bearing: a PureScript `Effect Unit` is a thunk,
    // so `behavior.onPageChange(value)` only *builds* the effect. Not running
    // it silently discarded every page change.
    //
    // `value - 1` because ui-sdk counts pages from 1 and the caller's `page` is
    // a 0-based index like every other index in these apps. Reporting ui-sdk's
    // number unchanged makes the pager read `01 / 12` -> `03 / 12` on the first
    // press.
    onPageChange: (value) => behavior.onPageChange(value - 1)(),
    onPageChangeComplete: (value) => behavior.onPageChange(value - 1)(),
    get children() {
      return [
        createComponent(carousel.CarouselViewport, {
          get class() {
            return behavior.viewportClass;
          },
          // `autofocus` names the viewport, which is the element ui-sdk binds
          // Arrow/Home/End to. In a native `dialog`, Chromium otherwise focuses
          // the first focusable element, which is a scrollable wrapper, and the
          // arrow keys there page nothing.
          get autofocus() {
            return behavior.autofocus ? "" : undefined;
          },
          get children() {
            return createComponent(carousel.CarouselContent, {
              get children() {
                // Each slide is a `CarouselItem`, not a raw child of the
                // content. `CarouselItem` is what carries the item's
                // `role="group"`, the `aria-roledescription="slide"` and the
                // per-item label the primitive keeps in sync; handing the
                // words straight to `CarouselContent` renders visually
                // identical slides that a screen reader announces as one
                // undifferentiated wall of text.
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
        // `tabindex` is added, not restated: ui-sdk's `stepAttrs` emit none, and
        // without one Safari's limited Tab skips both arrows.
        createComponent(carousel.CarouselPrevious, {
          tabindex: 0,
          get class() {
            return behavior.prevClass;
          },
          get "aria-label"() {
            return behavior.prevLabel;
          },
          children: chrome[0] ? realize(chrome[0]) : undefined,
        }),
        createComponent(carousel.CarouselNext, {
          tabindex: 0,
          get class() {
            return behavior.nextClass;
          },
          get "aria-label"() {
            return behavior.nextLabel;
          },
          children: chrome[1] ? realize(chrome[1]) : undefined,
        }),
        behavior.thumbs.length > 0
          ? createComponent(carousel.CarouselIndicatorGroup, {
              get class() {
                return behavior.thumbClass;
              },
              get "aria-label"() {
                return behavior.thumbGroupLabel;
              },
              get children() {
                return behavior.thumbs.map((thumb, i) =>
                  createComponent(carousel.CarouselIndicator, {
                    page: i + 1,
                    children: realize(thumb),
                  }),
                );
              },
            })
          : undefined,
      ];
    },
  });
};

export const createDrawerHandle = () => drawer.createDrawerController();

export const renderDrawer = (props) => {
  // The caller made this controller and gave the header's trigger the same
  // one: a drawer opened from outside its own parts is exactly that.
  const controller = props.controller;

  return createComponent(drawer.Drawer, {
    get controller() {
      return controller;
    },
    side: props.side,
    // `true`: the page behind is inert and does not scroll, focus is trapped,
    // and an outside press closes. That is exactly the contract the hand-rolled
    // `inert` + Escape + overlay-<label> logic was reconstructing by hand.
    modal: true,
    closeOnOutsidePress: true,
    onOpenChange: (open) => props.onOpenChange(open)(),
    get children() {
      return [
        // It manages its own opacity against the drawer's progress; do not
        // animate it separately.
        createComponent(drawer.DrawerBackdrop, {}),
        createComponent(drawer.DrawerContent, {
          get class() {
            return props.sheetClass;
          },
          get id() {
            return `${props.id}-panel`;
          },
          get "aria-label"() {
            return props.sheetLabel;
          },
          // Opening with touch focuses the dialog itself unless this says
          // otherwise; `"auto"` keeps the on-screen keyboard away.
          initialFocus: "auto",
          // Lazy: `DrawerClose` inside reads the drawer's context at creation
          // time, so it can only be built from inside the root.
          get children() {
            // `realize` is what turns a purs-solid `El` into a node Solid can
            // insert; handing the `El` itself inserts nothing and hydration then
            // throws "insertBefore ... not of type 'Node'".
            return [realize(props.content())];
          },
        }),
      ];
    },
  });
};

// The hamburger calls this. `open()` on a controller is documented for exactly
// this: opening a drawer from a control outside it.
export const openDrawer = (handle) => () => handle.open();

export const renderMenu = (props) => {
  return createComponent(menu.Menu, {
    get children() {
      return [
        createComponent(menu.MenuTrigger, {
          get class() {
            return props.triggerClass;
          },
          get "aria-label"() {
            return props.triggerLabel;
          },
          children: props.triggerContent ? realize(props.triggerContent) : undefined,
        }),
        createComponent(menu.MenuContent, {
          get class() {
            return props.contentClass;
          },
          get "aria-label"() {
            return props.contentLabel;
          },
          // Lazy: each item part is created here, inside the menu's own
          // children, so it can read the context the menu root provides.
          get children() {
            return props.items.map((make) => realize(make()));
          },
        }),
      ];
    },
  });
};

// The theme choice, as a ui-sdk preference.
//
// ## Two attributes, on purpose
//
// `data-theme-pref` carries the *choice* (`system` | `light` | `dark`), which is
// what the trigger's glyph is drawn from and what a returning visitor saved.
// `data-theme` carries the *resolved palette* (`pohjola` | `pohjola-dark`), which
// is what DaisyUI styles by.
//
// They cannot be one attribute, and this is the one place where "just use the
// primitive" needs a bridge:
//
// - DaisyUI's `prefersdark` theme is gated on `@media (prefers-color-scheme: dark)
//   { :root:not([data-theme]) }` (verified in the compiled sheet). So `system`
//   requires `data-theme` to be *absent* — writing `data-theme="system"` would
//   match no theme block and render the unstyled default.
// - `createPreference` can only put a *value* on its attribute; it has no
//   "remove the attribute" state.
//
// So the preference lives on `data-theme-pref`, which is a plain value and is
// what the primitive owns (storage, the pre-paint script, `system` following the
// OS). A subscriber then maps that choice onto the palette attribute, removing
// it for `system`. That is five lines of mapping against a documented contract,
// versus the ~120 lines of signal + `localStorage` + hand-written pre-paint
// script this replaces.
const THEME_PREF = "data-theme-pref";
const THEME_DARK = "pohjola-dark";
const THEME_LIGHT = "pohjola";

const themePreference = createPreference({
  attribute: THEME_PREF,
  global: true,
  values: ["system", "light", "dark"],
  defaultValue: "system",
  storage: createLocalStorage("theme"),
});

// Map the choice onto DaisyUI's palette attribute. Runs on every change and once
// at subscribe time. `system` removes the attribute so the sheet's
// `prefers-color-scheme` block applies.
const applyPalette = () => {
  if (typeof document === "undefined") return;
  const root = document.documentElement;
  const value = themePreference.get().value;
  if (value === "dark") root.setAttribute("data-theme", THEME_DARK);
  else if (value === "light") root.setAttribute("data-theme", THEME_LIGHT);
  else root.removeAttribute("data-theme");
};

export const setThemePreference = (value) => () => themePreference.set(value);

// The `Preferences` element. It renders the pre-paint inline script itself —
// which is what the hand-written `themeInitScript` did — and `nonce` is passed
// through so the CSP applies unchanged.
//
// `onChange` mirrors the choice into the app so the trigger draws the right
// glyph. The preference is the source of truth; this only reads it.
// A PureScript `Maybe String` arrives as the constructors: `Just v` is
// `{ value0 }`, `Nothing` compiles to a singleton *object* — so passing it
// straight to a DOM attribute renders `nonce="[object Object]"`, which the CSP
// then rejects (and the pre-paint script never runs). Unwrap here.
const maybeOf = (value) =>
  value != null && typeof value === "object" && "value0" in value
    ? value.value0
    : undefined;

export const chromePreferences = (nonce) => (onChange) => {
  themePreference.subscribe(() => {
    applyPalette();
    onChange(themePreference.get().value)();
  });
  applyPalette();
  onChange(themePreference.get().value)();
  // `nonce` is `undefined` on the client, which is correct: `Preferences`
  // renders its inline script only while unmounted, so the browser render emits
  // none and there is nothing for a CSP to check. It is only the server render
  // that needs the per-request nonce.
  return createComponent(preferencesLib.Preferences, {
    preferences: [themePreference],
    nonce: maybeOf(nonce),
  });
};

export const setPage = (controller) => (page) => () => controller.setPage(page);

// `DrawerClose` carries the drawer's own close path; a plain button with an
// `onClick` would have to re-derive it.
// The close control is the mirror of the trigger: same square, same glyph box,
// same 2-unit stroke, and the name for assistive tech only. `DrawerClose` owns
// the closing path, so this only draws.
export const drawerCloseButton = (props) =>
  createComponent(drawer.DrawerClose, {
    get class() {
      return props.class;
    },
    get "aria-label"() {
      return props.label;
    },
    get children() {
      const nodes = [];
      if (props.icon) nodes.push(realize(props.icon()));
      return nodes;
    },
  });

// A menu radio group. `MenuRadioGroup` owns the roving selection, `data-checked`
// and the "choose one" semantics; `render` turns each item into a native anchor
// when it has an `href`, which is what keeps the language menu crawlable and
// Enter-to-navigate.
//
// `onValueChange` is a PureScript `Effect Unit` thunk: `props.onValueChange(v)`
// builds it, the trailing `()` runs it.
export const radioItems = (props) =>
  createComponent(menu.MenuRadioGroup, {
    get name() {
      return props.name;
    },
    get value() {
      return props.value();
    },
    onValueChange: (value) => props.onValueChange(value)(),
    get children() {
      return props.items.map((item) =>
        createComponent(menu.MenuRadioItem, {
          get class() {
            return props.itemClass;
          },
          value: item.value,
          // `keepScroll` marks an item whose navigation is the *same view in
          // another language*, not a new page (the Datastar router's
          // `data-keep-scroll` contract, dropped in the Solid port). The marker
          // is read back by `App.Layout.LangScroll`, which carries the scroll
          // position across the document swap.
          ...(item.keepScroll ? { "data-keep-scroll": "" } : {}),
          // The documented native-link escape hatch: `render` receives the
          // props to spread and the part's state, and returns an element. This
          // is what keeps each language item a real `<a href="/fr">`, so the
          // no-JS contract holds and Enter follows the link.
          get render() {
            if (!item.href) return undefined;
            const choices = dynamic(() => "a", { static: true });
            return (itemProps) =>
              createComponent(choices, {
                ...itemProps,
                href: item.href,
                ...(item.keepScroll ? { "data-keep-scroll": "" } : {}),
              });
          },
          get children() {
            return item.label;
          },
        }),
      );
    },
  });

export const drawerClose = (handle) => () => handle.close();

export const isAvailable = true;
