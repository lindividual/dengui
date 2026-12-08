# Dengui v2 Architecture

Dengui v2 separates **application logic** (written once in pure MoonBit) from **native UI presentation** (written directly in SwiftUI, Jetpack Compose, or Web DOM).

Instead of reconciling a cross-platform widget tree into host mirrors, the MoonBit core owns `Model`, `update`, outbound `Effect`s, `Environment`, and `view_model`. Platform shells bind idiomatic native views directly to the resulting `ViewModel` and execute host side effects.

```text
App Core (pure MoonBit: core/ + demos/todo/)
  init / update(event, model) -> (model, effects)
  view_model(model, env) -> Json
          │
          ▼  6-symbol ABI (bridge/ + demos/todo/app/)
          │  deng_setup / deng_snapshot / deng_dispatch /
          │  deng_resolve / deng_set_env / deng_debug
          │
          ├─ macOS SwiftUI (hosts/apple/ + hosts/macos/)
          │    @MainActor DengCore<VM> + EffectRuntime + DebugServer
          │
          └─ Web (hosts/web/)
               deng-core.js + semantic HTML/CSS views
```

## Core / Shell Boundary

- **MoonBit Core owns:**
  - Application `Model` and pure state transitions (`UpdateResult[Model, Event]`)
  - Typed `Environment` normalization (`viewport_width`, `color_scheme`, `safe_area_*`, `is_compact()`, etc.)
  - Derived `ViewModel` JSON projection and monotonic `rev` / `changed` tracking
  - Correlated outbound `Effect` IDs and `pending_effects` settle tracking
  - Target-independent agent debugging, structural diffs, and deterministic trace replay
- **Platform Shells own:**
  - Native controls, navigation, accessibility, IME composition, dark mode, animations, and 120Hz layout
  - Async execution of host effects (`storage.*`, `timer.after`, `clipboard.write`, `http.request`, or custom app handlers)
  - Delivering `deng_resolve(effect_id, result_json)` back into the core when `expects_result` is true

## Minimal 6-Symbol ABI

Every function uses only `Unit`, `Int32`, and `String` across both Native C-ABI (`hosts/apple/bridge.h`) and JS ESM (`hosts/web/deng-core.js`):

| Symbol | Purpose |
|---|---|
| `deng_setup()` | Initialize and register the application once (idempotent) |
| `deng_snapshot()` | Return initial `StepResult` JSON and emit `init()` startup effects once |
| `deng_dispatch(event_json)` | Decode event JSON, run `update`, recompute `view_model`, return `StepResult` JSON |
| `deng_resolve(effect_id, result_json)` | Complete a pending effect and apply any follow-up event/effects |
| `deng_set_env(env_json)` | Push platform environment facts and recompute `view_model` if changed |
| `deng_debug(command_json)` | Run one agent debug command and return JSON response |

### `StepResult` Wire Shape

```json
{
  "version": 2,
  "rev": 2,
  "changed": true,
  "view_model": { "...": "..." },
  "effects": [
    {
      "id": 2,
      "kind": "storage.set",
      "payload": { "key": "dengui.todo.items", "value": "[...]" },
      "expects_result": true
    }
  ],
  "pending_effects": 1
}
```

## Standard Effects

Built-in constructors in `core/effect.mbt`:

- `effect_storage_get(key, on_result)` -> `storage.get`
- `effect_storage_set(key, value, on_result~)` -> `storage.set`
- `effect_storage_remove(key, on_result~)` -> `storage.remove`
- `effect_timer_after(ms, on_result)` -> `timer.after`
- `effect_clipboard_write(text, on_result~)` -> `clipboard.write`
- `effect_http(method, url, headers~, body~, on_result)` -> `http.request`
- `effect(kind, payload, on_result~)` -> arbitrary app-defined effect handled by `EffectRuntime.register(...)` / `createDengCore(..., { effects })`

## Adding iOS or Android Compose Shells

Both Apple and Android can reuse `demos/<app>/app/entry.mbt` as-is:

- **iOS**: Reuse `hosts/apple/bridge.h`, `EffectRuntime.swift`, `DengCore.swift`, and `DebugServer.swift` inside an iOS SwiftUI `App` target, forwarding `UIWindow`/`GeometryReader` safe-area and keyboard insets via `core.setEnvironment(...)`.
- **Android Compose**: Write a thin `DengCore.kt` JNI wrapper calling the same 6 `deng_*` C exports, bind `ViewModel` state to Compose Material 3 composables, and handle `storage.*` via `SharedPreferences` + `timer.after` via Kotlin coroutines.
