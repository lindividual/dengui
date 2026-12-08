# dengui

A cross-platform UI framework whose core and application logic are written in
**MoonBit**. Platform hosts are thin adapters for windows, surfaces, native
controls, input, IME, accessibility, and OS services.

Dengui's product architecture is **semantic-first**:

- **semantic**: MoonBit reconciles a widget tree into ops; the host mirrors
  those ops as native/browser controls (SwiftUI/UIKit, Jetpack Compose, DOM).
  This is the product-grade backend shape.
- **raster leaf**: custom high-frequency visuals live inside bounded leaf
  nodes of the same semantic tree. MoonBit owns their typed paint commands;
  the host only paints those leaf rectangles.
- **legacy whole-canvas**: the original full-app canvas backend remains as a
  reference/stress renderer, but it is no longer the direction for product UI.

```text
app core (pure MoonBit)
  model → update → semantic view tree
         │
         ▼
dengui core (pure MoonBit)
  layout · reconciliation · events · scroll/hover state · automation projection
         │
         ├─ semantic ops ─────────▶ SwiftUI / Compose / DOM mirrors
         │
         └─ raster leaf payloads ─▶ bounded custom paint inside semantic nodes

legacy reference path:
  the same tree ──▶ whole-canvas display list ─▶ canvas painters
```

The MoonBit-native direction is deliberate: portable policy and semantics
should be implemented in shared MoonBit, tested with `moon test --target native`,
and not duplicated across Swift/Kotlin/JavaScript shells.

## Core ideas

- **One app model, native controls plus custom paint.** Demos share the same
  model/update/view tree across semantic hosts, while custom visuals are
  bounded raster leaves rather than a second application runtime.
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
| `snake` | keyboard control, tick-driven game loop, overlay panels, embedded raster board |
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

Downstream applications should use the reusable packaging entrypoint rather
than copying the demo script internals: `hosts/ios/build-app.sh` (contract and
nested-workspace setup in `hosts/ios/README.md`, minimal invocation in
`examples/ios-minimal/build.sh`).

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

# self-contained product music web DOM browser validation; see
# docs/music-web-validation.md for evidence and artifacts
moon run -q --target native scripts/cmd/music_web_validate

# Apple semantic raster/viewport validation:
./hosts/macos/build-semantic.sh snake
./hosts/macos/build-semantic.sh virtualprobe
./hosts/ios/build.sh snake semantic
./hosts/ios/build.sh virtualprobe semantic
./hosts/ios/build-applegeometry.sh
moon run -q --target native scripts/cmd/host_validate
# Uses the one booted iOS simulator (or DENGUI_SIM=<udid>) and preserves
# screenshots plus a machine evidence summary in dist/host-validation/.

# persistent semantic-intent trace fixture validation: format check, then
# in-process semantic replay against the fixture's app (no host required)
moon run -q --target native scripts/cmd/trace_tool check \
  --file fixtures/traces/virtualprobe-viewport-scroll.trace.json
moon run -q --target native scripts/cmd/trace_tool replay-headless \
  --file fixtures/traces/virtualprobe-viewport-scroll.trace.json

# Android scroll frequency/frame-health measurement probe
moon run -q --target native scripts/cmd/scroll_probe --swipes 2
```

## Coverage

CI generates native line coverage (coveralls JSON, Cobertura XML, HTML) and
uploads it as the `native-coverage` artifact. `scripts/cmd/coverage_gate`
enforces conservative per-package line-rate floors (`core >= 0.80`,
`shell >= 0.65`); they guard against large regressions, not a coverage target.

```sh
mkdir -p _build/coverage
moon coverage analyze -- -f coveralls -o _build/coverage/coveralls.json
moon run -q --target native scripts/cmd/coverage_gate -- \
  --report _build/coverage/coveralls.json --gate core=0.80 --gate shell=0.65
```

Automation entrypoints are ordinary executable MoonBit packages under
`scripts/cmd/`; shared socket/process/JSON helpers live in `scripts/lib/`.
The socket is loopback-only, off by default, and not a production feature.

## Writing an app

A dengui app centers on three pure MoonBit pieces:

1. a model type,
2. an update function handling typed messages,
3. a view function returning the widget tree.

Host entries compose that core with a semantic app registration. Legacy canvas
`ShellApp` entries remain for the reference renderer. See `demos/todo/` for
the smallest product-shaped example and `demos/snake/` for an embedded raster
leaf inside an otherwise semantic app.
Asynchronous platform/service results enter through the production host-event
channel documented in `docs/host-events-v0.md`, not through the debug socket.

## Repository layout

```text
core/       widget tree, layout, reconciliation, raster/canvas pipeline, protocol, events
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
- `docs/semantic-contract-v0.2.md` — Tree/Fact/Effect boundary, prop precedence, layout fallback rules
- `docs/layout-contract-v0.md` — layout ownership and geometry truth
- `docs/layout-issues-v0.2-audit.md` — issue #12/#24 capability audit and remaining layout gaps
- `docs/agent-native-v0.md` — debug socket commands and ordering semantics
- `docs/host-events-v0.md` — production host-to-application asynchronous event contract
- `docs/capability-matrix-v0.md` — conservative per-host capability truth table
- `docs/interaction-protocol-plan.md` — hover/drag/pinch design and status
- `docs/goals.md` — product goals, evidence-driven backlog, deliberate deferrals
- `docs/agent-native-roadmap.md` — milestone tracker and validation snapshot
- `docs/v0.2-plan.md` — next-release scope, hardening priorities, and release gate

## Status

Implemented backends include web DOM, macOS/iOS semantic, and Android Compose
semantic; whole-canvas web/macOS/iOS renderers remain as legacy/reference
backends. Typed hover, scroll-position readback, and viewport-height readback
are implemented in the core protocol and local backends. Apple compile plus real
macOS pointer/wheel and iOS touch-drag validation passed earlier; Android
native-swipe and web browser pointer/wheel validation now pass on
`virtualprobe`; macOS/iOS semantic viewport builds compile and report
first-layout host geometry. Drag/pinch, product-grade canvas accessibility,
cross-host AX inspection, variable-height virtualization, and speculative
scheduler/encoding rewrites are deliberate deferred items documented in
`docs/goals.md`.

This framework was extracted from a production codebase. It is young; expect
sharp edges, and please report them.

## License

MIT
