// The ui-sdk component tree for the **browser** bundle. (ADR-026)
//
// `package.json`'s `browser` field remaps this module to `tree.dom.js` for the
// browser build, so each bundle gets exactly one tree and never evaluates the
// other.
//
// Why this indirection exists: `App.Ui.Sdk.js` used to pick with
// `isServer ? ssr : dom` on two static imports. ESM hoists both imports, so the
// server evaluated the *dom* tree as well — and that tree calls `notSup()` at
// module scope (`var _tmpl$ = notSup("<div>")` in `popup.js`), which throws
// "Client-only API called on the server side" before a single request is served.
// Carousel escaped only because its dom tree has no template literal; drawer,
// menu and popover all reach `popup.js`.
//
// A `browser` remap moves the choice to the bundler, where it belongs: esbuild
// applies it when `platform`/`conditions` say browser, and spago's node bundle
// ignores it. That also removes the possibility of the two disagreeing.
export * as carousel from "../output/App.Ui.Sdk.Generated/dom/carousel.js";
export * as drawer from "../output/App.Ui.Sdk.Generated/dom/drawer.js";
export * as menu from "../output/App.Ui.Sdk.Generated/dom/menu.js";
export * as preferences from "../output/App.Ui.Sdk.Generated/dom/preferences.js";
