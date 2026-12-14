# dengui website

The website is a dengui application. [site/view.mbt](site/view.mbt)
uses `@ui.ui_page`, sections, adaptive grids, controls and charts to
declare the page. Its features section uses a responsive `@ui.compose` group
with native text and image nodes. [site/model.mbt](site/model.mbt) owns the menu, appearance,
selected example, per-example drafts and execution requests via `@ui.app`.
[site/entry.mbt](site/entry.mbt) registers this core with the regular bridge.

The Web host mounts that page into the empty root in `public/index.html`.
`public/app.js` provides anchor and brand rendering, editor
highlighting, clipboard access and an isolated worker for previewing code.
The header is a single `@ui.navigation` with `.style(TopBar)` and a custom
`.content` row. The logo, theme control and mobile menu button sit beside
five destinations. The browser adapter maps those destinations to fragment
links and reports visible sections to the reducer for scroll highlighting.
Direct links and browser history work with the same controls. Light and dark palettes use
`UiStyle`, paired chart paints and two landscape assets. The header toggle
persists only the explicit theme in `localStorage`. The footer control
restores the live system setting.

## Build and test

Build from the `website` directory with Node 24,
npm, MoonBit and its matching core sources.

```sh
npm ci
npm run build
npm run serve
```

Open http://localhost:3000 in a browser with Web Workers and WasmGC.
Serve the entire `dist/` directory over HTTP. No server-side compilation or
account is required by the app. The build uses `$MOON_HOME/lib/core` or
`~/.moon/lib/core`. Set `MOON_CORE` to override that path. To use a previously
built JS host, set `DENGUI_WEB_BUILD` to the directory containing
`semantic/semantic.js` and `measured/measured.js`. To reuse a compiled
site bundle set `DENGUI_SITE_BUILD` to the ES module generated for
`website/site`.

The build compiles all examples in `public/samples.js` and renders their
initial states to catch invalid code. Editing an example loads the compiler
and libraries on the first run. A worker compiles a single MoonBit function
`view(Int32) -> Array[@ui.UiItem]` with the UI package available as `@ui`.
The **阅读进度** and **响应式布局** examples use `view(Int32) -> @ui.UiLayout` so it can
return a full page. In 阅读进度, select 在读, save the book with 收藏 and
advance ten pages. The column supplies a shared label builder and outline
style. The toggle and next button override only the style. Try changing
`.style(Outlined)` to `.style(Filled)` to restyle the picker while keeping
the other controls intact. In 响应式布局, click 登船, then expand the preview on a wide screen.
The two columns share available space and the visit count stays intact.
The main theme control also switches the example between day and night art.
Use integer `ui_event` payloads to replace the model. There is no package
installer, file access or persistent storage. Each run starts at zero and
times out after 30 seconds. Edits survive switching tabs until page reload.

Run `npm test` after building. It uses a loopback server and a local Chromium
executable (`CHROMIUM`, default `/usr/bin/chromium`) to check the examples,
events, chart navigation, source edits, compiler errors, theme switching
and persistence. Mobile checks open the menu at multiple widths, tap every
link, test short landscape viewports and check the menu after resizing. They also check page width with all six example tabs.
