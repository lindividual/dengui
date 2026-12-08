# dengui

A cross-platform application core framework in **MoonBit** with idiomatic native UI shells.

MoonBit owns your **Model**, **Update**, **Outbound Effects**, **Environment**, **ViewModel**, and **Agent-Native Debug/Replay**; each platform renders idiomatic native UI (`SwiftUI`, `Jetpack Compose`, `Web DOM`) bound directly to that `ViewModel`.

```text
App Core (pure MoonBit: core/ + demos/todo/)
  init / update(event, model) -> (model, effects)
  view_model(model, env) -> Json
          │
          ▼  6-symbol ABI (bridge/ + demos/todo/app/)
          │  deng_setup · deng_snapshot · deng_dispatch
          │  deng_resolve · deng_set_env · deng_debug
          │
          ├─ macOS SwiftUI (hosts/apple/ + hosts/macos/)
          │    @MainActor DengCore<VM> + EffectRuntime + DebugServer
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

### Web Todo app

```sh
./hosts/web/build.sh
npx serve dist/web/todo
```

In browser DevTools, inspect or drive the running app with `window.__denguiDebug({ cmd: 'view_model' })`.

## Repository layout

```text
core/         pure TEA runtime, typed Environment, Effects, debug/trace/replay engine
bridge/       target-independent 6-function process registry
demos/todo/   reference Todo app (persistence, timed toasts, responsive Environment)
  └─ app/     single shared foreign_library entry for both Native and JS
hosts/apple/  reusable Swift ABI header, EffectRuntime, DengCore<VM>, DebugServer
hosts/macos/  idiomatic SwiftUI Todo app + build.sh
hosts/web/    event-driven deng-core.js runtime + semantic Web Todo UI + build.sh
scripts/      MoonBit automation & coverage tooling (agent_smoke, coverage_gate)
docs/         architecture-v2.md, agent-native-v2.md
```

## License

MIT
