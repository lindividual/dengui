# Dengui Roadmap to 1.0

Dengui 1.0 is a **pure MoonBit Application Core** (`Model`, `update`, correlated `Effect`s, declarative `Sub`s, `Environment`, `ViewModel` / `slices`, and agent-native debug/trace/replay) paired with thin, idiomatic native shells (`SwiftUI`, `Jetpack Compose`, `Web DOM`).

DX multipliers (`testing/`, schema codegen, `dengui` CLI, Apple SwiftPM) come **early (v0.3)** so every subsequent platform and real-app vertical slice moves faster.

## Explicit Non-Goals for 1.0

- Reintroducing a cross-platform widget-tree mirror or custom layout engine
- Reimplementing native controls, gestures, text selection, Liquid Glass, or Material 3
- Exposing `DebugServer` in production release binaries

## Milestones

### v0.2 (Done) — Pivot & Madolumo-Ready Core
- Pure `core/` + 6-symbol `bridge/` (`deng_setup`, `deng_snapshot`, `deng_dispatch`, `deng_resolve`, `deng_set_env`, `deng_debug`)
- Correlated outbound `Effect`s (`storage.*`, `timer.after`, `clipboard.write`, `http.request`, `db.*`, `ws.send`, `haptic.impact`) + `Effect::map` / `UpdateResult::map`
- Declarative `Sub`s (`ws`, `interval`, `network`) reconciled by key
- Named `view_slices` + `changed_slices`
- macOS SwiftUI, iOS Simulator (`DenguiCore.xcframework`), and Web shells
- Madolumo-pattern `demos/chat_realtime` vertical core

### v0.3 (Done) — DX & Scaling Foundations
- **Slice-delta wire payloads (`StepResult.slices`)**: transmit only changed slices instead of re-sending unchanged subtrees
- **One-shot effect cancellation (`effect_cancel(id)` / `cancelled_effects`)**: abort stale `http.request` / `timer.after` tasks on navigation or sign-out
- **Headless virtual-clock test harness (`testing/`)**: `TestApp::start`, `resolve_storage_get`, `resolve_db_query`, `emit_sub`, `advance_ms`, slice & path assertions
- **Schema → MoonBit / Swift / TypeScript codegen (`codegen/`)**: single JSON schema driving typed ViewModels, Events, and decoders
- **Unified `dengui` CLI (`scripts/cmd/dengui`)**: `new`, `build`, `codegen`, `smoke`
- **Apple SwiftPM package (`hosts/apple/Package.swift`) + `PrivacyInfo.xcprivacy`**

### v0.4 (Done) — Performance, Expressiveness & Quality
- **Zero redundant serialization & atomic batching**: omit unchanged `view_model` on the wire (`StepResult.changed`), add `Core::dispatch_batch` + JSON array batches with atomic decode rollback, and prune self-cancelled effects before leaving MoonBit
- **Fine-grained slice reactivity**: `DengCore.slice(_:initial:) -> SliceBox<S>` in SwiftUI and `subscribeSlice(key, fn)` in Web DOM so screens re-render only on their subscribed slice
- **Expressive reducer & effect combinators**: semantic keyed effects (`Effect::with_key`, `effect_cancel_key`, `effect_debounce`), fluent `UpdateResult` combinators (`and_effect`, `and_then`, `when`, `map_model`, `map_event`), and composable `scope_update` + `prefix_key`
- **Property-based & benchmark quality gates**: QuickCheck state-machine, slice/sub equivalence, algebraic law, virtual-clock, and codegen fuzzer suites across `core`, `testing`, and `codegen`, plus `moon bench` native/JS benchmarks (`core/bench_test.mbt`)

### v0.5 (Done) — Production Runtime Hardening
- Strict FIFO event serialization / re-entrancy queue in `DengCore` (Swift & JS)
- SQLite `db.batch` transactions + `db.migrate` (`PRAGMA user_version`) across MoonBit, `testing`, and Apple hosts
- Shared `HTTPCookieStorage` / `credentials: "include"` across HTTP and WebSocket
- Reusable pure MoonBit `realtime` (`dengui/realtime`) state machine with keyed liveness timeout and capped exponential backoff
- File-handle & streaming binary effects (`file.stat`, `file.delete`, `file.copy`, `http.upload`, `http.download`)
- Targeted `moon prove` invariant kernel plan retained for v1.0 once Why3/Z3 solvers are provisioned in CI

### v0.6 (Done) — Madolumo iOS + Web Vertical Slice
- Madolumo Chat vertical slice (`demos/chat_realtime` + `demos/chat_realtime/app/` + `schema.json`) composed with `dengui/realtime`, `db.migrate`, and `scope_update`
- Thin Apple host plugins ([HostPlugins.swift](file:///Users/haolin/Documents/dengui/hosts/apple/HostPlugins.swift)) for Apple Sign-In, Google Sign-In, PhotosPicker, and StoreKit without changing the 6-symbol ABI
- Scoped `SliceBox` iOS app ([ChatApp.swift](file:///Users/haolin/Documents/dengui/hosts/ios/ChatApp.swift) + `build-chat-sim.sh`) and Web DOM slice app ([chat.html](file:///Users/haolin/Documents/dengui/hosts/web/chat.html) + [chat.js](file:///Users/haolin/Documents/dengui/hosts/web/chat.js))

### v0.7 (Done) — Android Compose Host + AAR + Kotlin Codegen
- Thread-safe 6-symbol UTF-16 JNI bridge ([deng_jni_bridge.c](file:///Users/haolin/Documents/dengui/hosts/android/jni/deng_jni_bridge.c)) + `:dengui-android` AAR library (`dist/android/dengui-android.aar`)
- Full Android `EffectRuntime` & `SubscriptionRuntime` (`SharedPreferences`, `SQLiteDatabase` batch/migrate, `OkHttpClient` shared `CookieJar`, `ConnectivityManager`, coroutines)
- Kotlin codegen target (`codegen/emit_kotlin.mbt`, `dengui codegen --kotlin`) + Material 3 Jetpack Compose Todo app verified live on Android 16 emulator via `agent_smoke --connect`

### v0.8 (RC) (Done) — Performance, Security & API Freeze
- 5,000-message chat + 100-conversation inbox benchmarks (`core/bench_scale_test.mbt` + [benchmarks-v0.8.md](file:///Users/haolin/Documents/dengui/docs/benchmarks-v0.8.md))
- C-FFI UTF-16 refcount & AddressSanitizer audit ([verify_ffi_asan.sh](file:///Users/haolin/Documents/dengui/scripts/verify_ffi_asan.sh)) + compile-time `#if DEBUG || DENGUI_ENABLE_DEBUG_SERVER` gating on `DebugServer`
- Full Linux + macOS CI matrix ([ci.yml](file:///Users/haolin/Documents/dengui/.github/workflows/ci.yml)) and SemVer API freeze specification ([api-freeze-v0.8.md](file:///Users/haolin/Documents/dengui/docs/api-freeze-v0.8.md))

### v1.0 — Stable Release
- Frozen 6-symbol ABI + `StepResult` wire schema + standard effect/subscription contracts
- Production-ready packages across Apple (SwiftPM + multi-slice XCFramework), Android (AAR), and Web (ESM)
- `>= 80%` test coverage across all packages, executable `README.mbt.md` docs, and verified Madolumo vertical slice
