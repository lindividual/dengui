# ADR: Host Modularization & Wire Decode Optimization

**Branch**: `arch/host-modular-and-fast-decode`  
**Status**: Phases 1–2 implemented; Phase 3 specified below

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

## Next Phases (Follow-up Work)

- **Phase 3 (Binary Production Wire & Declarative Gestures)**:
  - Keep JSON on `deng_debug` / `dengui inspect` for Agent-Native ergonomics, while adding a compact UTF-8/TLV binary framing option for `deng_dispatch` / `deng_snapshot` / `readRows` to remove UTF-16↔UTF-8 copying and string-key parsing.
  - Generalize `GesturePreview` (`DengGestures.swift` / `DengGestures.kt`) into declarative host-local gesture-to-property bindings with spring snap thresholds so 120 Hz direct manipulation stays local to the host and only dispatches state transitions to MoonBit Core.
