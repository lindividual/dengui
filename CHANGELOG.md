# Changelog

## Unreleased

### Architecture v3 (North Star + Rune-Inspired Reboot)

- Discarded the experimental Signal-graph v3 track (`signal/`, `signal_core/`, `demos/v3_counter/`, and Web `SignalStore`/`SignalTree`) and rebooted `wire_v3` around pure declarative `view(model, env) -> Node` trees with explicit `key` and `memo_hash` early-cutoff skipping.
- Implemented the unified orthogonal primitive set (`Column`, `Row`, `Overlay`, `Wrap`, `Text`, `Button`, `Input`, `Scroll`, `Image`, `Path`, `Modal`, `CustomSlot`), algebraic `enum Modifier` (including first-class `Semantics` accessibility and Rune-inspired target-state `SpringConfig` with deterministic closed-form evaluation for virtual-clock testing), flat-arena `RetainedTree` keyed diffing, and the 5-op Wire v3 protocol (`Mount`, `UpdateProps`, `Move`, `Remove`, `Reset`).
- Added the `v3` package (`v3/runtime.mbt`, `v3/components.mbt`, `v3/session.mbt`, `v3/v3_test.mbt`) delivering the pure-functional `App[Model, Event]` runtime (`(Model, Env)` + `RetainedTree` + `slices` + `Reset` + `fork`), pure MoonBit composed components (`card`, `toast`, `banner`, `progress`, `metric`, `data_table`, `empty_state`), and the strong-AI headless `Session` verification loop (virtual clock, analytic spring sampling, semantic `click`/`type_text` guards, and configurable `AuditPolicy`).
- Added the thin Web `PrimitiveTree` host (`hosts/web/deng-primitive-tree.js`, `.d.ts`) and zero-Node headless Chrome browser verification (`hosts/web/v3.test.html` + `hosts/web/test-v3.mbtx`) covering atomic preflight validation, in-place `UpdateProps`, IME composition protection, first-class ARIA semantics, `Reset` self-healing recovery, and real `getBoundingClientRect()` layout geometry checks.

## 0.9.0-rc.1 (2026-12-24)

Pre-release milestone toward DengUI 1.0, consolidating the DGW2 native binary wire protocol, Compose-level expressiveness (P1–P4), Host Capabilities v1, typed `CustomSlot` ViewModel codegen, and CLI packaging UX.

### Highlights

- **DGW2 Native Binary Wire Protocol & Codegen**: Replaced generic `BVAL` encoding for `NodeSpec` / `ModifierSpec` on `section.composition`, `button.content`, `row.content`, `menu.content`, and `table_row.cell_contents` with compact bitmaps and integer enum ordinals across MoonBit, Apple, Android, and Web. Consolidated 10 DGW2 binary enums in `ui/protocol/semantic_ui_v1.schema.json`.
- **Expressiveness RFC (P1–P4) & Subtree Memo**: Added `UiScrollSnap` (`Page` | `Aligned`), `SafeAreaInset`, `HoverStyle`, `Accessibility`, interactive `TableCell` slots (`ui_interactive_slot` / `with_interactive_cell_content`), and `ui/memo.mbt` (`UiMemoCache` / `memo`). Added cross-host conformance fixture `testing/conformance/expressiveness_v1.json`.
- **Opt-In Off-Main-Thread Core & Frame Coalescing**: Added off-main-thread execution modes on Apple (`DengCore(offMainThread: true)` serial `DispatchQueue`), Android (`DengCore(offMainThread = true)` single-thread `CoroutineDispatcher` + `Channel`), and Web (`attachDengCoreWorker` + `createWorkerDengCore`).
- **Host Capabilities v1**: Added `core/capabilities.mbt`, `core/capabilities_v1.schema.json`, `testing/conformance/capabilities_v1.json`, and `dengui codegen --capabilities` (Swift / Kotlin / TypeScript). Implemented Apple Keychain storage, Android `AndroidKeyStore` AES/GCM secure storage, SSE `http.stream` across all three hosts, and fail-closed `unsupported` responses (removed default mock stubs from `HostPlugins.swift`).
- **Typed `CustomSlot` ViewModel Codegen (R1)**: Added `slot_view_models` and `dengui codegen --slots` emitting MoonBit, Swift, Kotlin, JS, and `.d.ts` bindings with flat scalar/enum/trigger `$values` patching (validated on `demos/hybrid_wave/slot_schema.json`).
- **Developer Experience & CLI Packaging**: Added `dengui dev` live-reload Web dev server, optional `dengui.json` `"web_slots"` manifest support, and self-contained CLI + SDK packaging via `scripts/package-cli.sh` (`--prefix` and `--out`).
- **Production Forms, Lists & Navigation**: Added `TextField` (`secure`, `keyboard`, `submit_label`, `on_submit`, `error`), `TextArea` (`error`), `SearchPicker`, sticky section headers, drag-to-reorder sections, structured `DataTable`, per-route vertical scroll restoration, `UiToast`, `UiSearch`, `UiFocus`, and keyboard shortcuts.

### Breaking Changes (from `0.8.0-rc.1`)

See [`docs/api-freeze-v1.md`](./docs/api-freeze-v1.md) Section 7 for the full migration guide:

- Removed unused `UiStatus` struct and JSON helpers (use `UiBanner` or `@ui.ui_row(..., tone=...)`).
- Removed `UiStyle.rings` from MoonBit and wire JSON (compose `@ui.graphic` inside `@ui.overlay` / `@ui.compose`).
- Removed `UiItem::Hero`, `MetricStrip`, `EmptyState`, and `UiHeroItem` from the wire protocol (use pure MoonBit composition helpers `@ui.hero`, `@ui.metric_strip`, `@ui.empty_state` via `@ui.composed_section`).
- Merged `UiItem::ActionRow` into unified `UiItem::Row` and removed `avatar_seed`.
- Simplified `UiPalette` to 5 semantic colors: `page`, `surface`, `ink`, `muted`, `accent`.
- Unified form/control input decoding under `UiInput` and `$dengui_input`.

### Known Gaps Before `1.0.0`

- Physical-device verification remains open for IMEs, hardware keyboards, screen readers (VoiceOver / TalkBack), rotation, backgrounding, process termination, and iOS/Android compositor presentation traces.
- Signed distribution/upgrade validation on Apple and Android, plus embedding published Web assets in an existing app.
- Optional `rive` graphic island packages (`DenguiRive`, `dengui-android-rive`, `@dengui/rive`) are planned separately from core host packages.
