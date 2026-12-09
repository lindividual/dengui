<div align="center">
  <img src="./docs/assets/dengui-logo.png" width="420" alt="dengui logo" />
  <p><strong>v0.8 RC</strong> — A cross-platform application core framework in <strong>MoonBit</strong> paired with thin, idiomatic native UI shells.</p>
</div>

MoonBit owns your **Model**, **Update**, **Correlated Effects**, **Declarative Subscriptions**, **Environment**, **ViewModel / Slices**, and **Agent-Native Debug & Replay**; each platform renders idiomatic native UI (`SwiftUI`, `Jetpack Compose`, `Web DOM`) bound directly to that `ViewModel`.

![Dengui Architecture](./docs/assets/hero-architecture.png)

```text
App Core (pure MoonBit: core/ + demos/)
  init / update(event, model) -> (model, effects)
  subscriptions(model, env) -> Array[Sub[Event]]
  view_model(model, env) -> Json · view_slices(model, env) -> Map[String, Json]
          │
          ▼  Frozen 6-symbol ABI (bridge/ + foreign_library entry)
          │  deng_setup · deng_snapshot · deng_dispatch
          │  deng_resolve · deng_set_env · deng_debug
          │
          ├─ macOS & iOS SwiftUI (hosts/apple/, hosts/macos/, hosts/ios/)
          │    @MainActor DengCore<VM> + SliceBox + EffectRuntime + SubscriptionRuntime
          │    SQLiteStore (batch/migrate) + HostPlugins + DenguiCore.xcframework
          │
          ├─ Android Jetpack Compose (hosts/android/)
          │    Mutex-serialized UTF-16 JNI bridge + DengCore + StateFlow + dengui-android.aar
          │
          └─ Web (hosts/web/)
               event-driven deng-core.js + subscribeSlice + semantic HTML/CSS views
```

## Framework Guarantees (Safety by Construction)

- **Keyed cancellation & coupled deadlines (`dengui/core`)**:
  - `Effect::with_key(key)` automatically cancels any prior in-flight request sharing the same key.
  - `Effect::with_timeout(ms, on_timeout)` links a `timer.after` to the request: resolving the request auto-cancels its timer, firing the timer auto-cancels the parent request so `Core.is_settled()` stays accurate, and `effect_cancel_key` cancels both together.
- **Sequential effect pipelines (`dengui/core`)**:
  - `Effect::then_effect(next)` and `effect_sequence(effects, stop_on_error~)` enforce strict ordering (for example `db.migrate` -> `db.query`) without intermediate model flags or concurrent-execution races.
- **Sequence-correlated realtime state machine (`dengui/realtime`)**:
  - Clamps `heartbeat_ms` strictly above `liveness_timeout_ms`, tags heartbeats with monotonic sequence numbers (`PongReceivedSeq`, `LivenessTimeoutSeq`), and ignores stale ticks/timeouts across reconnects and background/offline pauses.
- **Built-in virtual-clock safety audits (`dengui/testing`)**:
  - `TestApp::assert_settled()` fails automatically if concurrent `db.migrate` + `db.query`/`db.exec`/`db.batch` violations occur or any effects/timers remain pending.
  - `assert_timeout_settles(ms)` verifies deadline cleanup, and `start_trace()` / `assert_replay_verified()` verify checkpointed `trace_replay` (including `rev_after` checks and stale-effect detection).
- **Full-type schema codegen & drift check (`dengui/codegen`, `dengui` CLI)**:
  - Generates `Swift 6`, `Kotlin`, `TypeScript`, and `MoonBit` bindings recursively across primitives, enums, structs, `optional<...>`, `array<...>`, nested arrays, and optional arrays.
  - `dengui codegen ... --check` fails CI on any schema-to-bindings drift; `codegen/kitchen_sink_schema.json` exercises every supported type combination.
- **Design token compiler & WCAG contrast audit (`dengui/tokens`, `dengui tokens`)**:
  - Compiles a single `tokens.json` spec into CSS `light-dark()` custom properties, SwiftUI `Sendable` tokens (`Color(uiColor:)` + Dynamic Type), Compose `MaterialTheme` / `CompositionLocal` palettes, TypeScript helpers, and pure MoonBit semantic role enums (no raw hexes or pixel sizes in core).
  - Audits declared foreground/background pairs against WCAG 2.1 contrast thresholds across light and dark modes (including alpha compositing) and enforces zero drift via `dengui tokens ... --check`.
- **Cross-host & FFI conformance**:
  - Apple SwiftPM `swift test` (`HostConformanceTests`) verifies real RFC 6455 HTTP `101` WebSocket `open` timing, connection-refused `error` behavior, and `SQLiteStore` migrations.
  - Web `hosts/web/conformance.test.mjs` verifies thrown/rejected effect handler recovery, `AbortSignal` cancellation, and `trace_replay`.
  - `scripts/verify_ffi_asan.sh` runs 17,500 single-threaded + 6,000 4-thread mutex-serialized UTF-16 FFI calls under AddressSanitizer.
  - Release Apple builds strip `DebugServer` at compile time (`DENGUI_RELEASE=1`, verified by `strings` in CI); Android binds `DebugServer` strictly under `BuildConfig.DEBUG` on `127.0.0.1`.

## Quick Start

### 1. Validate MoonBit core, tests, coverage & ASan FFI

```sh
moon check --target native --deny-warn
moon test --target native --enable-coverage --deny-warn
moon check --target js --deny-warn
moon test --target js --deny-warn
moon bench --target native --release core
./scripts/verify_ffi_asan.sh
```

### 2. Unified `dengui` CLI & Schema Codegen

```sh
# Generate Swift 6, TypeScript, MoonBit, and Kotlin bindings
moon run --target native scripts/cmd/dengui -- codegen demos/chat_realtime/schema.json \
  --swift /tmp/Chat.swift --ts /tmp/chat.ts --mbt /tmp/chat.mbt --kotlin /tmp/Chat.kt

# Verify checked-in Madolumo Register bindings and design tokens have zero drift
moon run --target native scripts/cmd/dengui -- codegen demos/madolumo_register/schema.json \
  --swift hosts/ios/madolumo_register/Generated/MadolumoRegisterGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoRegisterGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated --check
moon run --target native scripts/cmd/dengui -- tokens demos/madolumo_register/tokens.json \
  --swift hosts/ios/madolumo_register/Generated/MadolumoTokensGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoTokensGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated --check

# Scaffold a new app
moon run --target native scripts/cmd/dengui -- new demos/my_app --name MyApp
```

### 3. Apple (macOS SwiftUI, iOS Simulator & SwiftPM Conformance)

```sh
# Apple SwiftPM build + host conformance tests
(cd hosts/apple && swift build && swift test)

# macOS SwiftUI Todo app + loopback debug smoke
./hosts/macos/build.sh
moon run -q --target native scripts/cmd/agent_smoke

# Production macOS release build (strips DebugServer)
DENGUI_RELEASE=1 ./hosts/macos/build.sh

# iOS Simulator apps (Todo, Madolumo Chat, Madolumo Register)
./hosts/ios/build-sim.sh
./hosts/ios/build-chat-sim.sh
./hosts/ios/build-madolumo-register-sim.sh
xcrun simctl install booted dist/ios-chat/chat.app
```

### 4. Android (Jetpack Compose + `:dengui-android` AAR)

```sh
# Todo APK + :dengui-android AAR
./hosts/android/build.sh --abi arm64-v8a build
adb forward tcp:19229 tcp:9229
moon run -q --target native scripts/cmd/agent_smoke -- --connect --port 19229

# Madolumo Register APK
./hosts/android/build-madolumo-register.sh --abi arm64-v8a build
```

### 5. Web (ESM Runtime + Conformance Suite)

```sh
./hosts/web/build.sh demos/todo/app
./hosts/web/build.sh demos/chat_realtime/app
node hosts/web/conformance.test.mjs ./dist/web/todo/bundle.js
npx serve dist/web/chat
```

## Reference Demos

![Dengui Cross-Platform Native Shells](./docs/assets/multiplatform-showcase.png)

- **`demos/todo/`**: Reference Todo app (local persistence, debounced toasts, responsive `Environment`, atomic batches).
- **`demos/chat_realtime/`**: Madolumo Chat vertical slice (Auth + chained `db.migrate` -> `db.query` + `dengui/realtime` + `HostPlugins` + named slices).
- **`demos/madolumo_register/`**: Full iOS/Android registration & companion creation flow (locale-aware domain chips, OTP auto-submit, `Effect::with_timeout` 15s deadlines, 2.2s generation floor, rerolls).

## Repository Layout

```text
core/                 pure TEA runtime, Environment, Effects (with_timeout, then_effect), Slices, debug/replay
bridge/               target-independent 6-function process registry
realtime/             reusable pure WebSocket / sequence-correlated heartbeat / backoff state machine
testing/              virtual-clock TestApp harness with safety violation & replay assertions
codegen/              Schema -> Swift 6 / Kotlin / TypeScript / MoonBit bindings generator + kitchen_sink_schema.json
tokens/               Design token compiler & WCAG contrast auditor -> CSS / SwiftUI / Compose / TS / MoonBit
demos/
  ├─ todo/            Todo reference core + shared foreign_library app/
  ├─ chat_realtime/   Madolumo Chat core + shared foreign_library app/
  └─ madolumo_register/ Madolumo Register core + shared foreign_library app/
hosts/
  ├─ apple/           SwiftPM DenguiApple package + Tests/DenguiAppleTests conformance suite
  ├─ macos/           macOS SwiftUI Todo shell + build.sh
  ├─ ios/             DenguiCore.xcframework builder + Todo, Chat, and Madolumo Register apps
  ├─ android/         Mutex-serialized JNI bridge, :dengui-android AAR, Compose Todo & Madolumo Register apps
  └─ web/             event-driven deng-core.js runtime, conformance.test.mjs, Web Todo & Chat UIs
scripts/              dengui CLI, agent_smoke, coverage_gate, verify_ffi_asan.sh
docs/                 architecture, API freeze, agent-native debug, benchmarks, and roadmap
```

## Documentation

- [Architecture v2](./docs/architecture-v2.md)
- [v0.8 (RC) API & ABI Freeze Specification](./docs/api-freeze-v0.8.md)
- [Agent-Native Debug & Replay Protocol](./docs/agent-native-v2.md)
- [v0.8 (RC) Scale Benchmarks & FFI ASan Audit](./docs/benchmarks-v0.8.md)
- [Design Tokens & Multi-Platform Theming](./docs/design-tokens.md)
- [Roadmap to 1.0](./docs/roadmap-v1.md)

## License

MIT
