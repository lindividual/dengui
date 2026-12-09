# dengui

A cross-platform application core framework in **MoonBit** with idiomatic native UI shells.

MoonBit owns your **Model**, **Update**, **Outbound Effects**, **Declarative Subscriptions**, **Environment**, **ViewModel / Slices**, and **Agent-Native Debug/Replay**; each platform renders idiomatic native UI (`SwiftUI`, `Jetpack Compose`, `Web DOM`) bound directly to that `ViewModel`.

```text
App Core (pure MoonBit: core/ + demos/)
  init / update(event, model) -> (model, effects)
  subscriptions(model, env) -> Array[Sub[Event]]
  view_model(model, env) -> Json · view_slices(model, env) -> Map[String, Json]
          │
          ▼  6-symbol ABI (bridge/ + foreign_library entry)
          │  deng_setup · deng_snapshot · deng_dispatch
          │  deng_resolve · deng_set_env · deng_debug
          │
          ├─ macOS & iOS SwiftUI (hosts/apple/, hosts/macos/, hosts/ios/)
          │    @MainActor DengCore<VM> + SliceBox + EffectRuntime + SubscriptionRuntime
          │    SQLiteStore (batch/migrate) + HostPlugins + DenguiCore.xcframework
          │
          ├─ Android Jetpack Compose (hosts/android/)
          │    Thread-safe JNI bridge + DengCore + StateFlow + dengui-android.aar
          │
          └─ Web (hosts/web/)
               event-driven deng-core.js + subscribeSlice + semantic HTML/CSS views
```

## Quick start

### Validate pure MoonBit core, realtime, testing, codegen & benchmarks

```sh
moon check --target native --deny-warn
moon test --target native --deny-warn
moon check --target js --deny-warn
moon test --target js --deny-warn
moon bench --target native --release core
./scripts/verify_ffi_asan.sh
```

### Unified CLI & Schema Codegen

```sh
moon run --target native scripts/cmd/dengui -- codegen demos/chat_realtime/schema.json \
  --swift /tmp/Chat.swift --ts /tmp/chat.ts --mbt /tmp/chat.mbt --kotlin /tmp/Chat.kt
```

### macOS SwiftUI Todo app

```sh
./hosts/macos/build.sh
moon run -q --target native scripts/cmd/agent_smoke
```

### iOS XCFramework & Simulator Todo / Madolumo Chat apps

```sh
./hosts/ios/build-sim.sh
./hosts/ios/build-chat-sim.sh
xcrun simctl install booted dist/ios-chat/chat.app
```

### Android Jetpack Compose + AAR

```sh
./hosts/android/build.sh --abi arm64-v8a build
adb forward tcp:19229 tcp:9229
moon run -q --target native scripts/cmd/agent_smoke -- --connect --port 19229
```

### Web Todo & Madolumo Chat apps

```sh
./hosts/web/build.sh
./hosts/web/build.sh demos/chat_realtime/app
npx serve dist/web/chat
```

## Repository layout

```text
core/                 pure TEA runtime, Environment, Effects, keyed cancellation, Slices, debug/replay
bridge/               target-independent 6-function process registry
realtime/             reusable pure WebSocket/heartbeat/backoff state machine
testing/              virtual-clock TestApp harness & assertions
codegen/              Schema -> Swift 6 / Kotlin / TypeScript / MoonBit bindings generator
demos/todo/           reference Todo app (persistence, debounced toasts, responsive Environment)
  └─ app/             single shared foreign_library entry for Native, iOS XCFramework, Android JNI, Web JS
demos/chat_realtime/  Madolumo Chat vertical slice (Auth + SQLite migrations + Realtime + HostPlugins + slices)
hosts/apple/          SwiftPM DenguiApple package (DengCore, SliceBox, SQLiteStore, HostPlugins, DebugServer)
hosts/macos/          idiomatic macOS SwiftUI Todo app + build.sh
hosts/ios/            DenguiCore.xcframework builder, iOS SwiftUI Todo & Madolumo Chat apps
hosts/android/        thread-safe JNI bridge, :dengui-android AAR, Material 3 Compose Todo app + build.sh
hosts/web/            event-driven deng-core.js runtime + Web Todo & Chat UIs + build.sh
scripts/              MoonBit automation & audits (dengui CLI, agent_smoke, coverage_gate, verify_ffi_asan.sh)
docs/                 architecture-v2.md, agent-native-v2.md, roadmap-v1.md, api-freeze-v0.8.md, benchmarks-v0.8.md
```

## License

MIT
