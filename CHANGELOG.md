# Changelog

## 0.10.0-rc.1 (2026-12-25)

Pre-release milestone landing **Architecture v3** — a pure-functional 14-primitive UI core with cross-platform thin hosts (Web, Apple, Android), closed-loop `Effect`/`Sub`/`resolve` runtime, strong-AI headless verification, and V3 CLI tooling.

### Architecture v3

- **Pure-Functional Core & 14-Primitive Wire v3 Protocol**: Declarative `view(model, env) -> Node` trees with explicit `key` and `memo_hash` early-cutoff skipping, 14 orthogonal primitives (`Column`, `Row`, `Overlay`, `Wrap`, `Text`, `Button`, `Input`, `Scroll`, `VirtualList`, `Image`, `Path`, `Modal`, `CustomSlot`, `Slider`), algebraic `Modifier` (`Semantics`, `SpringConfig`, `HoverStyle`, `PressStyle`, `Presentation`, `MatchedId`, `SafeAreaInset`, `ContextMenu`), flat-arena `RetainedTree` LIS diffing, the 5-op Wire v3 protocol (`Mount`, `UpdateProps`, `Move`, `Remove`, `Reset`), and single-schema codegen (`wire_v3/wire_v3_protocol.schema.json`) to Swift, Kotlin, and JS.
- **Pure MoonBit `v3` Package & Headless Verification**: `App[Model, Event]` runtime with `Effect`/`Sub`/`resolve` and `slices`, 12 pure MoonBit composed components (`card`, `toast`, `banner`, `progress`, `metric`, `data_table`, `search_picker`, `chart`, `switch`, `checkbox`, `tabs`, `badge`), and strong-AI headless `Session` testing (virtual clock, closed-form spring sampling, semantic guards, and configurable `AuditPolicy`).
- **Cross-Platform Thin Hosts (Web, Apple, Android)**: `PrimitiveTree` renderers with atomic preflight validation, render-thread springs, Worker / off-main-thread FIFO frame queues, real `MatchedId` shared-element Hero transitions (WAAPI FLIP, SwiftUI `@Namespace` + `.matchedGeometryEffect`, Compose `DengV3HeroCoordinator`), `VirtualList` windowing/lazy stacks, full `Effect`/`Sub`/`resolve` async loops, `Input.on_submit` + native keyboards, cached Android OkHttp+LruCache network `Image` + `ImageFit`, `SafeAreaInset`, and `Environment` passthrough (`color_scheme`, `reduce_motion`, `locale`).
- **CLI Tooling, Geometry Audit & Packaging**: `dengui new --v3` project scaffolding (`scripts/templates/v3/`), V3 live-reload support in `dengui dev`, reusable headless DOM geometry audit (`hosts/web/deng-geometry-audit.js`, `hosts/web/audit-v3.mbtx`), V3 showcases (`demos/music_player`, `demos/studio`), and self-contained CLI+SDK tarballs bundling `wire_v3/` and `v3/`.
- **Protocol Tightening & Legacy Cleanup**: Discarded the experimental Signal-graph v3 track, folded hover rotation into `HoverStyle`, replaced pseudo-`NavStack` modal style with `Drawer`, unified event `"node"` keys across hosts, and retired legacy V2 demo overrides.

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
