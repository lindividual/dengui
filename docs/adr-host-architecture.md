# ADR: Host Modularization & Wire Decode Optimization

**Branch**: `arch/host-modular-and-fast-decode`  
**Status**: Phases 1–5 implemented

## Context

As Dengui approached v1.0, two structural bottlenecks emerged:

1. **Host renderer bloat & semantic drift**: `hosts/apple/DengSemanticUI.swift` reached 212 KB (5,840 lines) and `hosts/android/DengSemanticUI.kt` reached 156 KB, mixing wire protocol models, validation, `$values` patching, and native UI rendering in single monolithic files.
2. **Avoidable encode/decode round-trips on the UI hot path**:
   - On Apple, `DengScreenBox.apply(rawSlice:)` re-encoded `JSONValue` back to JSON `Data` and decoded `DengUiScreen` a second time on every structural screen update.
   - On Android, `applyValuesPatchJson` called `JSONObject(prev.toString())` to deep-clone the entire screen JSON on every `$values` patch (e.g., every 32 ms slider tick or keystroke).

## Phase 1 Changes (Implemented on This Branch)

### 1. Single-Pass Screen Decoding on Apple (`hosts/apple/DengCore.swift`, `DengSemanticModels.swift`, `DengSemanticUI.swift`)
- Extended `PreparedStep` and `WeakScreenObserver` with a typed `prepare` hook (`observeScreen(..., as: DengUiScreen.self, applyDecoded:, applyRaw:)`).
- Full screen updates now decode `DengUiScreen` directly from the incoming step's `KeyedDecodingContainer<SliceKey>` in one pass, eliminating the `JSONValue -> JSONEncoder -> Data -> JSONDecoder` round-trip.
- `$values` patches, `null` resets, and direct unit tests calling `DengScreenBox.apply(rawSlice:)` remain fully backward-compatible.

### 2. Structural Copy-on-Write `$values` Patching on Android (`hosts/android/.../DengCore.kt`)
- Replaced `cloneJsonObject(prev)` (`JSONObject(prev.toString())`) with `patchJsonSectionArrayCow` + `shallowCopyJsonObject`.
- Only sections and items whose IDs actually appear in `$values` are shallow-cloned and patched; untouched sections and items retain their original references while still returning a fresh root `JSONObject` for `StateFlow`.

### 3. Apple Host 3-Module Split (`hosts/apple/`)
Split the 5,840-line `DengSemanticUI.swift` into three cohesive files and updated all 5 Apple build manifests (`Package.swift`, `scripts/cmd/dengui/build_apple.mbt`, `hosts/macos/build-reading.mbtx`, `hosts/ios/reading-tests.yml`, `hosts/ios/build-reading.mbtx`):
- `DengSemanticModels.swift`: Wire models, `Codable` decoders/encoders, validation, `DengSlotCell`/`DengSlotStore`/`DengScreenBox`, `DengSliderThrottle`, `DengNode` layout/view.
- `DengSemanticControls.swift`: Leaf controls & interactive inputs (`DengSemanticItemRow`, `DengSearchBar`, `DengEditor`, `DengSliderControl`, `DengDataTableView`, `DengReorderableSectionList`, `DengThemedButton`, etc.).
- `DengSemanticUI.swift`: Public entrypoints (`DenguiApplication`, `DenguiView`), `DengSemanticScreenView`, `DengSemanticListView`, `DengNavigationView`, and paged row hosting.

### 4. Android Host 3-Module Split (`hosts/android/dengui-android/src/main/java/ai/dengui/android/`)
Split the 4,093-line `DengSemanticUI.kt` along the same 3-file boundary as Apple (all staying in package `ai.dengui.android` with zero API breaks):
- `DengSemanticModels.kt`: Wire models, JSON decoders, validators, `DengSlotCell`/`DengSlotStore`, `DengFocusRegistry`, `DengSliderThrottle`, `DengRowCache`/`DengPendingAction`, shared CompositionLocals, and motion/reveal helpers.
- `DengSemanticControls.kt`: `DengIcon`, `DengRowContent`, `DengReorderableSection`, `DengDataTable`, `DengSemanticButtonRow`, `DengSearchBar`, `DengProgress`, `DengSemanticItemView`, and slot-bound leaf controls.
- `DengSemanticUI.kt`: Public `DengSemanticScreen` entrypoints, `DengStyledPane`, `DengScreenContent`, `DengRefreshContainer`, `DengStickySectionHeader`, `DengSemanticSectionView`, `DengSlotScreenTitleText`, paged row host, and debug probe state (`dengActionRequests`, `dengPresentation`).

### 5. Shared Cross-Host Conformance Fixtures (`testing/conformance/semantic_ui_v1.json`)
- Added a single-source-of-truth JSON fixture covering icon/SVG/asset validation, date validation, and `$values` patching edge cases, wired into all three host test suites:
  - Apple: `hosts/apple/Tests/DenguiAppleTests/SemanticConformanceTests.swift`
  - Android: `hosts/android/dengui-android/src/test/java/ai/dengui/android/SemanticConformanceTest.kt` (registered in `build.gradle.kts`)
  - Web: `hosts/web/semantic-conformance.test.mjs` (added `isValidDateValue` parity helper in `hosts/web/deng-core.js` and guarded `date_picker` inputs/slot updates in `hosts/web/deng-semantic.js`)

## Phase 2 Changes (Implemented)

- **Single-source protocol schema**: Added `ui/protocol/semantic_ui_v1.schema.json` defining all 10 shared wire enums (`DengUiTone`, `DengUiTitleMode`, `DengUiButtonRole`, `DengUiPickerStyle`, `DengUiDateMode`, `DengUiKeyboard`, `DengUiSubmitLabel`, `DengUiColumnAlign`, `DengUiSortDirection`, `DengUiKeyModifier`), the 22 built-in icon names and SVG/asset length bounds, date range bounds, and `$values` patch rules.
- **Additive `dengui/codegen` protocol emitters & CLI**: Added `codegen/protocol_schema.mbt`, `emit_protocol_swift.mbt`, `emit_protocol_kotlin.mbt`, `emit_protocol_web.mbt`, and `dengui codegen --protocol` (`--swift`, `--kotlin`, `--js`, `--dts`, `--check`) without changing any existing `codegen/pkg.generated.mbti` APIs.
- **3-host generated protocol layer**:
  - Apple: `hosts/apple/DengSemanticProtocol.generated.swift` (wired into all 5 Apple build manifests; `DengSemanticModels.swift` and `DengCore.swift` delegate directly).
  - Android: `hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticProtocol.generated.kt` (preserves structural copy-on-write `$values` patching; `DengSemanticModels.kt` and `DengCore.kt` delegate directly).
  - Web: `hosts/web/deng-semantic-protocol.generated.js` and `.d.ts` (re-exported by `deng-icons.js` and `deng-core.js`, wired into all 6 Web bundling/inlining manifests).
- **CI drift gate**: Added `dengui codegen --protocol ... --check` to `.github/workflows/ci.yml` (alongside `hosts/web/deng-gestures.test.mjs`).

## Phase 3 Changes (Implemented)

- **Compact UTF-8/TLV Binary Production Wire (`DGW1`)**:
  - Kept `deng_debug` / `dengui inspect` strictly JSON and preserved the frozen v1.0 6-symbol ABI.
  - Added `core/wire_binary.mbt` (`Core::host_step_binary`, `Core::read_rows_binary`, `decode_step_binary`, `decode_row_page_binary`, `encode_binary_error`) and additive `bridge` binary exports (`snapshot_bin`, `dispatch_bin`, `resolve_bin`, `set_env_bin`, `read_rows_bin`).
  - Added zero-outer-JSON decoders and `applyBinaryStep` / `decodeBinaryRowPage` hooks on Apple (`hosts/apple/DengWireBinary.swift`, `DengCore.swift`, wired into all 5 Apple build manifests), Android (`hosts/android/.../DengWireBinary.kt`, `DengCore.kt`), and Web (`hosts/web/deng-wire-binary.js`).
  - Added golden fixture `testing/conformance/wire_binary_v1.json` containing real MoonBit-encoded `DGW1` frames verified identically across MoonBit, Apple, Android, and Web.
- **Declarative 120 Hz Host-Local Gestures & Spring Snap Thresholds**:
  - Extended `ui/gesture.mbt` additively with `UiGestureProperty`, `UiGestureBinding` (factor, clamp bounds, rubber-band resistance), and `UiSpringSnap` (distance/velocity thresholds, stiffness, damping, commit target) while keeping `ui/__snapshot__/gestures.json` byte-for-byte unchanged.
  - Implemented shared binding and snap evaluation across Apple (`DengGestures.swift`), Android (`DengGestures.kt`), and Web (`deng-composition.js`), keeping 120 Hz manipulation local and dispatching only committed state transitions when `snap` is set with `live = false`.
  - Added cross-host fixture `testing/conformance/gesture_bindings_v1.json` consumed by Apple, Android, and Web test suites.

## Phase 4 Changes (Implemented)

- **Keyed List Incremental Patching (`$lists`)**:
  - Extended `{"$values": { ... }}` with an optional `"$lists"` array addressing main-screen or sheet sections (`"sheet"?`, `"section"`, `"ops"` of `remove` / `move` / `insert`).
  - `ui/patch.mbt` emits minimal move sequences using $O(K \log K)$ patience-sorting LIS over surviving item IDs, applies `$lists` ops before leaf `$values` slots, and bails out safely for `composition` sections, `Divider` items, duplicate/missing IDs, non-leaf surviving item changes, and 100% replacement of the sole section.
  - Added `$lists` handling across `codegen/emit_protocol_{swift,kotlin,web}.mbt` (preserving Kotlin structural CoW), regenerated all 4 protocol files, wired Apple (`DengSemanticModels.swift`), Android (`DengSemanticModels.kt` / `DenguiView.kt`), and Web (`deng-semantic.js`), and extended `testing/conformance/semantic_ui_v1.json` with a shared `lists_patch` fixture.
- **General Frame Coalescing (`DengFrameCoalescer` / `dispatchCoalesced`)**:
  - Added keyed last-wins frame coalescing across Apple (`hosts/apple/DengCore.swift`), Android (`hosts/android/.../DengCore.kt`), and Web (`hosts/web/deng-core.js`).
  - High-frequency updates collapse to at most one `dispatch` / `dispatchBatch` call per frame; discrete `dispatch` / `setEnvironment` calls auto-flush pending coalesced events first to preserve causal ordering; `$dengui_row` payloads bypass batching and dispatch individually.

## Phase 5 Changes (Implemented)

- **Schema-Driven Protocol DTOs & Enum Binary Ordinals (`codegen/`)**:
  - Extended `ui/protocol/semantic_ui_v1.schema.json` and `codegen/protocol_schema.mbt` with `"dtos"` defining 11 shared core DTOs (`DengUiConfirm`, `DengUiBanner`, `DengUiTableColumn`, `DengUiTableRow`, `DengUiTableSort`, `DengUiChoice`, `DengUiRefresh`, `DengUiToast`, `DengUiSearch`, `DengUiFocus`, `DengUiOption`).
  - Added canonical 1-byte enum ordinals (`binaryOrdinal` / `fromBinaryOrdinal` on Swift & Kotlin, `ENUM_CASES` / `enumFromOrdinal` on Web), built-in icon ordinal lookup, and DTO emission across `emit_protocol_{swift,kotlin,web}.mbt`.
  - Removed ~350 lines of duplicate hand-written DTO definitions from `hosts/apple/DengSemanticModels.swift` and `hosts/android/.../DengSemanticModels.kt`.
- **`DGW2` Zero-JSON Binary Wire Format**:
  - Added `core/wire_dgw2.mbt` (`Dgw2StringTable`, `Dgw2Writer`, `Dgw2Reader`, `Core::host_step_binary_v2`, `decode_step_dgw2`), `Slice::select_with_patch_dgw2` in `core/slice.mbt`, and `ui/wire_dgw2.mbt` (`UiLayout::encode_dgw2_screen`, `UiLayout::diff_dgw2_patch`) wired into `ui/app.mbt`.
  - Kept `DGW1`, `deng_debug` JSON, and the frozen v1.0 6-symbol ABI unchanged.
  - Added zero-JSON `DGW2` decoders and direct screen/patch fast paths on Apple (`DengWireBinary.swift`, `DengSemanticModels.swift`, `DengCore.swift`), Android (`DengWireBinary.kt`, `DengSemanticModels.kt`, `DengCore.kt`, `DenguiView.kt`), and Web (`deng-wire-binary.js`).
  - Added golden MoonBit-generated fixture `testing/conformance/wire_binary_v2.json` (`DGW2` snapshot 309 B vs `DGW1` 1,422 B, **−78%**) verified identically across MoonBit, Apple, Android, and Web.
- **Native Binary Encoding Follow-up (`Picker`, `Menu`, `Table`, `Row.accessory`, Top-Level `Screen` Fields)**:
  - Replaced BVAL fallbacks in `ui/wire_dgw2.mbt` and all 3 host decoders (`DengWireBinary.{swift,kt}`, `deng-wire-binary.js`) with native binary layouts for `Picker`, `Menu`, `Table`, `Row.accessory`, and top-level `Screen` fields (`style`, `navigation`, `toolbar`, `presentation`, `group`).
  - Added golden frames `snapshot_native_items` (638 B → **406 B**, **−36%**) and `snapshot_native_screen_fields` (**501 B**) to `testing/conformance/wire_binary_v2.json` and cross-host tests across MoonBit, Apple, Android, and Web.
  - Promoted the remaining 6 screen-level `extras` fields (`route` + `allows_exit`, `motion_theme`, `sheet_rows`, `shortcuts`, `nav_stack`, `popover`) into native binary encoding via `flags & 16384` + `u8 ext_flags` across `ui/wire_dgw2.mbt` and all 3 host decoders, removed the legacy `flags & 128` `extras` reader across all 3 host decoders, regenerated `snapshot_screen` (541 B → **309 B**, **−43%**), and reduced remaining `write_bval` sites in `ui/wire_dgw2.mbt` to 9 (event payloads, `style.looks.variants`, custom `slot`, `0x0B` fallback item, and `section.composition`).
- **Measured Decode & Patch Benchmarks**:

| Host | `full_500_json_ms` | `full_500_dgw2_ms` | `values_patch_json_ms` | `values_patch_dgw1_ms` | `values_patch_dgw2_ms` |
|---|---:|---:|---:|---:|---:|
| Apple (Swift) | 4.409 | **0.645** (6.84×) | 0.336 | 0.331 | **0.148** (2.27×) |
| Android (Kotlin/JVM) | 0.971 | **0.347** (2.80×) | 0.140 | 0.075 | **0.010** (14.0×) |
| Web (Node V8) | 0.259 | **0.252** | — | 0.001 | **0.001** |
