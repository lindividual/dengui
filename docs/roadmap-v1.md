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

### v0.5 — Production Runtime Hardening
- Strict event serialization / re-entrancy queue in `DengCore` (Swift & JS) + optional background serial actor for heavy cores
- SQLite `db.batch` transactions + portable schema-migration helper
- Shared `HTTPCookieStorage` / `credentials: "include"` across HTTP and WebSocket
- Reusable `std/realtime` state machine in pure MoonBit (Phoenix heartbeat, liveness timeout, exponential backoff)
- File-handle / binary effect boundary (`file.*`, `http.upload`, `http.download`) without JSON base64 bloat
- Opt-in `moon prove` invariant kernel (`proof-enabled: true`) for core ID-allocator / bounded ring-buffer / sync-queue verification once SMT solvers are provisioned in CI

### v0.6 — Madolumo iOS + Web Vertical Slice
- Real-world Auth (`AppSession`) + Realtime WebSocket + SQLite Chat vertical slice built with `codegen` + `DenguiCore.xcframework` / SwiftPM
- Thin host plugins for Apple Sign-In, Google Sign-In, PhotosPicker, StoreKit without altering the 6-symbol ABI

### v0.7 — Android Compose Host + AAR
- Thread-safe 6-symbol JNI bridge + process-surviving `DengCore`
- Built-in Android `EffectRuntime` + `SubscriptionRuntime` (`SharedPreferences`, `SQLiteDatabase`, `OkHttp`, `ConnectivityManager`, coroutines)
- Kotlin binding target in `codegen/` + Material 3 Compose reference app verified via `agent_smoke`

### v0.8 (RC) — Performance, Security & API Freeze
- End-to-end benchmarks on 5,000-message chat + 100-conversation inbox
- C-FFI UTF-16 refcount leak & ASan audit; compile-time `#if DEBUG` gating on `DebugServer`
- Full Linux + macOS CI matrix; SemVer freeze of `dengui/core`, `dengui/bridge`, and the 6-symbol ABI

### v1.0 — Stable Release
- Frozen 6-symbol ABI + `StepResult` wire schema + standard effect/subscription contracts
- Production-ready packages across Apple (SwiftPM + multi-slice XCFramework), Android (AAR), and Web (ESM)
- `>= 80%` test coverage across all packages, executable `README.mbt.md` docs, and verified Madolumo vertical slice
