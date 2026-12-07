# dengui

A cross-platform UI framework written in **pure MoonBit**. One widget tree
and application model, with two backend paths: a canvas display-list protocol
for custom raster UI, and a semantic op protocol mirrored as native controls
on macOS and iOS.

```
                    your app (pure MoonBit, platform-agnostic)
                    ┌──────────────────────────────┐
                    │  model → update → view       │
                    └──────────────┬───────────────┘
                                   │ widget tree
                          ┌────────▼────────┐
                          │   dengui/core   │  SwiftUI-inspired layout,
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
- **Two backend protocols, one app model.** `core/canvas.mbt` lowers the
  widget tree to a flat display list for raster shells; `core/protocol.mbt`
  emits semantic ops that Apple hosts mirror as real SwiftUI/UIKit controls.
  Snake stays canvas-native; todo and chat exercise both paths.
- **Exact text.** Native shells measure text with the same platform
  font APIs they draw with, so layout never disagrees with painting.
- **Dirty-pull rendering.** Apps publish a dirty flag; shells pull a
  frame only when something changed. No diffing thrash, no wasted paints.

## Demos

<p>
  <img src="docs/screenshots/snake-web.png" width="260" alt="snake on web">
  <img src="docs/screenshots/todo-macos.png" width="260" alt="todo on macOS">
  <img src="docs/screenshots/snake-ios.png" width="120" alt="snake on iOS">
  <img src="docs/screenshots/reminder-macos.png" width="360" alt="macOS Reminders mock in dengui">
</p>

The demo apps ship in `demos/`:

| demo    | shows off                                                    |
|---------|--------------------------------------------------------------|
| `snake` | keyboard control, tick-driven game loop, overlay panels      |
| `todo`  | text input, filtering, persistent-feeling interactive lists  |
| `chat`  | scrollable message flow, bubbles, input row                  |
| `reminder` | macOS Reminders-style split view, cards, flags, completion |
| `music` | transport controls, host-owned audio clock, synced lyrics    |

Each demo is a platform-agnostic MoonBit package (`demos/<x>/<x>.mbt`)
plus tiny per-shell entry packages (`web/`, `mac/`, `ios/`) that compose
it with a host. The logic tests run everywhere: `moon test`.

## Quick start

You need the [MoonBit toolchain](https://www.moonbitlang.com/download/)
(`moon` ≥ 0.6) — and Xcode command line tools for the native shells.

### Web

```sh
./scripts/build-web.sh          # assembles dist/{chat,music,reminder,snake,todo}
npx serve dist/snake            # any static server works
```

Each `dist/<demo>/` is a self-contained static site: the wasm/js runtime,
the shared canvas interpreter, and an `index.html`.

### macOS

```sh
./hosts/macos/build.sh snake           # canvas: snake / todo / chat
./dist/mac/snake

./hosts/macos/build-semantic.sh todo   # native semantic controls: todo / chat
./dist/mac/todo-semantic
```

The canvas shell is an AppKit/CoreText painter. The semantic shell mirrors
MoonBit's widget ops as native SwiftUI controls.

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

## Agent-native debugging

Development shells can expose a loopback newline-JSON control socket with
`DENGUI_DEBUG_PORT`. Agents can inspect `ui_tree`, `state`, `platform`, drive
semantic intent (`ui_input`, `ui_submit`, `ui_tap`) or canvas input, and poll
`wait_for`/`wait_settle` without blocking the UI/runtime owner thread:

```sh
moon run -q --target native scripts/cmd/agent_smoke mac-semantic todo
moon run -q --target native scripts/cmd/agent_smoke mac-semantic reminder
moon run -q --target native scripts/cmd/agent_smoke mac-canvas chat
moon run -q --target native scripts/cmd/agent_smoke ios-semantic todo --udid <simulator-udid>
moon run -q --target native scripts/cmd/agent_smoke android-compose todo
```

Automation entrypoints are ordinary executable MoonBit packages under
`scripts/cmd/`; they share socket/process/JSON helpers through the same-module
`dengui/scripts/lib` package rather than duplicating standalone `.mbtx` code.

The command schema is in `docs/agent-native-v0.md`; the layout subset is in
`docs/layout-contract-v0.md`; the iteration plan is in `docs/agent-native-roadmap.md`. The bridge supports semantic test-id driving,
structured settle checks, framework/native layout inspection, and host view capture.
The socket is loopback-only and off by default;
it is a development instrument, not a production feature.

## Writing an app

A dengui app implements `shell/ShellApp` — look at
`demos/snake/mac/entry.mbt` for the smallest complete example:

- `view(width, height)` returns a widget tree (`core/ui.mbt`:
  `vstack`, `hstack`, `zstack`, `text`, `input`, `button`, …)
- events arrive as semantic actions your view attached (`on_tap`,
  `on_input`, `on_key`, …)
- a tick callback drives animations and game loops

There is no platform `#if`: the same `snake.mbt` runs on all three
shells bit-for-bit.

## Vector shapes

`@core.shape(path)` renders SVG path data (the `d` attribute — M/L/H/V/C/Q/Z)
filled with the `Color` prop, scaled uniformly from a square authoring
viewport (`ShapeViewport`, default 24) into the node's box. This is the
portable answer to icon fonts: every host consumes the same wire format —
web `Path2D` and Compose `PathParser` parse it natively, Apple hosts use
`hosts/apple/VectorPath.swift` (verbs shared between the SwiftUI semantic
mirror and the AppKit canvas painter). The music demo's transport controls
are the reference usage. Font glyphs are platform-dependent (coverage and
emoji-presentation vary — U+23F8 renders as a color emoji tile on Android)
and should not carry essential UI.

## Host-owned services: audio v0

Every semantic shell includes a reference audio service. An app opts in by
exporting two functions from its entry package:

- `deng_audio_intent() -> String`: JSON desired transport state
  (`version`, `track`, `playing`, `position`, `position_revision`, `duration`).
  An empty string means "no audio", the same opt-out shape as
  `deng_tick_interval_ms` returning zero.
- `deng_audio_position(position: Double)`: pushes the host clock back into
  the app as an explicit model update

The host reconciles desired state with real playback and owns the clock
(`AudioContext.currentTime` on web, the mach timebase on Apple hosts,
`System.nanoTime` on Android). MoonBit mirrors the positions it is handed;
it does not integrate playback time itself. `position` is therefore not a
seek command by itself: the app increments `position_revision` only for an
explicit reset/seek, and the host applies an exact position only when that
revision or the track changes. Pause never rewinds to a stale mirror.

When a valid intent contract is present the host suppresses the entry's
tick fallback entirely — both driving position would double-advance
playback — so positions on an audio-capable host are continuous rather than
half-second steps. Hosts reconcile the service immediately after
model-changing events (taps, keys, debug commands), not only on their poll
tick, which is what makes pause freeze at the tap instead of up to one tick
later.

All four reference services (web, macOS, iOS, Android) render the same
procedural synth arrangement because the demo ships no recorded assets;
sound production is a host implementation detail outside the contract. The
web service schedules per-note oscillators; the Apple and Android services
instead evaluate the mix analytically — every voice is a pure function of
song position — rendering PCM chunks onto a single `AVAudioPlayerNode` /
streaming `AudioTrack`.

## Repository layout

```
core/       widget tree, layout, canvas pipeline, frame protocol — no platform deps
shell/      ShellApp trait, dirty-pull glue, semantic glue, agent command core
webcanvas/  the web canvas shell's MoonBit half + dengui.js canvas interpreter
webdom/     the web DOM shell's MoonBit half + dengui-dom.js semantic mirror
hosts/      native shells: shared Apple mirror/debug transport, macos, ios,
            android-compose (default Android backend), android (legacy WebView)
demos/      snake, todo, chat, reminder, music — demos have the platform entries they exercise
scripts/    build-web.sh plus MoonBit command packages in cmd/ and shared helpers in lib/
```

## Status and roadmap

- [x] Web canvas (canvas 2d, dumb-painter) and web DOM (semantic mirror —
      selectable text, real inputs, browser accessibility tree)
- [x] macOS canvas (AppKit) and semantic (SwiftUI/AppKit) shells
- [x] iOS canvas (UIKit) and semantic (SwiftUI/UIKit) shells
- [x] Agent-native loopback debug bridge v0
- [x] Android semantic shell (`hosts/android-compose`) — the MoonBit core
      cross-compiled with the NDK, bridged over JNI and mirrored into
      Jetpack Compose. This is the default Android backend; build with
      `hosts/android-compose/build.sh <demo> build`.
- [x] Android WebView shell (`hosts/android`, pure Java + aapt2/d8, no
      gradle) — legacy canvas fallback that runs the web bundle inside an
      Android process. Kept for reference; prefer the Compose backend.
- [ ] Android native canvas shell — a Kotlin/JNI painter for the canvas
      protocol. Contributions welcome.
- [ ] IME / composition input, clipboard, product-grade accessibility tree

This framework was extracted from a production codebase. It is young;
expect sharp edges, and please report them.

## License

MIT
