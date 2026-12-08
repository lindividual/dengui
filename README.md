# dengui

A cross-platform UI framework whose core and application logic are written in
**MoonBit**. Platform hosts are thin adapters for windows, surfaces, native
controls, input, IME, accessibility, and OS services.

Dengui has two backend shapes for the same app model:

- **canvas**: MoonBit performs layout, hit testing, scrolling, and raster
  command generation; the host paints a display list.
- **semantic**: MoonBit reconciles a widget tree into ops; the host mirrors
  those ops as native/browser controls (SwiftUI/UIKit, Jetpack Compose, DOM).

```text
app core (pure MoonBit)
  model → update → view tree
         │
         ▼
dengui core (pure MoonBit)
  layout · reconciliation · events · scroll/hover state · automation projection
         │
         ├─ canvas display list ──▶ macOS / iOS / web canvas painters
         │
         └─ semantic ops ─────────▶ SwiftUI / Compose / DOM mirrors
```

The MoonBit-native direction is deliberate: portable policy and semantics
should be implemented in shared MoonBit, tested with `moon test --target native`,
and not duplicated across Swift/Kotlin/JavaScript shells.

## Core ideas

- **One app, multiple backends.** Demos share the same model/update/view code
  across canvas and semantic hosts.
- **Typed events, not raw platform noise.** Apps receive semantic intents such
  as click, input, submit, hover enter/leave, scroll-position facts, and
  scroll viewport-height facts.
- **Controlled text input.** The MoonBit model is authoritative; host editors
  keep IME/composition local until committed text crosses the event boundary.
- **Agent-native inspection.** Development shells expose a loopback newline-JSON
  bridge for `ui_tree`, `ui_diff`, `layout`, `native_layout`, screenshots,
  structured settle checks, performance counters, and test-id-first actions.
- **Thin hosts, honest capabilities.** Host-specific behavior is explicit in
  `docs/capability-matrix-v0.md` instead of being hidden behind lowest-common
  denominator abstractions.
- **Evidence-driven performance.** Large fixed-pitch lists can use pure
  MoonBit virtualization primitives that materialize only the visible keyed
  window; viewport-height readback lets real fill-height scroll containers
  drive that window, and canvas rendering also culls clipped commands.

## Demos

<p>
  <img src="docs/screenshots/snake-web.png" width="260" alt="snake on web">
  <img src="docs/screenshots/todo-macos.png" width="260" alt="todo on macOS">
  <img src="docs/screenshots/snake-ios.png" width="120" alt="snake on iOS">
  <img src="docs/screenshots/reminder-macos.png" width="360" alt="macOS Reminders mock in dengui">
</p>

| demo | shows off |
|---|---|
| `snake` | keyboard control, tick-driven game loop, overlay panels |
| `todo` | controlled text input, filtering, keyed interactive lists |
| `chat` | scrollable message flow, bottom anchoring, composer row |
| `reminder` | split view, semantic metadata, cards, flags, completion |
| `music` | transport controls, vector shapes, host-owned audio service |
| `virtualprobe` | validation fixture for fill-height virtualization, hover, scroll, and viewport readback |

Each demo has a platform-independent MoonBit package plus small host entry
packages. Shared logic is validated by native MoonBit tests.

## Quick start

Install the [MoonBit toolchain](https://www.moonbitlang.com/download/).
Apple shells additionally require Xcode/macOS; Android Compose requires the
Android SDK/NDK.

### Validate the core

```sh
moon check --target native --deny-warn
moon test --target native --deny-warn
moon test --target js --deny-warn
```

### Web

```sh
./scripts/build-web.sh
npx serve dist/snake
```

### macOS

```sh
./hosts/macos/build.sh snake
./dist/mac/snake

./hosts/macos/build-semantic.sh todo
./dist/mac/todo-semantic
```

### iOS

```sh
./hosts/ios/build.sh snake          # canvas
./hosts/ios/build.sh todo semantic  # semantic
```

Then install `dist/ios/<demo>/dengui-demo.app` or the semantic app bundle in a
booted simulator with `xcrun simctl`.

### Android Compose

```sh
./hosts/android-compose/build.sh todo build
./hosts/android-compose/build.sh todo install
```

The Compose backend is the default Android host. `hosts/android` is a legacy
WebView/canvas fallback kept for reference.

## Agent-native debugging

Set `DENGUI_DEBUG_PORT` in a development shell and drive the loopback bridge.
The preferred interface is semantic identity (`test_id`) rather than screen
coordinates. Smoke coverage is itself written in MoonBit:

```sh
moon run -q --target native scripts/cmd/agent_smoke mac-semantic todo
moon run -q --target native scripts/cmd/agent_smoke android-compose reminder

# real-input probes, when the emulator/browser dependencies are running
moon run -q --target native scripts/cmd/android_real_input
moon run -q --target native scripts/cmd/web_real_input

# persistent semantic-intent trace fixture validation
moon run -q --target native scripts/cmd/trace_tool check \
  --file fixtures/traces/virtualprobe-viewport-scroll.trace.json

# Android scroll frequency/frame-health measurement probe
moon run -q --target native scripts/cmd/scroll_probe --swipes 2
```

Automation entrypoints are ordinary executable MoonBit packages under
`scripts/cmd/`; shared socket/process/JSON helpers live in `scripts/lib/`.
The socket is loopback-only, off by default, and not a production feature.

## Writing an app

A dengui app centers on three pure MoonBit pieces:

1. a model type,
2. an update function handling typed messages,
3. a view function returning the widget tree.

Host entries compose that core with a canvas `ShellApp` or register the same
view/update pair as a semantic app. See `demos/todo/` for the smallest
product-shaped example and `demos/snake/` for a custom canvas-style app.

## Repository layout

```text
core/       widget tree, layout, reconciliation, canvas pipeline, protocol, events
shell/      ShellApp glue, semantic shell, debug bridge, settle/paint observability
webcanvas/  web canvas MoonBit package and JavaScript display-list interpreter
webdom/     web DOM MoonBit package and JavaScript semantic mirror
hosts/      macOS, iOS, Android Compose, shared Apple code, legacy Android WebView
demos/      snake, todo, chat, reminder, music, virtualprobe
scripts/    build scripts plus MoonBit automation packages in cmd/ and lib/
docs/       protocol, layout, agent bridge, capability, roadmap, and goal documents
```

## Documentation map

- `docs/protocol-v0.1.md` — semantic node/op/event contract
- `docs/layout-contract-v0.md` — layout ownership and geometry truth
- `docs/agent-native-v0.md` — debug socket commands and ordering semantics
- `docs/capability-matrix-v0.md` — conservative per-host capability truth table
- `docs/interaction-protocol-plan.md` — hover/drag/pinch design and status
- `docs/goals.md` — product goals, evidence-driven backlog, deliberate deferrals
- `docs/agent-native-roadmap.md` — milestone tracker and validation snapshot

## Status

Implemented reference backends include web canvas, web DOM, macOS canvas and
semantic, iOS canvas and semantic, and Android Compose semantic. Typed hover,
scroll-position readback, and viewport-height readback are implemented in the
core protocol and local backends. Apple compile plus real macOS pointer/wheel
and iOS touch-drag validation passed earlier; Android native-swipe and web
browser pointer/wheel validation now pass on `virtualprobe`; macOS/iOS semantic
viewport builds compile and report first-layout host geometry. Drag/pinch,
product-grade canvas accessibility, cross-host AX inspection, variable-height virtualization,
and speculative scheduler/encoding rewrites are deliberate deferred items
documented in `docs/goals.md`.

This framework was extracted from a production codebase. It is young; expect
sharp edges, and please report them.

## License

MIT
