# Dengui v0.8 (RC) API & ABI Freeze Specification

This document defines the frozen interfaces entering Release Candidate (`v0.8 RC`) on the road to `v1.0`. Breaking changes to these surfaces require a major SemVer bump.

---

## 1. Frozen 6-Symbol C & JS ABI

Every MoonBit application exposes a single shared `foreign_library` entrypoint (`demos/*/app/entry.mbt`) implementing these exact 6 symbols ([bridge.h](../hosts/apple/bridge.h)):

| Symbol | C Signature | Ownership & Semantics |
| :--- | :--- | :--- |
| `deng_setup` | `void deng_setup(void)` | Idempotent runtime registration |
| `deng_snapshot` | `const uint16_t *deng_snapshot(void)` | Returns initial `StepResult` JSON (UTF-16) and startup effects/subs; subsequent calls return `changed: false` |
| `deng_dispatch` | `const uint16_t *deng_dispatch(const uint16_t *event_json)` | Dispatches one event object OR an atomic JSON array batch of events |
| `deng_resolve` | `const uint16_t *deng_resolve(int32_t effect_id, const uint16_t *result_json)` | Delivers one-shot effect result or subscription event; stale IDs are safe no-ops |
| `deng_set_env` | `const uint16_t *deng_set_env(const uint16_t *env_json)` | Pushes `Environment` updates and re-evaluates subscriptions/ViewModel/slices |
| `deng_debug` | `const uint16_t *deng_debug(const uint16_t *command_json)` | Agent-native debug/diff/settle/trace/replay engine |

### UTF-16 Ownership Contract (Native FFI)
- Callers allocate input arguments with `moonbit_make_string_raw(len)` and `moonbit_decref(arg)` immediately after the ABI call returns.
- Returned `const uint16_t *` strings are MoonBit-owned refcounted UTF-16 objects (`len = ((const uint32_t *)s)[-1]`): callers must copy the UTF-16 code units and call `moonbit_decref((void *)s)` immediately.
- All native hosts must serialize ABI calls with a mutex (`pthread_mutex_t` on Android JNI, `@MainActor` + FIFO re-entrancy queue on Apple), including input `moonbit_make_string_raw` allocation, returned UTF-16 reads, and `moonbit_decref`.

---

## 2. Wire Protocol (`StepResult` v2)

Serialized by `StepResult::to_json_value` ([app.mbt](../core/app.mbt)):

```json
{
  "version": 2,
  "rev": 3,
  "changed": true,
  "view_model": { "...": "..." },
  "effects": [
    { "id": 4, "kind": "timer.after", "payload": { "ms": 2500 }, "expects_result": true }
  ],
  "pending_effects": 1,
  "sub_ops": [
    { "op": "start", "id": 5, "key": "ws:main", "kind": "ws", "payload": { "url": "..." } }
  ],
  "active_subscriptions": 1,
  "changed_slices": ["composer"],
  "slices": { "composer": { "draft": "hi", "can_send": true } },
  "cancelled_effects": [2]
}
```

### Wire Guarantees
- **`changed` & `view_model` omission**: When `changed == false`, `"view_model"` is omitted from the wire JSON to avoid redundant serialization and decoding; hosts preserve their last `viewModel`.
- **`slices` delta contract**: Only keys added, modified, or removed in the current step appear in `"slices"`. Removed slice keys are emitted with value `null`.
- **`cancelled_effects`**: Contains correlation IDs of in-flight effects cancelled explicitly (`effect_cancel`, `effect_cancel_key`) or replaced by a newer keyed effect (`Effect::with_key` / `effect_debounce`). Effects scheduled and cancelled inside the same step/batch are pruned before leaving MoonBit.
- **Atomic batches**: Passing a JSON array `[ev1, ev2, ...]` to `deng_dispatch` decodes all elements up front before mutating `Model` or `rev`; any decode error rolls back cleanly.

---

## 3. Standard Effects & Subscriptions

### Effects (`core/effect.mbt`)
- Persistence: `storage.get`, `storage.set`, `storage.remove`
- SQLite: `db.exec`, `db.query`, `db.batch`, `db.migrate` (`PRAGMA user_version` transactional migrations)
- Networking & Media: `http.request`, `http.upload`, `http.download`, `ws.send`
- Filesystem: `file.stat`, `file.delete`, `file.copy`
- Device & Timing: `timer.after`, `clipboard.write`, `haptic.impact`
- Cancellation (consumed in `Core`): `effect.cancel`, `effect.cancel_key`

### Subscriptions (`core/sub.mbt`)
- `ws` (`sub_websocket`): bi-directional WebSocket frames (`open`, `close`, `error`, JSON frames) with `ws.send` outbound messaging
- `interval` (`sub_interval`): periodic timer ticks (`{ "tick": n }`)
- `network` (`sub_network`): connectivity changes (`{ "online": Bool }`)

---

## 4. Frozen MoonBit Packages

- `dengui/core`: `AppSpec`, `Core`, `StepResult`, `Environment`, `Effect` (`with_key`, `with_timeout`, `then_effect`, `effect_sequence`), `UpdateResult` combinators, `scope_update`, `Sub`
- `dengui/bridge`: `register`, `snapshot`, `dispatch`, `resolve`, `set_env`, `debug`
- `dengui/realtime`: `RealtimeConfig`, `RealtimeModel`, `RealtimeEvent`, `realtime_init`, `realtime_update`, `realtime_subscriptions`, `compute_backoff_ms`
- `dengui/testing`: `TestApp` virtual-clock test harness with automatic safety violation checks (`assert_settled`, `assert_timeout_settles`, `assert_replay_verified`)
- `dengui/codegen`: `parse_schema`, `emit_swift`, `emit_ts`, `emit_moonbit`, `emit_kotlin` (plus `dengui codegen --check` drift verification)

---

## 5. Security Contract

- Apple hosts gate `DebugServer` socket binding behind `#if DEBUG || DENGUI_ENABLE_DEBUG_SERVER` (`DENGUI_RELEASE=1` strips socket server code completely at compile time).
- Android hosts gate `DebugServer` behind `BuildConfig.DEBUG` and bind strictly to `127.0.0.1`.
- Release CI verifies symbol stripping on Apple release builds and runs an AddressSanitizer 10,000-cycle FFI ownership audit (`scripts/verify_ffi_asan.sh`).
