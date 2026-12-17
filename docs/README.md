# Dengui documentation

[Quick start](../README.md#quick-start) · [Complete counter](../README.md#a-complete-single-file-app) · [Build requirements](./projects.md#build-outputs) · [Release status](./roadmap-v1.md)

## Architecture layers and host modes

Dengui splits every application into three layers:

1. **Pure state & logic** (`dengui/core`, `dengui/navigation`, `dengui/realtime`, `dengui/i18n`): reducer, effects, subscriptions, and pure route stacks.
2. **Semantic IR & shared tokens** (`dengui/ui`, `dengui/motion`, `dengui/tokens`): screens, compositions, charts, entry reveal (`UiMotion`), and portable native motion tokens (`MotionTheme`).
3. **Two host integration modes** sharing the same core, charts, forms, and route motion:
   - **Full Page (`@ui.ui_page` + `@ui.compose`)**: Dengui owns page scrolling, adaptive chrome, sheets/split panes, and optional paired route transitions (`route`, `motion_theme`). Runs across Web, macOS, iOS, Android, and the headless driver.
   - **Embedded Shell (`UiScreen::inline_content` + `DengRouteScrollView`/`DengRouteViewport`)**: An existing iOS or Android app owns the outer navigation shell while embedding flat Dengui semantic blocks and sharing the same route projection and motion theme.

| Capability | Web | macOS | iOS | Android | Headless (`UiSession`) |
| --- | --- | --- | --- | --- | --- |
| Semantic pages, forms, charts & `@ui.compose` | Yes | Yes | Yes | Yes | Yes |
| Local reveal (`UiMotion::sample`) | Yes | Yes | Yes | Yes | Yes |
| Paired route transitions (`DengRouteScrollView`/`Viewport` & Web motion) | Page & tab transitions | Fallback (`ScrollView` transition) | Yes (+ card/artwork) | Yes (+ card/artwork) | Route state via `navigation` |

## Build an application

| I want to… | Guide | Working source |
| --- | --- | --- |
| Keep each tab's place | [Typed navigation and guarded links](../navigation/README.mbt.md) | [Tab, sheet and restoration tests](../navigation/navigation_test.mbt) |
| Share portable motion tokens | [Motion theme](../motion/README.mbt.md) and [route transitions](./semantic-ui.md#route-and-card-transitions) | [iOS viewport](../hosts/apple/DengMotion.swift) and [Compose modifier](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengRouteMotion.kt) |
| Start with one file | [Preview, build and create a project](./projects.md#single-file-apps) | [Navigation and editing](../ui/driver/fixtures/navigation/navigation.mbt) |
| Share a layout and animations | [Responsive grids, motion and reduced motion](./semantic-ui.md#adaptive-groups-and-transitions) | [Reading Journal](../demos/reading/reading.mbt) |
| Share sections inside a native scroll view | [Inline content](./semantic-ui.md#inline-content) | [One screen and two hosts](../ui/inline_test.mbt) |
| Keep a selection across rotation | [Sheet and split-pane detail](./semantic-ui.md#open-details-from-any-row) | [Inbox](../ui/driver/fixtures/detail.mbt) |
| Edit and restore a draft | [Text, slider & date input](../ui/README.mbt.md) and [versioned records](../core/README.mbt.md#store-part-of-a-model) | [Editor](../ui/driver/fixtures/storage/storage.mbt) |
| Build expressive layouts & menus | [Responsive composition](./semantic-ui.md#compose-a-responsive-section) (`wrap`, `scroll`, `weight`, `elevation`, `composed_section` in sheets) and [menus, row actions & pull-to-refresh](./semantic-ui.md#sliders-date-pickers-menus-row-actions--pull-to-refresh) | [Patterns](../ui/patterns.mbt) |
| Embed native canvases (`CustomSlot` + `view_slices`) | [Hybrid CustomSlot guide](./hybrid-custom-slot.md) (`@ui.custom_slot`, `web_slots`, Apple/Android `DenguiView`, `dengui dev`) | [Hybrid Wave](../demos/hybrid_wave/wave.mbt) |
| Browse large collections | [Paged lists](./semantic-ui.md#paged-lists-on-a-page) and [wrapping text](./semantic-ui.md#wrapping-content) | [Orders](../demos/gui_bench/catalog/catalog.mbt) |
| Draw and animate data | [Progress, charts and paths](./semantic-ui.md#progress) | [Graphics](../ui/driver/fixtures/graphics/graphics.mbt) |
| Translate and theme the UI | [Localization and right-to-left text](./i18n.md) and [design tokens](./design-tokens.md) | [Strings](../i18n/kitchen_sink_strings.json) and [palette](../tokens/kitchen_sink_tokens.json) |
| Add a screen to an existing product | [Embedding](./projects.md#embed-the-same-screen-in-an-existing-app) and [native controls](./semantic-ui.md#primitive-mapping) | [Apple](../hosts/apple/DengSemanticUI.swift), [Android](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DenguiView.kt), [Web](../hosts/web/app.js) |

## Test an application

1. [Inspect a flow](./projects.md#inspect-or-replay-a-flow) with the CLI or
   [run a MoonBit test](../ui/driver/README.mbt.md). Use stable IDs and
   revisions to find a control and operate it.
2. [Simulate a service](./agent-native-v2.md#simulating-a-service),
   [advance time](./agent-native-v2.md#virtual-time) or
   [restart the application](./agent-native-v2.md#cold-restart) in memory.
3. [Verify several windows](./projects.md#verify-several-windows) to check
   rendered controls, insets and hit targets. Use a real host for keyboard
   input, accessibility, text wrapping and final motion quality.

## Work on the framework

- [Architecture](./architecture-v2.md) describes the reducer, host boundary and wire format.
- [Incremental slices](../core/README.mbt.md) explains how to skip unaffected views and keep row sources stable.
- [API and ABI compatibility (v1.0)](./api-freeze-v1.md) lists the frozen v1.0 interfaces and v0.8 migration notes (see also [v0.8 RC](./api-freeze-v0.8.md)).
- [Development checks](./development.md) covers tests, generated files, host builds and native memory checks.
- [Core measurements](./benchmarks-v0.8.md) and [GUI workloads](./gui-bench.md) separate pure MoonBit costs from rendered results. The external comparisons use [Web](./gui-bench.md#web-orders), [Android](./gui-bench.md#android-orders) and [iOS](./gui-bench.md#ios-orders) orders.
- [Road to 1.0](./roadmap-v1.md) tracks remaining validation and release work.
