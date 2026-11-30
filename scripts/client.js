// Browser entry: hydrate the shell the server rendered (ADR-017).
//
// Everything real lives in `App.Browser.Entry` (PureScript). This file is the
// one line of glue that calls it, so the bundle has a single entry and no
// second script layer.
import { main } from "../output/App.Browser.Entry/index.js";

main();
