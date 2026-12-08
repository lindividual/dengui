# Dengui v2 Architecture

Dengui v2 separates **application logic** (written once in pure MoonBit) from **native UI presentation** (written directly in SwiftUI, Jetpack Compose, or Web DOM).

Instead of reconciling a cross-platform widget tree into host mirrors, the MoonBit core owns `Model`, `update`, outbound `Effect`s, declarative `Sub`s (subscriptions), `Environment`, `view_model`, and `view_slices`. Platform shells bind idiomatic native views directly to the resulting `ViewModel` and execute host side effects & streams.

```text
App Core (pure MoonBit: core/ + app packages)
  init / update(event, model) -> (model, effects)
  subscriptions(model, env) -> Array[Sub[Event]]
  view_model(model, env) -> Json · view_slices(model, env) -> Map[String, Json]
          │
          ▼  6-symbol ABI (bridge/ + app foreign_library entry)
          │  deng_setup · deng_snapshot · deng_dispatch
          │  deng_resolve · deng_set_env · deng_debug
          │
          ├─ Apple (macOS + iOS SwiftUI: hosts/apple/, hosts/macos/, hosts/ios/)
          │    @MainActor DengCore<VM> + EffectRuntime + SubscriptionRuntime
          │    SQLiteStore + DebugServer + DenguiCore.xcframework
          │
          └─ Web (hosts/web/)
               deng-core.js (localStorage, fetch, WebSocket, network, timers)
```

## Core / Shell Boundary

- **MoonBit Core owns:**
  - Application `Model`, pure transitions (`UpdateResult[Model, Event]`), and sub-feature composition (`Effect::map`, `Sub::map`, `UpdateResult::map`)
  - Typed `Environment` normalization (`viewport_width`, `color_scheme`, `safe_area_*`, `keyboard_*`, `lifecycle`, `is_compact()`)
  - Derived `ViewModel` JSON projection, named `view_slices` (`changed_slices`), and monotonic `rev` / `changed` tracking
  - Correlated outbound `Effect` IDs (`pending_effects` settle tracking) and declarative `Sub` reconciliation (`sub_ops`: `start` / `stop`)
  - Target-independent agent debugging, structural diffs, and deterministic trace replay
- **Platform Shells own:**
  - Native controls, navigation (`NavigationStack`, sheets, `fullScreenCover`), Liquid Glass / Material 3, accessibility, IME, dark mode, animations
  - Async execution of one-shot effects (`storage.*`, `db.exec/query`, `http.request`, `ws.send`, `timer.after`, `clipboard.write`, `haptic.impact`) and streaming subscriptions (`ws`, `interval`, `network`)
  - Delivering `deng_resolve(id, result_json)` back into the core (stale or stopped IDs are safely ignored)

## Minimal 6-Symbol ABI

Every function uses only `Unit`, `Int32`, and `String` across Native C-ABI (`hosts/apple/bridge.h`), `DenguiCore.xcframework`, and JS ESM (`hosts/web/deng-core.js`):

| Symbol | Purpose |
|---|---|
| `deng_setup()` | Initialize and register the application once (idempotent) |
| `deng_snapshot()` | Return initial `StepResult` JSON, startup `effects`, and initial `sub_ops` once |
| `deng_dispatch(event_json)` | Decode event JSON, run `update`, reconcile `sub_ops`, recompute `view_model` & `changed_slices` |
| `deng_resolve(id, result_json)` | Complete a pending one-shot effect OR deliver a stream payload to an active subscription |
| `deng_set_env(env_json)` | Push platform environment facts, reconcile `sub_ops`, recompute `view_model` & `changed_slices` |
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
      "kind": "db.query",
      "payload": { "sql": "SELECT ...", "params": [] },
      "expects_result": true
    }
  ],
  "pending_effects": 1,
  "sub_ops": [
    { "op": "start", "id": 3, "key": "ws:main", "kind": "ws", "payload": { "url": "wss://..." } }
  ],
  "active_subscriptions": 1,
  "changed_slices": ["session"]
}
```

## Standard Effects & Subscriptions

- **One-shot Effects (`core/effect.mbt`)**:
  - `effect_storage_get` / `effect_storage_set` / `effect_storage_remove` (`storage.*`)
  - `effect_db_query` / `effect_db_exec` (`db.query` / `db.exec` -> backed by `SQLiteStore.swift` on Apple)
  - `effect_http` (`http.request`)
  - `effect_ws_send` (`ws.send`)
  - `effect_timer_after` (`timer.after`)
  - `effect_clipboard_write` (`clipboard.write`)
  - `effect_haptic` (`haptic.impact`)
  - `effect(kind, payload, on_result~)` for custom host handlers
- **Declarative Subscriptions (`core/sub.mbt`)**:
  - `sub_websocket(key, url, headers~, on_event)` (`ws`)
  - `sub_interval(key, ms, on_event)` (`interval`)
  - `sub_network(key, on_event)` (`network`)
  - `sub(key, kind, payload, on_event)` for custom streams

## iOS XCFramework Integration (Xcode / XcodeGen)

Build `dist/ios/DenguiCore.xcframework` from any MoonBit `foreign_library` entry:

```sh
./hosts/ios/build-xcframework.sh --entry demos/todo/app --output dist/ios --device
```

In an XcodeGen `project.yml` (such as Madolumo's):

```yaml
targets:
  MyApp:
    dependencies:
      - framework: path/to/DenguiCore.xcframework
        embed: false # static library
    settings:
      base:
        OTHER_LDFLAGS: "-lsqlite3 -lm"
```

Then import `DenguiCore` (or bridge via `bridge.h`) and bind SwiftUI views to `@MainActor DengCore<MyViewModel>`.
