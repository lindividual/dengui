# dengui

A cross-platform UI framework written in **pure MoonBit**. One widget tree,
one layout engine, one display-list protocol — rendered natively on the
web, macOS, and iOS.

```
                    your app (pure MoonBit, platform-agnostic)
                    ┌──────────────────────────────┐
                    │  model → update → view       │
                    └──────────────┬───────────────┘
                                   │ widget tree
                          ┌────────▼────────┐
                          │   dengui/core   │  flexbox-ish layout,
                          │  layout engine  │  canvas display list
                          └────────┬────────┘
                                   │ frame JSON (one protocol)
              ┌────────────────────┼─────────────────────┐
              │                    │                     │
        ┌─────▼─────┐       ┌──────▼──────┐       ┌──────▼──────┐
        │ webcanvas │       │ hosts/macos │       │  hosts/ios  │
        │ canvas 2d │       │  AppKit +   │       │  UIKit +    │
        │   (js)    │       │  CoreText   │       │  CoreText   │
        └───────────┘       └─────────────┘       └─────────────┘
```

The shells are deliberately thin: they paint rectangles and text, forward
input events, and nothing else. All layout, state, hit-testing, and
rendering logic lives in shared MoonBit code.

## Why

- **Pure MoonBit apps.** Application code — including game loops, timers,
  and text editing — is 100% MoonBit, unit-testable with `moon test` on
  the native target with zero host dependencies.
- **One protocol, many shells.** `core/canvas.mbt` lowers the widget tree
  to a flat display list; `core/framejson.mbt` serializes it. Any host
  that can draw rects and text can be a dengui shell in a few hundred
  lines.
- **Exact text.** Native shells measure text with the same platform
  font APIs they draw with, so layout never disagrees with painting.
- **Dirty-pull rendering.** Apps publish a dirty flag; shells pull a
  frame only when something changed. No diffing thrash, no wasted paints.

## Demos

<p>
  <img src="docs/screenshots/snake-web.png" width="260" alt="snake on web">
  <img src="docs/screenshots/todo-macos.png" width="260" alt="todo on macOS">
  <img src="docs/screenshots/snake-ios.png" width="120" alt="snake on iOS">
</p>

Three complete apps ship in `demos/`:

| demo    | shows off                                                    |
|---------|--------------------------------------------------------------|
| `snake` | keyboard control, tick-driven game loop, overlay panels      |
| `todo`  | text input, filtering, persistent-feeling interactive lists  |
| `chat`  | scrollable message flow, bubbles, input row                  |

Each demo is a platform-agnostic MoonBit package (`demos/<x>/<x>.mbt`)
plus tiny per-shell entry packages (`web/`, `mac/`, `ios/`) that compose
it with a host. The logic tests run everywhere: `moon test` — 33 passing.

## Quick start

You need the [MoonBit toolchain](https://www.moonbitlang.com/download/)
(`moon` ≥ 0.6) — and Xcode command line tools for the native shells.

### Web

```sh
./scripts/build-web.sh          # assembles dist/{chat,snake,todo}
npx serve dist/snake            # any static server works
```

Each `dist/<demo>/` is a self-contained static site: the wasm/js runtime,
the shared canvas interpreter, and an `index.html`.

### macOS

```sh
./hosts/macos/build.sh snake    # or todo / chat
open dist/mac/snake/dengui-demo.app
```

A real `.app` bundle: AppKit window, CoreText text measurement, keyboard
and scroll events wired to the same protocol as the web shell.

### iOS

```sh
./hosts/ios/build.sh snake
xcrun simctl boot "iPhone 17" 2>/dev/null
xcrun simctl install booted dist/ios/snake/dengui-demo.app
xcrun simctl launch booted org.moonbit.dengui.demo
```

UIKit + CoreText shell. The MoonBit runtime cross-compiles with the
system-malloc allocator; see `hosts/ios/rtstubs/` for the handful of
POSIX shims the iOS SDK needs. On a phone, swipes are the arrow keys.

## Writing an app

A dengui app implements `shell/ShellApp` — look at
`demos/snake/mac/entry.mbt` for the smallest complete example:

- `view(width, height)` returns a widget tree (`core/ui.mbt`:
  `column`, `row`, `text`, `input`, `button`, …)
- events arrive as semantic actions your view attached (`on_tap`,
  `on_input`, `on_key`, …)
- a tick callback drives animations and game loops

There is no platform `#if`: the same `snake.mbt` runs on all three
shells bit-for-bit.

## Repository layout

```
core/       widget tree, layout, canvas pipeline, frame protocol — no platform deps
shell/      ShellApp trait + dirty-pull glue shared by native shells
webcanvas/  the web shell's MoonBit half + dengui.js canvas interpreter
hosts/      native shells: macos (AppKit), ios (UIKit)
demos/      snake, todo, chat — each with web/ mac/ ios/ entry packages
scripts/    build-web.sh and friends
```

## Status and roadmap

- [x] Web (canvas 2d)
- [x] macOS (AppKit)
- [x] iOS (UIKit)
- [ ] Android — the protocol is ready for it: what remains is
      cross-compiling the MoonBit runtime with the NDK and writing a
      Kotlin/JNI shell. Contributions welcome.
- [ ] IME / composition input, clipboard, accessibility tree

This framework was extracted from a production codebase. It is young;
expect sharp edges, and please report them.

## License

MIT
