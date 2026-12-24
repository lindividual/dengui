# Dengui architecture and the v2 wire format

Applications can define [one semantic UI](./semantic-ui.md) in MoonBit.
The core owns `Model`, `update`, effects, subscriptions, the window
environment and incremental slices. `@ui.app` publishes the current page
as a slice. Optional indexed providers serve individual ranges of rows.
The page can choose a native sheet or two visible panes using
[the safe window size and font scale](./semantic-ui.md#open-details-from-any-row).

SwiftUI, Compose and DOM hosts render the page, maintain native input,
scrolling, accessibility and focus, and execute the effects. Developers
can also bind custom views to the same runtime. The
[headless driver](../ui/driver) runs the reducer and semantic
commands without starting host services.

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
          ├─ Android (Compose, hosts/android/)
          │    DengCore + StateFlow + EffectRuntime + SubscriptionRuntime
          │    JNI + SQLiteDatabase + dengui-android.aar
          │
          └─ Web (hosts/web/)
               deng-core.js (localStorage, fetch, WebSocket, network, timers)
```

## From the first window to a host update

1. Register one application core. The first snapshot, environment update
   or successful dispatch emits startup effects and every surviving slice.
   A host that knows the viewport can send `deng_set_env` first to render
   the page at its measured size. An explicit snapshot first mounts the
   default environment.
2. The reducer computes a model and effects. A batch decodes all events
   before applying any of them. The core reconciles subscriptions and
   evaluates [selectors](../core) against the final state.
3. The host applies the slice delta, handles cancellation and starts the
   requested platform work. A result arrives through `deng_resolve` with
   its request ID. The core ignores results for stopped or replaced work.
4. [Semantic UI commands](./agent-native-v2.md#headless-checks) carry
   a separate UI revision. A dialog can change available actions while the
   core revision stays the same.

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
  "changed_slices": ["session"],
  "slices": { "session": { "connected": true } },
  "cancelled_effects": []
}
```

## Standard Effects & Subscriptions

The compatibility contract lists the wire names.
Platform support varies. For example, the native hosts include SQLite
and the default Web host uses localStorage for string records. Use
[typed storage](../core) for small
drafts and preferences. A custom host can register additional handlers.

Use `Effect::with_key` to replace an earlier request, `with_timeout` for
a coupled deadline and `then_effect` or `effect_sequence` when operations
must execute in order. Subscription identity uses the key, kind and
immutable JSON payload. Reordering object fields keeps a subscription
alive. The last declaration for a repeated key supplies its callback.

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
