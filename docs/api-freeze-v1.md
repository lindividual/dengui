# Dengui v1.0 API & ABI Freeze Specification

This document defines the frozen public interfaces for Dengui `v1.0`, extending the [v0.8 RC specification](./api-freeze-v0.8.md) across semantic UI, navigation, motion, headless driving, and the `dengui` CLI. Breaking changes to these surfaces require a major SemVer bump.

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

## 2. Wire Protocol (`StepResult` v2 + Semantic Layout v1)

### `StepResult` v2
The [host serializer](../core/wire.mbt) and `StepResult::to_json_value` share the same canonical wire format:

- `version`: integer (`2`)
- `rev`: monotonic `Int32` revision counter
- `changed`: boolean indicating whether visible model/slices changed
- `view_model`: omitted when `changed == false` so hosts preserve their last `viewModel`
- `effects`: array of pending host effect objects (`id`, `kind`, `payload`, `expects_result`)
- `pending_effects`: count of in-flight effects
- `sub_ops`: subscription lifecycle ops (`start` / `stop`)
- `active_subscriptions`: count of active subscriptions
- `changed_slices` & `slices`: incremental delta map (removed slice keys emit `null`; unchanged-structure semantic screen updates may emit `{"$values": {...}}` while `Core::slice_raw` / `debug_command` always materialize full JSON)
- `cancelled_effects`: correlation IDs cancelled or superseded by debounce/with_key replacements
- Atomic batches: `[ev1, ev2, ...]` to `deng_dispatch` decode completely before mutating `Model` or `rev`

### Optional floating bars

`UiLayout` may include `floating_bars` with one or both of `navigation` and
`toolbar`. Each is the ID of an existing single-section group. Navigation
references the first group and uses the ordinary bottom style. The toolbar
references the next group, or the first when navigation is absent. It
contains labeled command buttons. When both references are present, the
toolbar temporarily owns the bottom edge. The underlying selection is
preserved. Material and placement stay local to the host. The extension is
omitted by default and changing its references requires a full screen update.

### Streaming Wire Parity
- `Slice::select_with_wire`, `UiScreen::to_json_string`, and `UiLayout::to_json_string` emit wire JSON strings byte-for-byte identical to `to_json_value().stringify()`.

### Semantic Layout v1 Fields (`UiLayout` / `UiScreen`)
- **Screen identity & body**: `id`, `title`, `title_mode`, `sections`, `sheets`, optional `refresh` (`action`, `refreshing`), `toast`, `search`, `focus`, `shortcuts`
- **Shared appearance & copy**: `style` (`UiStyle` with 5-color `UiPalette`: `page`, `surface`, `ink`, `muted`, `accent`), `labels` (`UiLabels`)
- **Button themes**: A section's button item can include optional `button.appearance`. Select the complete record for `ios`, `macos`, `android` or `web`, falling back to `base`. Optional properties are `preset` (automatic, plain, outlined, filled), `material` (solid, glass), `radius` and `min_height` (0–512). Hosts that ignore appearance retain the role and original action. Appearance changes require a full snapshot. See [platform styles](semantic-ui.md#reuse-styles-and-specialize-by-platform).
- **Adaptive layout & nav**: `layout` (`UiGroup` metrics + optional `UiSection.composition` supported in screens and sheets), `navigation` (`section`, `selected`, `rail_width`, optional `style`/`content`)
- **Paired route & motion**: `route` (`Projection`: `tab`, `path`, `retained`, `version`, `presented`), `allows_exit` (`Bool`), `motion_theme` (`MotionTheme`)
- **Sheet & paged row state**: `presentation` (`id`, `on_dismiss`, `split`), `row_source`, `selected_row`, `sheet_rows`

### Unified `UiIcon` Wire Format
- Built-in semantic symbols serialize as lowercase snake_case strings (for example `"home"`, `"settings"`, `"sparkles"`, `"sign_out"`).
- Custom stroke vectors serialize with `"svg:<path>"` (`24×24` viewBox, 1–2048 chars containing `M`/`m`).
- Bundled local asset images serialize with `"asset:<relative-path>"` (1–512 chars, ASCII `[a-zA-Z0-9./\-_]`).

---

## 3. Standard Effects & Subscriptions

### Effects (`core/effect.mbt`)
- Persistence: `storage.get`, `storage.set`, `storage.remove`
- SQLite: `db.exec`, `db.query`, `db.batch`, `db.migrate` (`PRAGMA user_version` transactional migrations)
- Networking & Media: `http.request`, `http.upload`, `http.download`, `ws.send`
- Filesystem: `file.stat`, `file.delete`, `file.copy`
- Device & Timing: `timer.after`, `clipboard.write`, `haptic.impact`
- Cancellation (consumed in `Core`): `effect.cancel`, `effect.cancel_key`

### Host Capabilities v1 (`core/capabilities.mbt`, `core/capabilities_v1.schema.json`)
- Standard device/platform capabilities with typed codegen contracts (`DengCapabilities.generated.{swift,kt}`, `deng-capabilities.generated.d.ts`) and fail-closed `CAPABILITY_UNAVAILABLE` error semantics when unregistered:
  - Secure storage: `secure_storage.get`, `secure_storage.set`, `secure_storage.remove`
  - Permissions: `permission.check`, `permission.request` (bridged to native `AppleSystemPermissions` / `AndroidSystemPermissions`)
  - Streaming HTTP: `http.stream` (SSE across Apple `URLSession.bytes`, Android OkHttp `readUtf8Line`, Web `fetch` + `AbortController`)
  - Device & OS actions: `biometrics.authenticate`, `share.sheet`, `file_picker.pick`, `notifications.schedule`, `notifications.cancel`

### Subscriptions (`core/sub.mbt`)
- `ws` (`sub_websocket`): bi-directional WebSocket frames (`open`, `close`, `error`, JSON frames) with `ws.send`
- `interval` (`sub_interval`): periodic timer ticks (`{ "tick": n }`)
- `network` (`sub_network`): connectivity changes (`{ "online": Bool }`)

---

## 4. Frozen MoonBit Packages (v1.0)

### Core & Foundation (frozen since v0.8)
- `dengui/core`: `AppSpec`, `Core`, `Slice` (`select`, `select_with_wire`), `StepResult`, `Environment`, `Effect` (`with_key`, `with_timeout`, `then_effect`, `effect_sequence`), `UpdateResult`, `Storage`, `scope_update`, `Sub`
- `dengui/bridge`: `register`, `snapshot`, `dispatch`, `resolve`, `set_env`, `debug`
- `dengui/realtime`: `RealtimeConfig`, `RealtimeModel`, `RealtimeEvent`, `realtime_init`, `realtime_update`, `realtime_subscriptions`, `compute_backoff_ms`
- `dengui/testing`: `TestApp` virtual-clock test harness (`assert_settled`, `assert_timeout_settles`, `assert_replay_verified`)
- `dengui/codegen`: `parse_schema`, `emit_swift`, `emit_ts`, `emit_moonbit`, `emit_kotlin`, `parse_capabilities`, `emit_capabilities_swift`, `emit_capabilities_kotlin`, `emit_capabilities_ts`, `SlotViewModelDef`, `emit_slots_moonbit`, `emit_slots_swift`, `emit_slots_kotlin`, `emit_slots_js`, `emit_slots_dts`

### Design Tokens & Localization
- `dengui/tokens`: `parse_tokens`, `audit_tokens`, `audit_token_warnings`, `contrast_ratio`, `relative_luminance`, `composite_over`, `emit_css`, `emit_swift`, `emit_kotlin`, `emit_ts`, `emit_moonbit`
- `dengui/i18n`: `parse_strings`, `audit_strings`, `extract_placeholders`, `emit_apple_lproj`, `emit_xcstrings`, `emit_swift`, `emit_android_res`, `emit_kotlin`, `emit_moonbit`, `emit_ts`

### Navigation & Motion
- `dengui/motion`: `MotionTheme` (`default`, `new`, `read`, `valid`)
- `dengui/navigation`: `Navigation` (`new`, `add_tab`, `select`, `selected`, `push`, `replace`, `update`, `pop`, `back`, `pop_to`, `reset`, `present`, `dismiss`, `open_path`, `current`, `depth`, `can_go_back`, `path`, `projection`), `Entry`, `Change`, `Projection` (`read`, `valid`)

### Semantic UI & Paged Rows
- `dengui/ui`:
  - **Runtime entrypoints**: `app`, `app_with_selector`, `stored_app`, `stored_app_with_selector`
  - **Layout, groups & composition**: `ui_page` (with optional `refresh` / `refreshing`, `toast`, `search`, `focus`, `shortcuts`), `ui_screen`, `ui_section`, `composed_section`, `grid`, `stack`, `compose`, `row`, `column`, `overlay`, `wrap`, `scroll`, `UiScrollAxis`, `text`, `image` (local assets or `https://` URLs), `spacer`, `item`, `weight`, `grow`, `padding`, `padding_edges`, `elevation`, `gradient` (`UiGradient`, `UiGradientStop`, `linear_gradient`, `radial_gradient`, `gradient_stop`), `material` (`UiMaterial`), `custom_slot`, `hero`, `metric_strip`, `empty_state`, `UiMetric`, `responsive`, `navigation`, `destination`, `navigation_rail_width`, `UiLayout` (`measure`, `present_detail`, `present_sheet`, `to_json_value`, `to_json_string`)
  - **Items, icons & graphics**: `ui_button`, `ui_row` (unified display + optional `action`, `accessory`, `disabled`, and `actions`), `text_field` (optional `secure`, `keyboard`, `submit_label`, `on_submit`, `error`), `text_area` (optional `error`), `search_picker` (`UiChoice`, `choice`), `data_table` (`UiTableColumn`, `table_column`, `UiTableRow`, `table_row`, `UiTableSort`, `table_sort`, `UiColumnAlign`, `UiSortDirection`), `UiKeyboard`, `UiSubmitLabel`, `slider`, `date_picker` (`UiDateMode`), `menu`, `progress`, `chart`, `Series`, `UiChartPlane`, `graphic`, `stroke`, `fill`, `dot`, `square_marker`, `svg_icon`, `asset_icon`, `ui_toast` (`UiToast`), `ui_search` (`UiSearch`), `ui_focus` (`UiFocus`), `ui_shortcut` (`UiShortcut`, `UiKeyModifier`), `ui_event`, `ui_dispatch`, `ui_open_sheet`, `UiInput` (`Text`, `Number`, `Date`, `Reorder`, `Sort`), `decode_event`, `decode_input_event` (`$dengui_input`)
  - **Presentation & motion**: `UiStyle`, `UiPalette` (`page`, `surface`, `ink`, `muted`, `accent`), `UiPaint`, `paint`, `UiMotion`, `motion`, `UiMotionFrame`, `UiLabels`
  - **Session, audit & measured lists**: `UiSession`, `audit_safety`, `collect_i18n_keys`, `find_action`, `MeasuredRows`, `RowAnchor`, `RowWindow`, `row_window`
  - **Boundary / optional helpers**: `UiAction::paged_event` is an internal cross-package bridge consumed by `dengui/ui/rows`; `UiScreen::inline_content` supports embedded-shell flattening.
- `dengui/ui/rows`: `source`, `command`

### Headless Driver
- `dengui/ui/driver`: `Driver` (`new`, `command`), `run`, `contrast_pairs`, `ContrastPair`

---

## 5. Frozen `dengui` CLI Subcommands

- `dengui new [--ui] [--name] [--id] [--source] [--dengui-dir] <dir>`: scaffold a standalone app or project from a single `.mbt` file
- `dengui build <web|macos|ios|android|...>`: build deployable host targets from a project or single-file source
- `dengui dev [--project|--source] [--port] [--host] [--open] [--dengui-dir]`: start the incremental Web live-reload dev server (`/__dengui/events`, `/__dengui/status`, `SlotsOnly` `"web_slots"` hot copy)
- `dengui inspect [--project|--source] [--commands|--script|--stdio] [--width|--height|--font-scale|--rtl|--dark|--reduce-motion]`: run the headless driver against a project
- `dengui capture <web|macos|ios|android> [--device-id] [--taps] [--out]`: render one window and report visible control geometry + PNG
- `dengui verify --matrix <file> [--only] [--keep-going] --out <dir>`: verify layout/accessibility assertions across rendered windows
- `dengui drive --port <p> --script <file> [--platform] --out <dir>`: drive a running host `DebugServer`
- `dengui smoke [--binary] [--port]`: run loopback debug server smoke check
- `dengui codegen <schema> [--check] ...`: generate/verify typed event & ViewModel bindings
- `dengui codegen --capabilities <schema> [--check] ...`: generate/verify Host Capabilities v1 Swift/Kotlin/TS contracts
- `dengui codegen --slots <schema> [--check] ...`: generate/verify `CustomSlot` ViewModel (`$values` patch + trigger) MoonBit/Swift/Kotlin/JS/DTS bindings
- `dengui tokens <tokens> [--check|--audit-only] ...`: audit WCAG contrast and emit design tokens
- `dengui i18n <strings> [--check|--audit-only] ...`: audit localization catalogs and emit platform strings
- `dengui link`: generate host bridge manifests/bindings

---

## 6. Security & Safety Contract

- Apple hosts gate `DebugServer` socket binding behind `#if DEBUG || DENGUI_ENABLE_DEBUG_SERVER` (`DENGUI_RELEASE=1` strips socket server code completely at compile time).
- Android hosts gate `DebugServer` behind `BuildConfig.DEBUG` and bind strictly to `127.0.0.1`.
- Release CI checks Apple symbol stripping and runs the [AddressSanitizer audit](../scripts/verify_ffi_asan.sh).
- `UiIcon::valid`, `audit_safety`, and every host renderer reject malformed `svg:` paths (`> 2048` chars, missing `M`/`m`, or unsafe characters) and non-local `asset:` paths (`> 512` chars, leading `/`, `..`, `//`, URL schemes, or query/fragment characters).
- `NodeSpec` images accept safe relative local asset paths or `https://` remote URLs (while `UiIcon::Asset` remains strictly local-only); Web sets `referrerPolicy = "no-referrer"` on `https://` images.

---

## 7. v0.8 → v1.0 Breaking Changes & Migration Guide

### Breaking Changes
1. **`UiStatus` removed (`dengui/ui`)**:
   - The unused `UiStatus` struct and JSON helpers (`from_json_value` / `to_json_value`) were removed.
   - **Migration**: Use `UiBanner` (or `@ui.ui_row(..., tone=...)`) instead.
2. **`UiStyle.rings` removed (`dengui/ui` & wire JSON)**:
   - Removed the demo-specific `rings : Bool` field from `UiStyle` (and `"rings"` from the serialized `"style"` JSON object and host renderers).
   - **Migration**: Remove `rings: true` / `rings: false` from `UiStyle` struct literals. For decorative hero vector accents or rings, compose `@ui.graphic` inside `@ui.overlay` / `@ui.compose`.
3. **`UiItem::Hero`, `MetricStrip`, and `EmptyState` removed from wire protocol**:
   - Removed `Hero`, `MetricStrip`, `EmptyState`, and `UiHeroItem` from `UiItem` & wire codecs.
   - **Migration**: Use pure MoonBit composition helpers `@ui.hero`, `@ui.metric_strip`, and `@ui.empty_state` in `ui/patterns.mbt` returning `NodeSpec`, mounted via `@ui.composed_section` (supported in both screens and `UiSheet`s).
4. **`UiItem::ActionRow` merged into unified `UiItem::Row` (`avatar_seed` removed)**:
   - Removed `UiItem::ActionRow` (`@ui.ui_action_row`) and `avatar_seed`.
   - **Migration**: Use `@ui.ui_row(..., action?=..., accessory=..., disabled=..., actions=...)`. Interactive rows carry `Some(action)` plus optional secondary `actions : Array[UiButton]`.
5. **`UiPalette` simplified to 5 semantic colors**:
   - Removed `hero`, `on_hero`, and `highlight` from `UiPalette`; kept `page`, `surface`, `ink`, `muted`, `accent`.
   - **Migration**: Remove `hero`, `on_hero`, `highlight` fields from `UiPalette` literals and use `accent` or explicit `UiPaint` on `NodeSpec` nodes.
6. **Unified value-input decoding (`UiInput` & `$dengui_input`)**:
   - Replaced `on_edit`, `on_edit_area`, `decode_form_event`, and separate `$dengui_text` / `$dengui_text_area` wire envelopes with `UiInput` (`Text(String)` | `Number(Double)` | `Date(String)`), `on_input`, `decode_input_event`, and `{"$dengui_input":{"id":...,"kind":"text"|"text_area"|"slider"|"date","value":...}}`.
   - **Migration**: Handle `(id, input : UiInput)` in `on_input` / `decode_input_event`.

### Additive Enhancements
- Added `UiIcon::Svg(String)` (`@ui.svg_icon`) and `UiIcon::Asset(String)` (`@ui.asset_icon`).
- Added `UiLayout` route/motion projection fields (`route`, `allows_exit`, `motion_theme`), mirrored across Apple, Android, and Web hosts (`deng-navigation.mjs`).
- Added streaming wire encoders `@core.Slice::select_with_wire`, `UiScreen::to_json_string`, and `UiLayout::to_json_string`.
- Added SwiftUI-aligned composition primitives (`wrap`, `scroll`, proportional `weight` `0..12`, 4-edge logical `padding_edges`, `elevation` `0..3`, `https://` images in `NodeSpec`, `composed_section` in sheets), semantic controls (`slider`, `date_picker` with `UiDateMode`, `menu`), and interaction modifiers (`Row.actions` and page `refresh` / `refreshing`).
- Added patch-aware slice evaluation (`SlicePatch`, `@core.Slice::select_with_patch`), `UiLayout::diff_values_patch`, `UiScreen::apply_values_patch` / `UiLayout::apply_values_patch`, `{"$values": {...}}` support in `UiSession::present_json` and all 3 hosts (Web DOM slot patching, Apple `@Observable` `DengSlotCell`s + `DengScreenBox`, Android `DengSlotStore` + `LocalDengSlots`), 32 ms throttled local-first `Slider` sync, and public host `view_slices` helpers (`DenguiApplication.slice(_:initial:)`, `DenguiApplication.dispatchJSON(_:)`, `rememberDengSlice`).
- Added automatic per-route vertical scroll preservation and restoration keyed by `route.path` tail and pruned by `route.retained` across Apple (`DengRouteScrollMemory` on iOS/macOS), Android (`rememberDengVisit(screen.route) { LazyListState() }` in semantic lists), and Web (`createRouteScrollMemory` in `deng-navigation.mjs` / `deng-semantic.js`).
- Added node/text gradients (`UiGradient`, `UiGradientStop`, `linear_gradient`, `radial_gradient`, `gradient_stop`, `UiNode::background_gradient`, `text(..., gradient?=)`), semantic backdrop materials (`UiMaterial`: `Thin`, `Regular`, `Thick`, `UiNode::material`), dark-mode elevation hairline polish, and remote image loading/error fallback states across Apple, Android, and Web hosts.
- Added `@ui.custom_slot(id, slice, fallback, ratio~=)` for embedding host-native `view_slices` widgets inside `NodeSpec` compositions (`DengCustomSlot` / `DenguiView(..., customSlot:)` on Apple, `DengSemanticScreen(..., customSlot =)` on Android, `mountSemantic(..., { renderCustomSlot })` on Web) and `@ui.ui_toast` / `ui_page(..., toast?=)` transient toast overlays with `UiSession` targets (`toast_action`, `$toast_dismiss`).
- Added page-level search bar (`UiSearch`, `@ui.ui_search`, `ui_page(..., search?=)` with `$dengui_input` `"text"` & optional `$search_submit`), tokenized programmatic focus (`UiFocus`, `@ui.ui_focus`, `ui_page(..., focus?=)`), and cross-platform declarative keyboard shortcuts (`UiKeyModifier`, `UiShortcut`, `@ui.ui_shortcut`, `ui_page(..., shortcuts?=)`) across MoonBit Core (`UiSession` + streaming codecs + `$values` safety), Apple SwiftUI, Android Jetpack Compose, and Web.
- Added developer-experience (DX) tooling and hybrid native-view parity: `dengui dev` live-reload Web dev server, optional `dengui.json` `"web_slots"` manifest field wired into `dengui build web` and `dengui dev`, Android `DenguiView(..., customSlot =)` parameter parity, multi-host `demos/hybrid_wave/` showcase, and `docs/hybrid-custom-slot.md`.
- Added production form enhancements (`TextField` `secure`, `keyboard` / `UiKeyboard`, `submit_label` / `UiSubmitLabel`, `on_submit` / `<id>.$submit`, `error` / `<id>.$error`; `TextArea` `error`) and searchable picker (`SearchPicker`, `UiChoice`, `@ui.search_picker`, `@ui.choice`, `$dengui_input` `"choice"`, `$values` selection/error slot patching) across MoonBit Core, Web, Apple SwiftUI, and Android Jetpack Compose.
- Added advanced list interactions: sticky section headers (`UiSection.sticky_header`), drag-to-reorder sections (`UiSection.reorderable`, `UiInput::Reorder`, `$dengui_input` `"reorder"`), and structured data tables (`UiItem::Table`, `@ui.data_table`, `UiTableColumn`, `UiTableRow`, `UiTableSort`, `UiColumnAlign`, `UiSortDirection`, `UiInput::Sort`, `$dengui_input` `"sort"`) across MoonBit Core, Web, Apple SwiftUI, and Android Jetpack Compose.
- Added Host Capabilities v1 (`core/capabilities_v1.schema.json`, `dengui codegen --capabilities`, system permission bridges, SSE `http.stream`, biometrics/share/file_picker/notifications contracts) and `CustomSlot` ViewModel codegen (`SlotViewModelDef`, `dengui codegen --slots`, flat scalar/enum/trigger `$values` patching across Apple, Android, and Web).
