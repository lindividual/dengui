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
          │    @MainActor DengCore<VM> + EffectRuntime + SubscriptionRuntime
          │    SQLiteStore + DebugServer + DenguiCore.xcframework
          │
          └─ Web (hosts/web/)
               deng-core.js + semantic HTML/CSS views
```

## Quick start

### Validate pure MoonBit core, bridge & apps

```sh
moon check --target native --deny-warn
moon test --target native --deny-warn
moon check --target js --deny-warn
moon test --target js --deny-warn
```

### macOS SwiftUI Todo app

```sh
./hosts/macos/build.sh
./dist/mac/todo
```

Drive it via the loopback agent debug bridge:

```sh
moon run -q --target native scripts/cmd/agent_smoke
```

### iOS XCFramework & Simulator Todo app

```sh
./hosts/ios/build-xcframework.sh --entry demos/todo/app --output dist/ios
./hosts/ios/build-sim.sh
xcrun simctl install booted dist/ios/todo.app
```

### Web Todo app

```sh
./hosts/web/build.sh
npx serve dist/web/todo
```

In browser DevTools, inspect or drive the running app with `window.__denguiDebug({ cmd: 'view_model' })`.

## Repository layout

```text
core/                 pure TEA runtime, Environment, Effects, Subscriptions, Slices, debug/replay
bridge/               target-independent 6-function process registry
demos/todo/           reference Todo app (persistence, timed toasts, responsive Environment)
  └─ app/             single shared foreign_library entry for Native, iOS XCFramework, and Web JS
demos/chat_realtime/  Madolumo-pattern reference core (Auth + SQLite + WebSocket/Network subs + slices)
hosts/apple/          reusable Swift ABI header, SQLiteStore, SubscriptionRuntime, EffectRuntime, DengCore<VM>, DebugServer, Capture
hosts/macos/          idiomatic macOS SwiftUI Todo app + build.sh
hosts/ios/            DenguiCore.xcframework builder, iOS SwiftUI Todo app + build-sim.sh
hosts/web/            event-driven deng-core.js runtime + semantic Web Todo UI + build.sh
scripts/              MoonBit automation & coverage tooling (agent_smoke, coverage_gate)
docs/                 architecture-v2.md, agent-native-v2.md, roadmap-v1.md
```

## License

MIT
