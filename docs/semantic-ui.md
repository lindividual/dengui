# Semantic UI in MoonBit

Start with [a standalone application](./projects.md) for a fresh project.
The generated project uses `@ui.app` and a single MoonBit page.

For independent tab stacks, sheets, validated links and native Back, see
[typed navigation](../navigation/README.mbt.md). Adaptive navigation below
controls the layout of destination selectors.

| Build | References |
| --- | --- |
| A responsive page | [Shared appearance](#shared-appearance-native-interaction), [navigation](#adaptive-navigation), [groups and transitions](#adaptive-groups-and-transitions) |
| A collection | [Indexed sources](#paged-lists-on-a-page), [detail presentation](#open-details-from-any-row), [paged sheets](#paged-sheets) |
| A form | [Typed events](#typed-events), [control labels](#style-buttons-toggles-and-pickers), [controlled inputs](#controlled-text-fields), [draft recovery](../ui/README.mbt.md#save-a-draft-across-restarts) |
| An automated check | [Commands](#headless-and-web-commands), [motion frames](#inspecting-a-motion-frame), [rendered windows](./projects.md#verify-several-windows) |

## Component design principle

**Declare meaning once. Let the host provide a default appearance and let
the application progressively take control of presentation.**

1. Describe identity, labels, state, available actions and accessibility in
   MoonBit. The reducer decides whether an action changes the model.
2. Supply an adaptive default. A style can change placement and appearance
   without changing the action, selection, or identity of a control.
3. When presets are insufficient, let the application compose the original
   controls into its own view. Keep validation, disabled states, focus,
   keyboard operation and accessibility attached to those controls.
   Resizing or restyling must never synthesize user actions.

Navigation, buttons, toggles, pickers and action rows follow this principle. Apply it
when evolving progress indicators and charts, too.
For example, changing a destination from a bottom bar item to a sidebar
item preserves its ID and event. A theme switch beside it remains a regular
button and cannot become the selected destination.

## Run one screen on four platforms

The [Reading Journal](../demos/reading/reading.mbt) emits a `journal` slice from a pure MoonBit reducer.
Try logging pages, changing the goal, opening history and cancelling a reset.
Entries live in an immutable MoonBit vector. The sample uses `@reading.runtime()` to support random access to every history entry. The standalone `@reading.spec()` keeps a 20-row preview for hosts without a row provider.
Web, macOS, iOS and Android consume the same MoonBit page. The first two cards share a grid and up to three recent entries appear below it at full width. The app defines this composition once in [layout](../demos/reading/reading.mbt). Native hosts own control behavior, text measurement, safe areas and modal presentation.

The [window checks](../demos/reading/windows.json) run the same log and
toggle actions in each host. With the [CLI and test devices](./projects.md#verify-several-windows)
available, run these commands at the SDK root.

```sh
"$DENGUI" inspect --project demos/reading --width 390 --font-scale 1.5 --reduce-motion
"$DENGUI" verify --project demos/reading --matrix demos/reading/windows.json
```

![One entry and the same controls in Chrome, iOS, Android, macOS and iPadOS](./assets/reading-layout.png)

Run these commands from the repository root with the relevant platform SDK installed.

| Host | Command | Output |
| --- | --- | --- |
| Web | `moon run hosts/web/build-reading.mbtx` | Open `dist/web/reading.html` offline or serve `dist/web/reading/` |
| macOS 14+ with Xcode | `moon run hosts/macos/build-reading.mbtx` | `open "dist/mac/Reading Journal.app"` |
| iOS 17+ simulator on Apple Silicon | `moon run hosts/ios/build-reading.mbtx` | `dist/ios-reading/reading.app` |
| Android | `./hosts/android/build.sh --entry demos/reading/app --abi arm64-v8a build` | `dist/android/reading.apk` for the selected ABI |

iOS and macOS share the [SwiftUI entry point](../hosts/apple/Examples/ReadingApp.swift) and observe a typed `SliceBox`. The [Compose host](../hosts/android/app/src/semantic/java/ai/dengui/compose/MainActivity.kt) collects a typed `StateFlow`. Both reset to their initial value on slice removal.
The [DOM host](../hosts/web/deng-semantic.js) subscribes with `mountSemantic(root, core, key, options)`. It reuses unchanged rows, restores keyboard focus and uses native dialogs, a switch and a select. It accepts `resolveText(key, args)`, `avatar` and `onError` hooks.
For passive rows an optional `renderRow(item, text)` hook may return a DOM
element or defer to the built-in renderer by returning `null`. Use
`text(item.title)` to resolve labels. Return only trusted destinations for
links. Action rows and editable fields keep their usual session bindings.
The [website host](../website/public/app.js) uses this hook for anchors,
images and code blocks. Each section exposes its ID as `data-du-section`. Call `destroy()` to unsubscribe. The extra JS module wraps `UiSession` independently of the app's six exported bridge functions.

### Language and text direction

All hosts forward the language tag to `env.locale`. SwiftUI keeps the
script and region, Compose reads the first configured locale and Web uses
the document language with a browser fallback. A shared view can resolve
[typed catalog messages](./i18n.md#typed-messages-in-one-shared-view)
and emit `Literal` values. Existing apps can continue resolving `Key`
values with the native resolver. Keep section and action IDs stable
when the text changes. The host applies the writing direction. Order
cards from leading to trailing and use logical safe insets on both sides.

### Apple window and environment

Apply [`.dengHost(core)`](../hosts/apple/DengCore.swift) once to the SwiftUI root. It starts the runtime and supplies the content size in points, display and font scales, color scheme, reduced motion preference, language and scene phase to MoonBit. These values update when the window or preferences change. A change to journal data alone does not trigger another environment update.

When embedding `DenguiView`, keep a single `DenguiApplication` for the
process. The [standalone app](../hosts/apple/App/DenguiApp.swift) calls
`app.start()` during initialization to populate the slice before window
creation. Startup is idempotent. Leave it to the first mount when
effects should start only once the view appears. Window dimensions and
accessibility preferences arrive when the root attaches.

The Mac build creates an ad hoc signed app for the local architecture. Resize its window to see the same cards switch columns. Open History and press Escape to return to the journal. The app keeps progress in memory until it quits.

For a multi-tab showcase combining `@navigation.Navigation`, `@motion.MotionTheme` presets, interactive dual-axis monotone charts, split/sheet details, and custom SVG icons, see the [Pulse demo](../demos/pulse/pulse.mbt) and its [window matrix](../demos/pulse/windows.json):

```sh
"$DENGUI" build web --project demos/pulse --out dist/pulse-web
"$DENGUI" build macos --project demos/pulse --out dist/pulse-macos
"$DENGUI" verify --project demos/pulse --matrix demos/pulse/windows.json
```

![Reading Journal in a macOS window at the two-column breakpoint in dark mode](./assets/reading-macos.png)

### Updating controls and releasing subscriptions

In SwiftUI cards and native list sections, [the renderer](../hosts/apple/DengSemanticUI.swift) can reuse a picker, toggle, button, banner, plain row or action row when its item, resolved labels, palette and action channel are unchanged. It compares translated text along with each key's arguments, including option labels, badges and the default retry label. Actions are part of item equality. A button with the same label and a new payload updates. Events go through the current screen's confirmation handler. Host avatars, animated values and independently paged cells keep their own render paths.

For custom window tests, compile the SwiftUI renderer with `-D DENGUI_SEMANTIC_PROBE`. On the main actor, `DengSemanticProbe.rowBodies` counts row evaluations by identity, `transitions` reports the latest structural transaction by first row ID, and `pageReads` counts requests reaching the provider. The counters are process-wide. Clear them between cases. The optional macOS `DengControlFrame.Marker` views expose control frames to in-process tests. Omit this flag for production or timing runs.

On Android, keep a reference to the result of `core.sliceFlow(key)` or collect it while the screen is visible. The [core](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengCore.kt) weakly tracks these raw flows. Released entries are pruned on later requests and slice updates. A new subscription starts from the current snapshot, including a change or removal being delivered synchronously. Calling `close()` clears the registry. The [flow tests](../hosts/android/dengui-android/src/test/java/ai/dengui/android/DengCoreSliceFlowTest.kt) cover transient keys, retained collectors and registration during delivery.

The [Compose renderer](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticUI.kt) compares action payloads by JSON value. Object key order can change. Array order, field presence, value type, confirmation and sheet actions still matter. Supply read-only snapshots, including the nested `JSONObject` of each event. To change a payload, publish a new snapshot. A reused control calls the current action handler. A change of text resolver still updates labels.

### Measuring an Android window

Any Activity using the Android library can collect [DengFrameTrace](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengFrameTrace.kt). Start on the main thread once the window is attached. Close on the main thread at the end of the measurement or on teardown. Closing twice is safe.

```kotlin
val trace = DengFrameTrace.start(window, capacity = 1024)
// Let the UI run. In a later main-thread callback, stop collection.
trace.close()
val measurements = trace.report()
```

The listener stores 12 longs per frame. Capacity ranges from 1 to 65,536 frames and defaults to 1,024. Only `report()` builds JSON and it may run on a worker after closing. Check `dropped` for missed Android notifications and `overflow` for frames beyond capacity. The trace stays local. No listener is installed until the app calls `start`.

Align app events with `(System.nanoTime() - trace.originNanos) / 1e6`. Each `frames` row contains intended vsync relative to the origin, total duration, layout, drawing and deadline in milliseconds. Each `phases` array shares the frame index. Android versions before API 31 use `-1` for the deadline and JSON null for GPU time. Divide process-wide `processCpuMs` by monotonic `elapsedMs` for average CPU cores used. See [the window comparison](./gui-bench.md#android-window-phases) for interpretation.

## Inline content

Use [`UiScreen::inline_content`](../ui/inline.mbt) when an existing SwiftUI
or Compose view owns the navigation, scroll position and platform controls.
For example, a native camera preview and a shared form can use one scroll
view. The form is still a regular semantic screen. Supply the same value to
`UiSession.present_json` for headless interaction tests.

```mbt
let screen = @ui.ui_screen("note", Literal("Note"), [
  @ui.ui_section("actions", [
    Button(@ui.ui_button("send", Literal("Send"), @ui.ui_event("send"))),
  ]),
])
let content = screen.inline_content(
  items={ "send": "primary" },
  wrap=["actions"],
)
```

Emit the `Ok` value as a named slice. Handle `Err` as a projection failure.
Section and item variants are short names for local styles, keyed by stable
IDs. `wrap` lists the sections that may put their children on the same line
when space allows. Keep `inline_content` flat: use `@ui.compose` for
cross-platform declarative layouts, and render a regular `@ui.ui_page` if the
content needs sheets, navigation, route projections or a row provider.

* [SwiftUI](../hosts/apple/DengInlineContent.swift) decodes the slice as
  `DengInlinePage`. Put `DengInlineContent(page, dispatchJSON: send)` in
  the parent stack. The closure receives an encoded event string. Return
  `nil` from the optional `control` renderer for the stock row.
* [Compose](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengInlineContent.kt)
  decodes with `DengInlinePage.fromJson(value)`. Call
  `DengInlineContent(page, dispatch = send)` with a `JSONObject` callback.
  Invoke the supplied `fallback()` for unrecognized variants.
* A custom `section` decorates its child content. A custom `control` uses
  the resolved label, disabled state, values and activation closure from
  `DengInlineControl`. Render every supported state, preserve accessibility
  semantics and invoke that closure to respect the original confirmation.
  The host should only accept a new event for the current screen revision.

The [shared fixture](../ui/__snapshot__/inline.json) exercises the default
wire format on [Apple](../hosts/apple/Tests/DenguiAppleTests/InlineTests.swift)
and [Android](../hosts/android/dengui-android/src/test/java/ai/dengui/android/DengInlineTest.kt).
The Web renderer and headless session use the base screen and ignore local
style names.

## Paged lists on a page

Declare `@ui.ui_page(..., rows="orders")` and register the same slice
key with `@ui.app(..., slices={ "orders": @rows.source(...) })`. The
[complete client](../demos/gui_bench/catalog/catalog.mbt) uses
`@ui.ui_row` for read-only content and `@ui.ui_row(..., action=...)` for
selectable records. The screen stores the key and optional selected ID. The source describes its
count and generation separately. Keep the selected source key immutable
and include everything its row labels, states and actions depend on.

| iOS | Android | Web | macOS |
| --- | --- | --- | --- |
| ![Orders on iPhone](./assets/catalog-ios.png) | ![Orders in Compose](./assets/catalog-android.png) | ![Orders in Chrome](./assets/catalog-web.png) | ![Orders on macOS](./assets/catalog-macos.png) |

The title, grid and list share one scrolling surface. SwiftUI uses a
lazy stack, Compose uses a single LazyColumn and the browser measures
wrapped rows relative to the scrolling header. Embedded Web apps can set
`--du-viewport-height` on the parent instead of using the default `100dvh`.
Changing the header height preserves the visible row after the header
scrolls away. Changing the order invalidates action references.

A page can have both `rows` and `sheet_rows`. During a modal interaction
the agent can only query the foreground sheet's source. No sheet source
means no active rows. A pending confirmation hides both. Dismissal
restores the page source without destroying its scroll container.
With two visible panes the agent can also address the page source by
its explicit `key`, even if the detail contains no list.

Styled sheets use the same colors, card shape, row spacing and button
layout as an inline detail. The native navigation bar and swipe dismissal
on iOS, attached Mac sheet, Android bottom sheet and browser dialog keep
their platform behavior. The [window checks](./projects.md#verify-several-windows)
verify the active sheet ID, split state and available controls.

## Open details from any row

The [single-file inbox](../ui/driver/fixtures/detail.mbt) binds a million
actions. Its model stores a selection. Each action dispatches `Open(i)`.
The view builds one detail and lets [`present_detail`](../ui/layout.mbt)
place it beside the page or in a native sheet.

```moonbit
let page = @ui.ui_page("inbox", Literal("Inbox"), groups,
  rows="messages", selected_row?=m.selected.map(i => "message-\{i}"))
guard m.selected is Some(i) else { return page }
page.present_detail(
  { id: "detail-\{i}", title: Literal("Message \{i + 1}"), sections: actions },
  env~,
  on_dismiss=Close(i),
  rows="lines",
)
```

Pass the `Environment` from `view`. MoonBit decides whether two equal
panes fit in the safe width. At normal text size each pane needs the
minimum column width plus its own leading and trailing insets. With the
default style, the breakpoint is `2 × (360 + 2 × 16) + 20 = 804`.
Larger text multiplies the content minimum by the font scale. Set
`min_column` to override it for this detail. If a pane would need more
than `max_width` or the window size is unknown, the detail uses a sheet.
For a permanently modal task use `page.present_sheet` without `env`.

| iPad mini | Android |
| --- | --- |
| ![iPad landscape with the second message selected](./assets/detail-ipad.png) | ![Android in landscape with the same selection](./assets/detail-android.png) |
| macOS | Web |
| ![Mac at 804 points](./assets/detail-macos.png) | ![Chrome at 804 CSS pixels](./assets/detail-web.png) |

The [same iPad in portrait](./assets/detail-compact.png) shows the native
modal. The two panes have independent scroll containers. Reflow keeps
the selected record and sends no dismissal event. Use unique control IDs
across both panes. Set `selected_row` to a stable page row ID to update
the visible and accessible selection without changing the row generation.
No host searches the data set for a selected item outside its window.

Give each presentation a stable ID tied to its record. A platform dismissal
or an agent's `dismiss` sends `Close(i)`. A save button with
`@ui.ui_event(Save(i), dismiss_sheet=true)` sends only `Save(i)`. Handle both
events by clearing the selection if the record is still current. Use the
record ID instead of its index for reorderable data. The optional `rows`
names a second source keyed by that selection. Ordinary section buttons can
still use `ui_open_sheet` for static sheets.

The [driver script](../ui/driver/fixtures/detail.steps.json) opens the last
row, checks its child rows, crosses the 804-unit breakpoint, changes selection
from the page, returns to a sheet and checks dismissal and save separately.

```sh
SOURCE=ui/driver/fixtures/detail.mbt
"$DENGUI" inspect --source "$SOURCE" --script ui/driver/fixtures/detail.steps.json
"$DENGUI" capture web --source "$SOURCE" --width 804 --height 710 --taps '["message-3","message-1"]'
"$DENGUI" build android --source "$SOURCE"
"$ANDROID_HOME/platform-tools/adb" -s "$ANDROID_SERIAL" install -r \
  dist/org.dengui.preview.pdetail/android/org.dengui.preview.pdetail.apk
moon run hosts/android/test-reading.mbtx detail
moon run hosts/android/test-reading.mbtx split
```

The Android [rotation test](../hosts/android/test-reading.mbtx) needs a
disposable emulator with auto-rotate enabled and a safe landscape width
of at least 804 dp. The recorded phone used 1080 × 2400 at 420 dpi.
For iOS, build the same source with `build ios` and install
`dist/org.dengui.preview.pdetail/ios/org.dengui.preview.pdetail.app`.
In [catalog-tests.yml](../hosts/ios/catalog-tests.yml) run
[`Detail`](../hosts/ios/DetailUITests.swift) on an iPhone and
[`Split`](../hosts/ios/SplitUITests.swift) on a full-screen iPad mini
with default text size.

## Paged sheets

Open History in an empty journal and select **Try 3,000 sample entries**. Tap an entry to bookmark it. Tapping it again clears the mark. Undo removes the latest entry and clears the bookmark if it belonged to that entry. On Web append `#sample-history/2999` to the offline URL for the example below.

![The same bookmarked entry in a Web dialog, iPhone sheet and Android bottom sheet](./assets/reading-history.png)

The [page](../demos/reading/reading.mbt) declares the mapping once. In this example `history` is the sheet ID and `entries` is a named [row source](../core/rows.mbt). The runtime uses the source starting with the first entry. The sheet contains its controls, a status label and the source key. A closed sheet costs no history row reads. The root shows the three latest entries. The standalone `@reading.spec()` preview still works without a row provider and includes up to 20 read-only entries inline. Import `dengui/ui/rows` as `@rows` in the application package.

SwiftUI ties each page subscription to the presenting screen's active sheet, source key and provider identity. Dismissal or replacement drops the cached pages and disconnects the descriptor even if a native list retains its cells. A retained cell cannot load or activate a row after closure. The [lifecycle tests](../hosts/apple/Tests/DenguiAppleTests/SemanticLifecycleTests.swift) use an inventory provider to check these guarantees across concurrent presentations.

```mbt
let page = @ui.ui_page("journal", Literal("Reading journal"), groups,
  sheets=[history], sheet_rows={ "history": "entries" })
let runtime = @core.Core::with_slices(spec, {
  "entries": @rows.source(
    fn(model, _) { (model.history, model.bookmark) },
    count=fn(key) { key.0.length() },
    item=fn(key, i) { bookmark_row(key.0, key.1, i) },
  ),
})
```

[`@rows.source`](../ui/rows/rows.mbt) accepts named `Row` items (interactive when `action` is set). Give each record a stable ID. Include all display and action dependencies in the immutable selection key. An action must dispatch an event and may require confirmation. Use a [selection event](#open-details-from-any-row) to open details. Direct sheet commands belong in ordinary sections. An invalid item rejects its page when first read. The library does not enumerate the entire source to check for duplicate IDs.

The source replaces the business event in every paged action with a reference containing the key, generation, zero-based index and ID. The core checks that reference against the current projection at dispatch, including the enabled state. Each action must be dispatched individually. A reference can remain valid while the data is unchanged. It is scoped to the runtime and does not serve as a one-use authorization. Use the session revision for one-use UI commands. Read commands leave both revisions unchanged.

Pass `rowProvider: core` to the [SwiftUI view](../hosts/apple/Examples/ReadingApp.swift) or `rowProvider = core` to the [Compose screen](../hosts/android/app/src/semantic/java/ai/dengui/compose/MainActivity.kt). SwiftUI List and Compose LazyColumn perform native text measurement and scrolling. Each native binding holds at most four 16-item pages per active list, checks the generation and verifies the page shape before caching it. A new generation replaces cached pages. Native reads send a fixed, read-only `slice_page` request over the existing in-process ABI without starting a debug server. The Web host uses the optional `deng_rows` export and [measured rows](#wrapping-content).

### Confirming a paged action

Declare the dialog on the MoonBit action. The [inventory projection](../ui/rows/confirmation_test.mbt) uses the same interactive `Row` on SwiftUI, Compose, Web and in a headless session. A destructive tone requires a destructive dialog. Both the title and accept label must contain text or a nonblank translation key.

```mbt
let action = @ui.ui_event(RemovePart(part.id), confirm={
  title: Literal("Remove " + part.name + "?"),
  body: None,
  confirm_label: Literal("Remove"),
  cancel_label: Some(Literal("Keep")),
  destructive: true,
})
```

Opening the dialog leaves application state unchanged. Accepting reads one row again, bypassing the page cache, and compares its address, enabled state and confirmation before dispatch. Cancelling requires no row read. A new generation invalidates the old target even if the item in that slot has the same ID. The [shared fixture](../ui/rows/__snapshot__/inventory.json) exercises disabled rows, cancellation and acceptance independently of Reader data.

On Web, a screen and its list receive a single snapshot per step.
The renderer rereads the measured window on a generation change. It
can retain an unchanged, ordinary control at the same index only after
validating its new row address. Confirmation buttons and custom content
are rebuilt. Linked builds transfer detached rows directly. Existing
bundles keep the JSON interface. See the [browser results](./gui-bench.md#web-orders).

For a headless host, route both activation and acceptance through `@rows.command`. If a confirmation read fails, the session preserves the dialog and revision. Use `cancel` and query the updated list before trying a new action. The mounted Web host dispatches successful replies itself. Keep application authorization and domain invariants in application code. A raw core dispatch does not present dialogs.

SwiftUI uses a native alert when an explicit cancel label is supplied. This preserves actions such as **Keep** on systems where a confirmation popover omits the cancel button. The default presentation remains `confirmationDialog`. Compose uses `AlertDialog` and Web uses a modal `dialog` with initial focus on cancel.

The iOS UI test target and the Web conformance test load the inventory fixture automatically. To run it separately on Android, use the commands below after provisioning the repository's Gradle distribution and setting `ANDROID_HOME` and `ANDROID_SERIAL` for a test emulator.

```sh
DENGUI_ANDROID_EXAMPLE=inventory _build/gradle-dist/gradle-8.13/bin/gradle -p hosts/android :app:assembleDebug
"$ANDROID_HOME/platform-tools/adb" -s "$ANDROID_SERIAL" install -r hosts/android/app/build/outputs/apk/debug/app-debug.apk
moon run hosts/android/test-reading.mbtx inventory
```

The [Android fixture host](../hosts/android/app/src/inventory/java/ai/dengui/compose/MainActivity.kt) implements `DengRowProvider` without a native library. For a custom provider, keep `sliceFlow(key)` current with a count and generation and return the requested page from `readRows`. Change the generation whenever content, order, actions or availability change. The standard `DengCore` implements this interface.

### Checking first-page work

On 2026-12-13 the iPhone 17 simulator and Android API 36 emulator each requested one 16-row page when opening the sample. The Web test requested 12 rows in each of five 900 px tall viewports from 320 to 1024 px wide. These counts cover history reads after the initial step. They exclude the three inline recent entries and the cost of generating the sample vector. Native devices and text sizes can change prefetch behavior.

- In a graphical macOS session, run `moon run hosts/macos/build-reading.mbtx test`. The [window test](../hosts/macos/ReadingWindowTests.swift) launches a separate test bundle, clicks controls and checks the frames at 340, 390, 771, 772 and 940 points. It verifies the environment, preserves progress across resizes, bookmarks an entry, undoes the last entry and dismisses History with Escape. Captures and logs go to `dist/mac-test/`.
- With the iOS app built and an iPhone simulator booted, run `moon run hosts/ios/test-reading.mbtx`. Set `DENGUI_SIMULATOR_UDID` to select a device. The probe installs the sample, relaunches it with `--sample-history --trace-rows`, checks that the first page was read and at most four pages were requested during startup, and saves `dist/ios-reading/history.png`.
- On an Android test emulator with the debug APK installed, set `ANDROID_SERIAL` to its serial and run `moon run hosts/android/test-reading.mbtx`. The [probe](../hosts/android/test-reading.mbtx) checks progress after repeated taps and undo, then restarts the demo for the history test. To capture page sizes enable `adb shell setprop log.tag.DengRows DEBUG` on that test emulator and inspect `adb logcat -s DengRows:D`. The Swift and Kotlin unit suites use the same [MoonBit fixture](../demos/reading/__snapshot__/history.json) to check stale, malformed and reordered replies.
- After building Web, run `moon run hosts/web/test-reading.mbtx`. The test seeks directly to the oldest row, checks stale generation rejection after undo and verifies that closing the sheet releases its subscription.
- To measure dispatch and observed view updates with animations enabled, use the dedicated [mobile](./gui-bench.md#mobile-reader) or [macOS](./gui-bench.md#shared-apple-reader) benchmark builds. Each uses this screen and its normal platform renderer.

To exercise native button taps on Apple Silicon, first build the iOS simulator app as above. Set `DENGUI_SIMULATOR_UDID` and run the following commands with XcodeGen installed. The generated project lives under `_build` and uses the compiled MoonBit library. The [XCUITests](../hosts/ios/ReadingUITests.swift) check logging, undo and bookmarks. A test-only launch argument sends 40 log events at 100 ms intervals. The test checks the final text and taps the log button again. The standalone build excludes the event generator.

```sh
mkdir -p _build/reader-ios-ui
xcodegen generate -s hosts/ios/reading-tests.yml -r _build/reader-ios-ui -p _build/reader-ios-ui
xcodebuild -project _build/reader-ios-ui/ReadingTests.xcodeproj -scheme Reading \
  -destination "platform=iOS Simulator,id=$DENGUI_SIMULATOR_UDID" \
  -derivedDataPath _build/reader-ios-ui/DerivedData -parallel-testing-enabled NO test
```

## Shared appearance, native interaction

The app defines its sections, controls and visual decisions once. The [Reading Journal](../demos/reading/reading.mbt) attaches a style to the same JSON slice that already carries the controls.

```mbt
let base = @ui.UiStyle::default()
let style = {
  ..base,
  light: { ..base.light, accent: 0x133d38 },
  dark: { ..base.dark, accent: 0x8fb8a8 },
  serif: true,
  motion_ms: 220,
}
let journal = screen(model).styled(style)
```

The [shared contract](../ui/style.mbt) uses five semantic RGB colors (`page`, `surface`, `ink`, `muted`, `accent`) and logical units. The renderer picks the light or dark palette locally. Higher-level blocks such as [`hero`, `metric_strip`, and `empty_state`](../ui/patterns.mbt) compose directly on top of `NodeSpec` rather than requiring separate wire item kinds. Switches, pickers, sliders, date pickers, menus, modal sheets, keyboards, focus and confirmation dialogs belong to the platform. Apps using `screen.to_json_value()` retain the original platform presentation. `UiStyle::read` decodes style separately, so semantic inspection can ignore appearance.

The layout caps total width at `max_width` (1040 by default). At normal text size, two sections fit when content width after both insets reaches `2 × min_column + gap`. With default values, 771 uses a single column and 772 admits two. Increasing text size raises the threshold. Rotation, split views and browser resizing reflow the same state, without a new reducer event.

From the SDK root, run a [light and dark contrast check](../ui/driver/README.mbt.md#checking-a-shared-theme)
with `"$DENGUI" inspect --project demos/reading --commands '{"cmd":"contrast"}'`.
This reads the same appearance that the hosts receive. Replacing the project
path works for any styled semantic app. The command is read-only.

## Adaptive navigation

Keep the current destination in the reducer. [`navigation`](../ui/navigation.mbt)
is the single entry point for all placements. The screen ID
can be independent of selection. The [complete example](../ui/driver/fixtures/navigation/navigation.mbt)
uses three routes and keeps the saved story and profile text in one model.

```mbt
let nav = @ui.navigation(
  "routes", Literal("Journal"), [
    @ui.destination("today", Literal("Today"), Go(Today), icon=Clock),
    @ui.destination("saved", Literal("Saved"), Go(Saved), icon=Bookmark),
    @ui.destination("profile", Literal("Profile"), Go(Profile), icon=Person),
  ], selected=id, env~,
)
let page = @ui.ui_page(id, title, groups, navigation=nav)
```

Use stable section and destination IDs. Supply at least two labeled
destinations. Exactly one enabled ID must match `selected`. The action
dispatches a typed event and the next page sets selection. For a confirmed
transition, use `ui_button` with a confirmed action in the same array.
Keep destructive operations in the page. A modal sheet or pending confirmation
blocks the navigation controls. A split view keeps them available. When the
page projects `route` metadata (as `@navigation.Router` / `UiScreen.route`
does), semantic hosts automatically preserve and restore each route's vertical
scroll position across tab switches and push/pop transitions; see
[Per-route scroll restoration](#per-route-scroll-restoration).

### Floating navigation and contextual tools

Use a navigation bar to change destinations. Use a toolbar to act on the
current content. Keep the selection in the model. For example, pass a
toolbar only while the user is editing.

```mbt
let tabs = @ui.navigation("main", Literal("Library"), [
  @ui.destination("inbox", Literal("Inbox"), OpenInbox, icon=Mail),
  @ui.destination("saved", Literal("Saved"), OpenSaved, icon=Bookmark),
], selected=current).floating()
let toolbar = if editing {
  Some(@ui.floating_toolbar("selection", Literal("Selected messages"), [
    @ui.ui_button("save", Literal("Save"), @ui.ui_event(Save), disabled=count == 0),
    @ui.ui_button("cancel", Literal("Cancel"), @ui.ui_event(Cancel)),
  ]))
} else {
  None
}
let page = @ui.ui_page("mail", title, groups, navigation=tabs, toolbar?)
```

The [public helpers](../ui/floating_bars.mbt) also work independently.
Provide a nonempty set of labeled buttons and unique section and control
IDs. A toolbar can share a page with floating navigation. It replaces the
bottom destinations until removed. An active toolbar blocks those destinations
in the headless session too. It uses the normal confirmation and sheet
flow. A style or custom content builder replaces the floating presentation.
Supply route metadata to identify retained visits.

| Host | Rendering |
| --- | --- |
| Apple | iOS 26 uses system tabs for two to five enabled destinations with standard icons and direct actions. Other sets keep explicit button semantics. Custom groups on iOS and macOS 26 use a single regular Liquid Glass surface. Earlier versions and Reduce Transparency use a solid raised surface. |
| Android | Compose groups use a solid surface with a border and elevation. The content stays clear of the controls. |
| Browser | A solid group reserves its own space. The toolbar has one Tab stop. Arrow keys, Home and End move focus. |

For custom shells, [SwiftUI](../hosts/apple/DengBars.swift) and
[Compose](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengBars.kt)
expose `DengFloatingToolbar` and `DengFloatingNavigationBar`. Put plain
controls inside one toolbar. Reserve its safe inset in the parent. On Apple,
bind the active ID to the reducer and put the single visible page inside the
navigation container. Apply the fallback colours and shadow once at the
common ancestor of both bars. These values affect only solid surfaces.
An inner `.dengBarMaterial(.solid)` previews the same colours. Route
scroll memory stores offsets only.

```swift
.dengBarMaterial(
  .automatic, surface: raised, outline: edge,
  shadow: .drop(color: ink.opacity(0.12), radius: 12, y: 8))
```

See the [selection fixture](../ui/__snapshot__/floating_bars.json) and
[command tests](../ui/floating_bars_test.mbt).

### Choosing a presentation

`@ui.app` and `@ui.stored_app` resolve placement with the current window.
When serializing a page directly or using an explicit selector, supply
`env~` to `navigation` and include width, safe area and font scale in the
selector if they affect the result. Use the same environment for
`present_detail`.

| Style | Presentation |
| --- | --- |
| `Automatic` (default) | Bottom bar or leading sidebar according to the window |
| `TopBar` | Horizontal controls above the page |
| `BottomBar` | Horizontal controls below the page |
| `Sidebar` | Leading column with space for labels, 208–320 logical units |
| `Rail` | Compact leading column, 80–128 logical units |
| `Tabs` | Tab strip above the page |
| `Menu` | A disclosure above the page, named by the navigation title |

Choose a style directly or use the shared breakpoints. The destination
list stays the same across presentations.

```mbt
let placed = nav.style(@ui.responsive(env, compact=Menu, medium=TopBar, expanded=Sidebar))
```

For a custom layout use the interactive label once per destination.
`entry.id`, `entry.selected` and `entry.disabled` are available to the builder.
Use `@ui.item` for independent controls. The original destination retains
its label, icon, disabled state and action. Missing and repeated routes
fail session validation. The builder runs in MoonBit and sends a layout
tree with references to the existing section items.

```mbt
let header = nav.style(TopBar).content(entries => {
  @ui.row([
    @ui.text("brand", Literal("Journal"), weight=700),
    @ui.spacer(),
    @ui.row(entries.map(entry => entry.label()), gap=12),
    @ui.spacer(),
    @ui.item(Button(theme_button)),
  ])
})
let page = @ui.ui_page(id, title, groups, navigation=header)
```

Style controls placement. Custom content controls the arrangement inside
that space. Choose a compatible row or column when switching placements.
See the [website header](../website/site/view.mbt) and the
[shared navigation fixture](../ui/__snapshot__/navigation_content.json).
The Web host accepts `destinationHref(id)` for local fragment targets
such as `#examples`. Enabled links use native browser history and expose
`aria-current="location"`. Buttons that require confirmation keep their
normal action path. The application can update selection as sections scroll
into view.

### Automatic placement

MoonBit places the rail at a safe width of `1024 × max(1, font_scale)`.
It reserves `208 × max(1, font_scale)` logical units rounded up, capped at 320.
Below the threshold, the controls sit along the bottom. Both arrangements
scroll when necessary. `page.measure(env)` reports `rail_width` and offsets
the content tracks. At a safe width of 1024 and normal type size the default
split has room for two 398-unit panes and a 20-unit gap beside the rail.
Use `viewport` to rebuild a selected detail when checking a different width.

The navigation, detail and grid use the same text scale. On iOS this is
the current system body font size divided by its size in the default
Dynamic Type category. At the same safe width and text category, an iPad
and an iPhone use the same breakpoints regardless of display density.
For example, a 1133-point window has a leading rail at normal text size
and a bottom bar at 160%. A destination change and a window resize are
independent, so the selected destination stays in the model across reflow.

SwiftUI uses native buttons and selected accessibility traits. Compose
exposes a selectable group of tabs. On Web, the named navigation landmark
uses `aria-current="page"`. Arrow keys follow the bar or rail direction,
Home and End move to the first and last enabled destinations, and Enter
or Space activates the focused button. Reduced motion disables the
selection transition. The first section keeps the original controls for renderers that ignore
the navigation extension. Use icons
supported by those renderers when mixing SDK versions.

```sh
N=ui/driver/fixtures/navigation
"$DENGUI" inspect --source "$N/navigation.mbt" --script "$N/navigation.steps.json"
"$DENGUI" verify --source "$N/navigation.mbt" --matrix "$N/windows.json"
"$DENGUI" verify --source "$N/navigation.mbt" --matrix "$N/platforms.json"
"$DENGUI" verify --source "$N/navigation.mbt" --matrix "$N/scales.json"
```

The [text size matrix](../ui/driver/fixtures/navigation/scales.json)
uses `reduce_motion` on all four platforms. For a single capture, pass
`--reduce-motion`. The [capture report](./projects.md#text-size-motion-and-safe-areas)
records the host preference and applied text size. Use `motion_ms=0` on
the shared style to disable group motion for every user of a page.

The [executable guide](../ui/README.mbt.md#keep-a-draft-across-destinations)
shows how to store a draft across destinations. The [command script](../ui/driver/fixtures/navigation/navigation.steps.json)
opens a story, widens the viewport, saves the story, edits both fields and
reads the values after switching destinations at 150% text size.

For a native keyboard check, build and install the same source with
`dengui build ios` or `dengui build android`. Run the `Navigation` scheme
in [catalog-tests.yml](../hosts/ios/catalog-tests.yml) on a test iPhone
or iPad, or set `ANDROID_SERIAL` to a test emulator and run
`moon run hosts/android/test-reading.mbtx navigation`. These tests use
the platform keyboard and check values again after leaving the page.

## Adaptive groups and transitions

Use [`ui_page`](../ui/layout.mbt) when sections need different widths or transitions. Given three `UiSection` values and a style, the following page places the first two cards side by side when space allows. The last card always has its own row.

```mbt
let page = @ui.ui_page("journal", Literal("Reading journal"), [
  @ui.grid(
    [summary, settings],
    columns=2,
    min_column=360,
    motion=@ui.motion(220, [Fade, Rise(6)]),
  ),
  @ui.stack(
    [recent],
    motion=@ui.motion(180, [Fade, Scale(97)], curve=EaseInOut),
  ),
], style~)
let journal = page.to_json_value()
```

Emit `journal` as a named slice. Empty groups disappear. The flat `page.screen` retains section order, IDs and sheets for existing consumers. The optional `layout` array describes consecutive ranges by count. It carries no duplicate controls. Each group takes the largest column count that fits, capped by the section count and the requested limit (1–12). The minimum width grows with font scale above 1. Rows with fewer cards keep the same track width.

Effects run together. `Rise(6)` starts six logical units below the resting position and `Scale(97)` starts at 97% size. Choose `Linear`, `EaseOut` (default) or `EaseInOut`. Durations are milliseconds, capped at 1000. The style's `motion_ms=0` overrides every group. A group can also opt out with `motion=@ui.motion(0, [])`.

Each animated text node in a composition (`text("id", ...)`) or progress indicator tracks changes independently. First presentation shows the current text immediately. If the same value changes again before the duration has elapsed, the new text appears at rest. An unrelated value can still animate. SwiftUI uses keyframes, Compose uses an animated graphics layer, and Web uses the Web Animations API. These updates keep one text element per value. The hosts respect Reduce Motion, Android animator duration scale or the browser motion preference. Native controls, sheet transitions and card resizing retain platform behavior.

Use stable item IDs when prepending to a section. In Reader, inserting Entry 4 moves Entries 3 and 2 down one slot. Compose keys the item subtree by its type and ID so both existing rows keep their animation state. Undo brings Entry 1 back with fresh state. Dividers and legacy items without IDs keep positional keys.

Row order has its own clock in each mounted section. An insertion, removal or reorder starts the clock, even if the previous transition was interrupted. If another structural change arrives before the duration elapses, show the new order immediately. The next insertion after a quiet interval can animate again. A change to text with the same row IDs leaves the clock alone. For custom hosts, call `motion.should_reveal(since_previous_ms=interval)` only on an actual change. An empty effect list stays at rest.

The [MoonBit timeline](../ui/__snapshot__/row_motion.json) checks a 180 ms effect at intervals including 179 ms and 180 ms. The SwiftUI transaction, Compose composition and DOM animation tests use the same sequence. Compose scales the interval by the system animation speed setting. Its list adopts the new size immediately and applies a graphics transform only to arriving rows. SwiftUI can also animate removal and placement. Group entry and native sheet transitions remain platform-specific. See [Android window timing](./gui-bench.md#android-row-transitions) and [browser opacity](./gui-bench.md#row-visibility-during-bursts).

### Compose a responsive section

Use [`@ui.compose`](../ui/composition.mbt) for one section of a page (or `@ui.composed_section` directly inside either a page or a `UiSheet`).
Its children can mix text, local or `https://` images, overlays, wrap/scroll containers and existing controls.
This example stacks the image above the caption on a narrow card.

```mbt
let photo = @ui.image(
  "boat", "day.png", Literal("A boat on the river"),
  dark="night.png", fit=Cover, ratio=1.6,
).radius(12)
let details = @ui.column([
  @ui.text("title", Literal("River"), size=24, weight=700, heading=2),
  @ui.item(Button(@ui.ui_button("visit", Literal("Visit"), @ui.ui_event(42)))),
], gap=12)
let card = @ui.row(
  [photo.grow(), details.weight(2)], gap=20, collapse_below=640,
).padding_edges(top=16, leading=16, trailing=16, bottom=16)
 .background(@ui.paint(0xfaf9f6, dark=0x121b28))
 .radius(18)
 .elevation(1)
let page = @ui.ui_page("home", Literal("Home"), [@ui.compose("card", card)])
```

- `row` divides remaining horizontal space proportionally using `.weight(n)` (`0..12`; `.grow()` is shorthand for `.weight(1)`).
  `spacer()` fills space along the main axis. `column` stacks children, `overlay` layers them
  in order from back to front, `wrap(children, gap~, run_gap~, align~)` flows tags/badges across lines,
  and `scroll(child, axis=Horizontal|Vertical)` scrolls a child container independently. Use `gap` and `align`
  for spacing and cross-axis alignment. A row collapses below its **own content width** threshold,
  which grows with the font scale. A zero threshold disables this behavior.
- `@ui.responsive(env, compact=12, medium=18, expanded=24)` chooses a value
  by safe viewport width divided by the font scale (minimum scale 1).
  Medium starts at 600 logical units and expanded at 1024. The existing
  `measure` API measures outer groups and tracks. Hosts lay out the inner nodes.
- Nodes accept `.width()`, `.height()`, `.padding(x~, y~)`, `.padding_edges(top~, trailing~, bottom~, leading~)`,
  `.background()`, `.background_gradient()`, `.material()`, `.border()`, `.radius()`, and semantic `.elevation(0..3)`.
  Zero width or height means automatic sizing. Paints can carry light and dark RGB colors and a percentage opacity.
  `UiGradient` supports `@ui.linear_gradient(stops, angle~)` and `@ui.radial_gradient(stops, cx~, cy~)` with 2–8 `@ui.gradient_stop(position, paint)` stops.
  `UiMaterial` (`Thin`, `Regular`, `Thick`) maps to native SwiftUI materials on Apple, CSS `backdrop-filter` + translucent surfaces (with `prefers-reduced-transparency` fallback) on Web, and Material 3 tonal `surfaceColorAtElevation` surfaces on Android.
- Text accepts a localized `UiText`, logical font size, weight, line-height
  multiplier, tracking, `color`, and optional `gradient` (`UiGradient`). Headings use levels 1–6. Native platforms
  apply their font metrics and accessibility settings.
- Image descriptions are localized too. Supply a width-to-height ratio and
  choose `Contain` or `Cover`. `NodeSpec` images accept either safe relative asset paths
  (packaged alongside Web, Android assets, or Apple resources) or remote `https://` URLs.
  Remote images display neutral loading and error fallback placeholders across Apple, Android, and Web while assets resolve.
  `UiIcon::Asset` remains strictly local-only. Absolute filesystem paths, parent traversal, and non-`https://` URLs are rejected.
  Web follows system appearance by default. A host may call
  `setColorScheme("light")`, `setColorScheme("dark")` or `setColorScheme("auto")`
  on the handle returned by `mountSemantic`.

Each section keeps one ordered item list. The optional `composition` tree
indexes it in depth-first order. The [shared fixture](../ui/__snapshot__/composition.json)
shows how text and alternative descriptions remain readable as ordinary rows
for older hosts. Use `page.to_json_value()` or `present_layout(page)` to retain
the tree. Each tree may have at most 512 nodes and 32 levels including the
root. Sessions validate item references, image paths and numeric bounds.
For charts, match the result of `@ui.chart(...)` and pass the `Ok` item to
`@ui.item` to keep its existing actions.

### Attach gestures to a composition

Use [`UiNode::gestures`](../ui/gesture.mbt) on text, images, buttons or a
group of them. This card follows the pointer locally. Drag it at least 48
units to select a page on release.

```mbt
let runtime : @core.Core[String, Double] = @ui.app(
  init=() => @core.pure("River"),
  update=(dx, page) => {
    @core.pure(if dx <= -48 { "Lake" } else if dx >= 48 { "River" } else { page })
  },
  view=(page, _) => {
    let card = @ui.text("label", Literal(page)).padding(x=24, y=24)
      .gestures("photo", [Drag], axis=Horizontal, preview=true)
    @ui.ui_page("gallery", Literal("Gallery"), [@ui.compose("story", card)])
  },
  on_gesture=e => match (e.id, e.kind, e.phase) {
    ("photo", Drag, Ended) => Ok(e.dx)
    _ => Err("unexpected gesture")
  },
)
```

The same `on_gesture` argument works on selector and stored apps. For a
custom AppSpec, decode the `{"gesture": ...}` envelope with
`@ui.decode_gesture`. Use distinct IDs for independent surfaces and check
the ID, kind, phase and current app state in the handler. IDs accept 1–128
ASCII letters, digits and `._:-`. Each kind can appear once. A button inside
a card keeps its tap. Starting a drag on the button can move the whole card
without also activating the button. Other controls such as fields and sliders,
custom slots, scroll containers and nested gesture surfaces remain outside
this modifier. Place the card **inside** a scroll container.

| Recognizer | Behavior |
| --- | --- |
| `Tap`, `DoubleTap`, `LongPress` | Single tap waits if double tap is enabled. A recognized hold fires once after about half a second and suppresses the tap. |
| `Drag`, `Swipe` | `dx` and `dy` are cumulative points, dp or CSS pixels, positive right and down. A swipe requires at least 48 units on the dominant axis. Registering both sends drag completion followed by swipe when eligible. |
| `Pinch`, `Rotate` | Two fingers can drive both recognizers together. Scale is relative to the initial distance and rotation is in clockwise radians. Apple uses native recognizers including Mac trackpad gestures. |

The default sends only `Ended`. With `live=true`, drag, pinch and rotation
also send `Started`, `Changed` and `Cancelled`. Discard temporary updates on
cancellation. Native recognition thresholds and event frequencies vary.
`preview=true` applies a temporary translation, scale or rotation on the
host and clears it on completion or cancellation. Store lasting changes in
your model. Leave preview off when the view already applies live transforms.

Set `axis=Horizontal` or `axis=Vertical` to constrain initial recognition
and let perpendicular movement scroll the parent. Both axes are enabled by
default. Keep an accessible alternative for complex gestures. For detailed
pointer paths or custom arbitration use a [custom slot](hybrid-custom-slot.md).

### Page horizontally and refresh a feed

[`@ui.pager` and `@ui.refresh_container`](../ui/containers.mbt) are composition
nodes. This example uses one vertically scrollable feed and one static page.
The app supplies `model.tab`, `model.loading` and the event constructors.

```mbt
let open = @ui.item(Button(@ui.ui_button(
  "open", Literal("Open"), @ui.ui_event(Open),
)))
let feed = @ui.refresh_container(
  "feed",
  @ui.column([@ui.text("headline", Literal("News")), open]),
  on_refresh=@ui.ui_event(Reload),
  refreshing=model.loading,
  height=480,
)
let tabs = @ui.pager(
  "tabs", [feed, @ui.text("info", Literal("About"))],
  selected=model.tab, on_change=i => @ui.ui_event(SelectTab(i)),
  height=480,
)
let gallery = @ui.compose("gallery", tabs)
```

Pass `gallery` to `@ui.ui_page`. Both viewports default to 320 logical units
and require a positive height. Each page is a subtree of the same section,
so use unique item IDs across all pages. Supply a nonempty array and a
zero-based index. The builder creates one action per index. Keep that
callback pure and update the selected index when the host dispatches its
action. Container actions accept plain event objects such as `@ui.ui_event`.
Put confirmations and sheet operations on controls within a page.

- Horizontal movement pages the viewport. The host handles tracking and
  snapping. On Web the focused pager also accepts arrow keys and mouse drags.
- Vertical movement scrolls the feed. A downward pull at its top requests
  local refresh. Set `refreshing=true` while loading and clear it on success
  or failure. Pulling inside this viewport takes precedence over page refresh.
- A card with its own horizontal drag or swipe takes that direction before
  the pager. Use a tap-only card when dragging anywhere should change pages.
  Keep a visible control for actions that would otherwise require a gesture.

The [shared test page](../ui/containers_test.mbt) combines a pager, page and
feed refresh, and a draggable card containing a button.

### Style buttons, toggles and pickers

Wrap a button, toggle, picker or action row in `@ui.item` inside a
composition. Leave it unchanged
for the host's normal control. Use `.style(Plain)`, `.style(Outlined)` or
`.style(Filled)` for a preset. Use `.content` to build the visible label.
You can combine these modifiers in either order. `.style(Automatic)` resets
the preset and keeps any custom content.

```mbt
let save = @ui.ui_button("save", Literal("Save"), @ui.ui_event(1))
let alerts = @ui.item(Toggle(
  id="alerts", title=Literal("Alerts"), checked=true,
  subtitle=None, action=@ui.ui_event(2),
))
let controls = @ui.column([
  @ui.text("heading", Literal("Settings")),
  alerts,
  @ui.item(Button(save)).style(Filled),
], gap=12).style(Outlined).content(c => {
  if c.kind is Toggle && c.selected {
    @ui.row([c.label(), @ui.text("mark", Literal("✓"))], gap=6)
  } else {
    c.label()
  }
})
let section = @ui.compose("actions", controls)
```

Apply either modifier to a row, column or overlay to share it with descendant
controls. The nearest style and the nearest builder win independently. In
the example, Alerts inherits both settings. Save uses the same builder with
a filled background. The heading keeps its own typography. Fields, charts
and other unsupported items also ignore inherited settings. Applying a
custom label directly to an unsupported item fails layout validation.

The builder receives a read-only `UiControlLabel` when the composition is
built. `c.label()` renders the localized title. Use `c.id` for the semantic
control ID, `c.disabled` for availability and `c.kind` to share one builder.

| Kind | Title and state |
| --- | --- |
| `Button` | The original button label. |
| `Toggle` | The title, optional `subtitle` and checked state in `selected`. |
| `Picker` | One call per option in order, with its title, string `value` and `selected` flag. |
| `Row` (interactive) | The title, optional `subtitle` and localized row value in `detail`. |
| `Destination` | The original navigation label and current selection. Accessory buttons keep kind `Button`. |

To stack the options of a picker use
`.content(c => c.label(), vertical=true, gap=10)`.

Build labels from text, images, spacers and layout nodes. Nested controls
are rejected. The original item owns the accessible name, focus, actions,
confirmation and disabled state. Label nodes add no separate targets to
the flat screen. On the Web, Tab focuses the selected option and the arrow
keys move through the group.

Try the [reading example](../website/public/samples.js) in the Playground.
The [shared tests](../ui/control_content_test.mbt) compare the original
screen and its styled version and exercise the same semantic commands.

### Reuse styles and specialize by platform

Use `platform_style` with existing `UiStyle` values or control presets.
Changes apply in declaration order to the current value for each target.
`Apple` covers both `IOS` and `MacOS`. An unknown host receives the base value.
When using a custom selector, include `env.os` in its key if the view resolves
a platform style.

```mbt
let cards = @ui.platform_style(@ui.UiStyle::default())
  .on(Apple, s => { ..s, radius: 24, })
  .on(MacOS, s => { ..s, gap: 12, })
let page = @ui.ui_page("home", Literal("Home"), groups, style=cards.resolve(env))
```

For buttons, define a reusable rule once. Each native or browser renderer can
select its own resolved appearance from the same page JSON. No platform check
is needed in the view.

```mbt
let primary = @ui.button_style(preset=Filled, radius=24, min_height=52)
  .on(Apple, material=Glass)
let theme = @ui.theme().button(Primary, primary)
let save = @ui.ui_button("save", Literal("Save"), @ui.ui_event(1), role=Primary)
let compact = @ui.item(Button(save))
  .button_style(@ui.button_style(radius=16))
  .content(c => c.label())
let page = @ui.ui_page("editor", Literal("Editor"), [@ui.compose("actions", compact)])
  .with_theme(theme)
```

| Scope | How to apply |
| --- | --- |
| Application | Pass `theme=theme` to `app`, `stored_app` or their selector variants. |
| Page | Apply `.with_theme(theme)` after adding sheets or details. |
| Container | Use `.button_style(rule)` on a row, column, wrap, scroll or overlay. |
| Button | Use `.button_style(rule)` on the item. Existing `.style(...)` sets the preset independently of `.content(...)`. |

Each nearer scope wins **per property**. The example changes only the corner
radius. The 52-unit minimum height and the Apple material survive. On the
same node, an explicit `.style(...)` takes precedence for the preset. Use
`material=Solid` to cancel inherited glass. Button dimensions accept 0–512
logical units, subject to each host's minimum hit target.

`min_height` sets the minimum **outer height** in points on iOS and macOS,
dp on Android and CSS pixels on Web. The measurement includes native insets,
label padding and borders. Omit it to use the host default. Larger fonts
and wrapped labels can increase the height. To add space inside a button,
use `.content(c => c.label().padding(x=12, y=6))`. Padding on the enclosing
node adds space outside the button.

On iOS and macOS 26 or later, with a supporting SDK, SwiftUI renders filled
glass buttons with `.glassProminent` and other glass buttons with `.glass`.
Older systems and Reduce Transparency use the solid preset. Android uses
Material 3 and Web uses CSS. The existing `.material(Regular)` decorates a
node's backdrop independently. Without a matching rule, existing controls
retain their original rendering. Role themes apply to standalone and composed
button items, leaving navigation destinations, menu entries and row actions
under their existing host policies.

The [interaction example](../ui/driver/fixtures/lists/lists.mbt) uses this
theme for **Edit entry** at the end of the activity log and **Return to log**
in the editor. See the [test commands](#cross-platform-interaction-regression).

### Measure responsive tracks

Use [`page.measure(env)`](../ui/README.mbt.md#measure-a-grid) for section
columns, logical widths and offsets relative to the leading safe edge.
The [MoonBit samples](../ui/__snapshot__/grid.json) also run in SwiftUI,
Compose and Chrome. The narrowest width that fits `n` columns is
`2 × inset + n × min_column × max(1, font_scale) + (n − 1) × gap`.
The page's `max_width` still caps the available space.

The standalone browser shell opts into `viewport-fit=cover`. A direct
child of `body` with `data-du-viewport` applies device insets once around
its semantic screen. For embedded screens bind `core.startBrowser(container)`
and let the parent choose its own padding. The browser reports logical
leading and trailing insets according to the document's text direction.

### Custom icons

In addition to the built-in semantic icons (such as `Home`, `Settings`, and `Clock`), `UiIcon` supports unified cross-platform custom vectors and bundled local assets:

- `@ui.svg_icon(path)` (`UiIcon::Svg(String)`, wire prefix `"svg:"`): renders a single monochrome stroke path in a normalized `24×24` viewBox across Web SVG, SwiftUI `Path`, and Compose `PathParser`.
- `@ui.asset_icon(src)` (`UiIcon::Asset(String)`, wire prefix `"asset:"`): renders a bundled local image asset from relative app resources across Web (`<img>`), Apple assets, and Android assets.

Both `UiIcon::valid` (during session/layout audit) and every host renderer validate inputs identically: SVG path data must be 1–2048 characters, include `M` or `m`, and contain only path command letters, digits, whitespace, `.`, `,`, `+`, and `-`; asset paths must be 1–512 characters and safe relative paths using `[a-zA-Z0-9./\-_]` without leading `/`, `..`, or `//` URLs.

### Progress

Use [`@ui.progress`](../ui/progress.mbt) anywhere a section accepts an
item. Provide a stable ID and title. The optional `completed` count
distinguishes zero from unknown work.

```mbt
@ui.stack([
  @ui.ui_section("transfers", [
    @ui.progress("transfer", Literal("Photo upload"), completed=1, total=4),
    @ui.progress("scan", Literal("Library scan"), label=Literal("Preparing")),
  ]),
], motion=@ui.motion(320, [Fade], curve=EaseInOut))
```

The first bar starts at 25%. The second shows an indeterminate indicator.
The total defaults to 100 and has a minimum of 1. The constructor clamps
counts to the range and rounds the percentage down. Pass `label=Key(...)`
for localized units or a status. The default unknown label is `…`.
The [agent view](../ui/driver/README.mbt.md) exposes the original counts
and labels through `content`. Indicators are read-only.

Within a styled group, changes to a known fraction use its duration and
curve. The status and accessibility value update immediately. Titles
and values can stack on narrow screens. Disabling motion keeps the
current fill or a static track and status for unknown work. SwiftUI
and Compose expose native progress semantics. The DOM uses
`role="progressbar"` and omits `aria-valuenow` for unknown counts.

The [single-file test app](../ui/driver/fixtures/progress/progress.mbt)
drives [XCTest](../hosts/ios/ProgressUITests.swift), Android and browser
checks. With the CLI from the [project guide](./projects.md), try

```sh
SOURCE=ui/driver/fixtures/progress/progress.mbt
"$DENGUI" inspect --source "$SOURCE" --commands '{"cmd":"content"}'
"$DENGUI" capture web --source "$SOURCE" --width 360 --height 720 --taps '["advance"]'
"$DENGUI" build android --source "$SOURCE"
adb -s "$ANDROID_SERIAL" install -r dist/org.dengui.preview.pprogress/android/org.dengui.preview.pprogress.apk
moon run hosts/android/test-reading.mbtx progress
```

### Charts and vector drawings

For a pair of series, combine `@ui.dot(x, y, paint, radius=4)` with
`@ui.square_marker(x, y, paint, radius=4)`. Both use the same center and
fixed diameter in logical units. The square carries `square: true` on a
`dot` layer, so older renderers can still draw a circle. Include labels
and values in the summary and give the series distinct line styles. A
reader should be able to distinguish them without color or shape.

Use [`@ui.chart`](../ui/chart.mbt) for both numeric samples and
[record-based comparisons](../ui/README.mbt.md#compare-series-on-a-shared-time-axis).
Pass 1 to 256 rows. A numeric array gives one series with equally spaced
samples by default. Choose `Line`, `Area`, `Bars` or `Scatter`.

```mbt
@ui.chart("net", Literal("Net growth"), Literal("Up by 5 today"),
  [4, -2, 5], kind=Bars, range=(-8, 8))
```

For records, derive `ToJson` and pass 1 to 8 named `@ui.Series` projections
that return `Double`. Only the projected measurements and any actions you
provide travel to the host. Each series owns its kind and color. Layers draw
in declaration order. Put bars and fills before lines and points.

| Goal | Options |
| --- | --- |
| Show irregular dates | Pass strictly increasing finite `x=row => row.time` and format short tick labels with `x_format`. The default X value is the zero-based row index. |
| Compare scales | Set `axes=true`. Use `range` for integer Y bounds or `y_range` for fractional bounds. `x_range` fixes horizontal bounds. Set `right_axis=true` on a series to give it a separate Y scale with optional `right_range` and `right_format`. Keep at least one primary series. |
| Adjust guides and captions | The grid defaults to four vertical intervals. Choose `intervals` from 1 to 12, `grid=false`, `legend=Top` or `Bottom`, `labels=true` for point values, and `y_format` for units. Supply localized names and formatted strings. |
| Style lines and areas | Choose `curve=Linear`, `Stepped` or `Monotone`. Enable `dashed` or `markers` per series. |
| Group or stack | Bars group automatically. Assign the same `stack` string to bars or areas of the same kind, axis and curve. Positive and negative totals accumulate separately. |
| Leave gaps | Set `defined=row => row.plan is Some(_)`. The chart skips the accessor for missing values and breaks the path there. |
| Inspect a column | Enable `tooltip=true` for the nearest X value on hover or tap. On the web, use the arrow keys to move and Escape to dismiss. |
| Handle selection | Pass `on_select=row => @ui.ui_event(row.id)` to build an action for each row. This also enables tips. A click, tap or Enter on a selected web column runs its action. A session uses `activate` with the chart ID, the current revision and the zero-based row index as a string in `option`. |

Set `zoom=true` to enable horizontal zoom, with dragging after zooming.
Use the buttons or pinch, then press the displayed factor to reset.
On the web, use the wheel, **+**, **−**, **0** and **Shift + Left/Right**.
Set `zoom_y=true` to include the vertical axis and allow Up/Down.
Set `pan=false` to disable dragging. The default maximum is 8×.
`max_zoom` must be above 1 and at most 64. The viewport is local to
each host. Zooming clips the existing geometry and ticks without
resampling the data or changing selection indexes.

For explicit paint order pass 1 to 64 entries in `layers`. The list replaces
the default grid, axes and series order. Include each zero-based series
once using `Data(i)`, or use `AllSeries` to paint the remaining series.
Place `Grid` and `Axes` at most once each. `Band(low, high, paint)` and
`Rule(y, paint)` use the primary Y scale. Labels render above the geometry.
A `Draw` callback receives the plot bounds and a converter for both Y axes.
`p.point(x, y, right_axis=true)` uses the secondary scale if present.
Points clamp to the plot bounds. For example, to highlight the middle
sample in `[1, 4, 2]` with `range=(0, 5)`, use

```mbt
layers=[
  Grid, Band(1, 2, @ui.paint(0x41d8cf, opacity=18)), Data(0),
  Rule(3, @ui.paint(0xc99436)),
  Draw(p => {
    let (x, y) = p.point(1, 4)
    [@ui.dot(x, y, @ui.paint(0xc99436), radius=6)]
  }),
  Label(1, 4.5, "Peak"), Axes,
]
```

Fixed ranges must enclose the data, cumulative totals and the zero baseline
of bars and areas. Every active axis needs a finite measurement. Invalid
inputs and drawings over the shape or point budget return `Err`. Handle
that result in the view. For dense charts, reduce markers or aggregate
samples before plotting. Use short labels and allow enough height for text.

For a [custom drawing](../ui/README.mbt.md#draw-a-series-or-a-custom-path),
give `@ui.graphic` a list of `stroke`, `fill` and `dot` shapes in paint
order. Each coordinate is an integer in 0–1000 from the top left. The
plot stretches across the available width. Stroke widths and dot radii
stay in logical units. Use `@ui.paint(0x126451, dark=0x91e5cd, opacity=90)`
for a color pair and a percentage. Heights range from 48 to 480, with
room for the largest marker diameter. A drawing can contain 1 to 512
shapes and up to 4096 points.

MoonBit computes the geometry once per change. SwiftUI Canvas, Compose
and browser SVG render it. The title and summary are visible, localizable
and read together by screen readers. Both are available from `content`,
along with `shape_count`. Simple integer charts retain their original
`values`. Detailed charts expose `x` and `series` with raw values and
`null` gaps. The group motion setting controls reveals. Reduced motion and
rapid updates settle immediately. Use an external control to change the
time range. Custom vector drawings remain read-only.

Try this [fixture](../ui/driver/fixtures/graphics/graphics.mbt) with
[the CLI](./projects.md). The first command runs without a host. The
second uses the browser, Mac, iOS Simulator and Android emulator.

```sh
P=ui/driver/fixtures/graphics
"$DENGUI" inspect --source "$P/graphics.mbt" --script "$P/graphics.steps.json"
"$DENGUI" verify --source "$P/graphics.mbt" --matrix "$P/windows.json" --out dist/studio
```

### Route and card transitions

Keep the viewport mounted. Give it the [navigation projection](../navigation/README.mbt.md)
and, optionally, an ordered step within the current visit. A path or step change
moves the pages. Changing a field, receiving a message or updating a quote should
leave the viewport still. Full-page apps can pass `route=nav.projection()`,
`allows_exit=true`, and `motion_theme=theme` directly to `@ui.ui_page(...)` so
native Apple and Android hosts automatically reuse the same route viewport and
motion theme. Use a platform navigation container's own transition when it already
manages these pages.

#### Global motion theme

Export [`@motion.MotionTheme::new()`](../motion/README.mbt.md) from MoonBit
as JSON alongside the route projection, or pass it to `@ui.ui_page(..., motion_theme~)`.
Override individual keys once at the root. Omitting the theme uses these defaults
on both hosts.

| Keys | Defaults | Unit and bounds |
| --- | --- | --- |
| `route_ms`, `tab_ms`, `card_ms`, `fade_ms` | 340, 240, 420, 220 | Milliseconds, 80–800 |
| `press_ms`, `release_ms` | 75, 320 | Milliseconds, 30–200 for press and 80–800 for release |
| `press_percent`, `parallax_percent` | 96, 26 | Percent, 90–100 for scale and 0–50 for parent travel |
| `corner` | 22 | Points on iOS, dp on Android, 0–64 |

SwiftUI takes a `[String: Int]` and Compose takes a `JSONObject`. Both hosts
bound incoming values. Keep user motion preferences separate from the theme.
For manual Swift builds, include [DengMotion.swift](../hosts/apple/DengMotion.swift)
alongside [DengInlineContent.swift](../hosts/apple/DengInlineContent.swift).

#### Paired page transitions

The outgoing surface and the incoming page move together. Only the current
page has controls, keyboard focus and accessibility actions. Back commits in
the reducer. Animation completion never sends a second action.

| Change | What the user sees |
| --- | --- |
| Push, replace or advance a step | The new page enters from the trailing edge. The old page moves 26% of the viewport toward the leading edge in 340 ms. |
| Return to an ancestor or earlier step | The front page exits toward the trailing edge while the parent returns from behind it in 340 ms. |
| Switch tabs | The tab order determines the direction of a shorter 240 ms slide and fade. |
| Present a sheet | The host handles presentation. The underlying route stays in place. |

These are nominal durations. Horizontal movement mirrors in right-to-left
layouts. System motion settings take precedence over the app preference.

On iOS, replace the existing vertical `ScrollView` with
`DengRouteScrollView`. Keep the header and dock outside it. Bind the version
at render time so a delayed callback cannot pop another page.

```swift
let frame = DengRouteFrame(path, step: step, allowsExit: isPublic, card: sourceID)
DengRouteScrollView(frame, background: surface) {
  page
}
.dengEdgeBack(enabled: path.canGoBack && !path.presented, inset: 16) {
  back(path.version)
}
.environment(\.dengMotionEnabled, useMotion)
.environment(\.dengMotionTheme, DengMotionTheme(tokens))
```

Use an opaque surface color. Reserve the leading gesture for an empty
gutter and keep an accessible Back button. A short drag cancels without
changing the route. Avoid installing this gesture inside `NavigationStack`.
On macOS, `DengRouteScrollView` pairs a standard `ScrollView` with a native
`NSScrollView` observer (`DengMacScrollController`) so shared Apple code
compiles without platform conditionals while still preserving per-route scroll
positions.

On Android, place the viewport outside scrolling content so the render
layers stay viewport-sized. Keep the Back handler at a stable call site.

```kotlin
CompositionLocalProvider(
  LocalDengMotionEnabled provides useMotion,
  LocalDengMotionTheme provides DengMotionTheme(tokens)
) {
  DengRouteBackHandler(path) { expected -> back(expected) }
  val scroll = rememberDengVisit(path) { ScrollState(0) }
  DengRouteViewport(
    path, surface, Modifier.fillMaxSize(), step = step,
    allowsExit = isPublic, card = sourceID
  ) {
    Column(Modifier.verticalScroll(scroll)) { Page() }
  }
}
```

#### Per-route scroll restoration

When a screen includes a valid `route` projection (`path` of positive entry
IDs and `retained` live entry IDs, as generated automatically by `dengui/navigation`),
semantic hosts preserve and restore vertical scroll offset per route visit
(`route.path` tail) across push, pop, and tab switches, and prune stale offsets
when an entry ID leaves `route.retained`:

- **Apple (iOS & macOS)**: `DengRouteScrollView` stores per-entry offsets in
  `DengRouteScrollMemory` (`DengMotion.swift`), saving the current `UIScrollView`
  or `NSScrollView` vertical offset when leaving an entry and restoring it
  (clamped to the new content bounds) when popping or switching back.
- **Android (Compose)**: Semantic `LazyColumn` surfaces bind
  `rememberDengVisit(screen.route) { LazyListState() }`, keeping list index and
  scroll offset scoped to the active route entry. Custom Compose pages can use
  `rememberDengVisit(path) { ScrollState(0) }` or `LazyListState()`.
- **Web**: `deng-semantic.js` tracks `.du-page` `scrollTop` through
  `createRouteScrollMemory()` (`deng-navigation.mjs`), saving before route exit
  and restoring after re-render on pop or tab switch.

Same-entry state updates keep the current scroll position untouched. Screens
that omit `route` metadata share a single unkeyed scroll container and reset to
top on tab changes.

#### Card transitions and shared elements

- On the parent, apply `.dengCardSource("story.7")` to the whole tappable
  card. On the child, set `sourceID` to `"story.7"`. Use nil or null on a
  root page. Both screens must allow public exits. The viewport pairs a
  direct push and pop on the same tab. Opening uses the visible source
  bounds. Back measures the parent again. A missing, duplicated or
  offscreen card falls back to a regular page transition.
- To move a picture between layouts, mark the resizable artwork at both
  ends with the same unique ID. Use a separate ID for the enclosing card.
  The viewport draws the picture above the moving pages and interpolates
  its position and size. Leave its accessible description on the parent.
  Avoid controls, input, side effects and private data in this layer.
- In SwiftUI use `Image("cover").resizable().dengSharedElement("cover.7").frame(width: 48, height: 48)`.
  In Compose use `Modifier.size(48.dp).dengSharedElement("cover.7")`.
  Change the size on the detail page and keep the ID. Reuse the same
  aspect ratio. Scrolling alone should update the position immediately.
- Compose apps using only `Modifier.dengRouteTransition` can continue to
  use it for page slides. Use `DengRouteViewport` for card or artwork
  matching. It installs the modifier internally.

**Privacy.** Exits are opt-in. Enable them only on public surfaces. iOS uses
a short-lived visual snapshot of the enclosing scroll view. Compose alternates
two render layers. Neither creates a second live page. Keep exits disabled for
private notes, pictures, transaction inputs and confirmations. A change across
this boundary can fade the incoming content without retaining a private page.
Keep private controls outside the public subtree even when they are transient.
Use a system sheet for a modal task.

**Smaller interactions.** For a single arriving message, or a host without a
route projection, use `.dengArrival(on: key, style: .reply)` in SwiftUI or
`Modifier.dengArrival(key, DengArrival.Reply)` in Compose. The other styles are
page, detail and returning. This modifier animates only the incoming content.
Avoid stacking it on a paired viewport. For buttons, use
`.buttonStyle(DengPressStyle())` or `Modifier.dengClickable(onClick = open)`
before the Compose background. Press scale is bounded from 0.90 to 1.
Apply motion preferences to a common ancestor to include sheets.

**Check a build.** Scroll a public detail, open a second page and go back.
Watch a recording frame by frame. Both pages should be visible halfway
through, with the earlier scroll position intact. Interrupt a transition,
cancel an edge swipe, change tabs and dismiss a sheet. Check the final path
and try the same actions with reduced motion. Check a private field with
fictional data and verify that its outgoing pixels disappear immediately.

### Inspecting a motion frame

Use [`UiMotion::sample`](../ui/motion.mbt) in a MoonBit test or ask a semantic session for the same prediction. The command is read-only. It samples the group's effect at a hypothetical time after a value change. It does not advance a clock or report whether any particular view is currently animating.

```js
const input = { cmd: 'layout', width: 390, elapsed_ms: 110 }
const frame = journal.command(input).groups[0].frame
const burst = journal.command({ ...input, since_previous_ms: 100 }).groups[0].frame
```

For Reader's 220 ms EaseOut summary, the first frame has about 0.685 progress and opacity, 1.89 units of downward offset and scale 1. Opacity multiplies the value's resting opacity. The second query models a change 100 ms after the previous change to the same value. It returns full opacity, zero offset and unit scale. Set `reduce_motion: true` for the settled state. Both time inputs accept finite nonnegative milliseconds. Supply `elapsed_ms` whenever using `since_previous_ms`.

The [shared fixture](../ui/__snapshot__/motion.json) covers three timing curves, disabled motion and interruptions. Apple and Android unit tests compare their native easing functions and transforms against the MoonBit samples. The [Chrome suite](../hosts/web/reading.test.html) pauses running animations at a quarter, half and three quarters of their duration and compares computed opacity and transform matrices to the session. Native tests verify values after interaction and timing functions separately. They do not measure compositor output.

## Typed events

Derive `ToJson` and `FromJson` on a MoonBit event enum. Wrap it with `@ui.ui_event(Event::SetGoal(Twenty))` and decode with `@ui.decode_event` in the app spec.
The wire value is `{"event":["SetGoal","Twenty"]}`. The object preserves the distinction between an enum carrying data and the bridge's top-level array of batched events. Existing object events can still use `@ui.ui_dispatch`. Validate allowed choices and permissions in the reducer or decoder even when the UI disables an action.

## Controlled text fields

Use the [executable search form](../ui/README.mbt.md) for a complete MoonBit reducer, page and headless interaction test. Declare a field in the same section as other controls.

```mbt
let field = @ui.text_field(
  "query", Literal("Search"), model.query, placeholder=Literal("Part name"),
)
```

Supply a nonempty accessible label even when a placeholder is present. Both accept translation keys. The field supports one line of plain text and an optional `disabled=true`. SwiftUI, Compose and the browser keep native focus, selection and keyboard handling. The browser waits for composition to finish before sending an edit. Native keyboards can also send intermediate values. Publish the new text immediately and debounce expensive effects separately.

Use `@ui.decode_input_event(raw, on_input)` (or `on_input` on `@ui.app`) in the app spec. Value-producing controls (`text_field`, `text_area`, `slider`, and `date_picker`) emit a single unified envelope `{"$dengui_input":{"id":"...","kind":"text"|"text_area"|"slider"|"date","value":...}}`, decoded to `(String, UiInput)` (`Text(String)`, `Number(Double)`, `Date(String)`). Return a typed event or reject the edit. Ordinary `@ui.ui_event` actions still decode as before. Use a distinct control ID for each intent across screens and sheets. Validate IDs and model-dependent restrictions in the application. Keep sensitive data out of these controls because events, debug traces, snapshots and individual control queries can include the value.

### Sliders, date pickers, menus, row actions & pull-to-refresh

- **Continuous or stepped values**: `@ui.slider(id, title, value, min~, max~, step~, label~, disabled~)` dispatches `UiInput::Number(Double)`. Web, Apple SwiftUI, and Android Jetpack Compose keep local drag state updated at display refresh rate while throttling `$dengui_input` dispatch to 32 ms intervals and flushing the final value on drag end.
- **Calendar & time values**: `@ui.date_picker(id, title, value, mode=Date|Time|DateTime, min~, max~, disabled~)` dispatches `UiInput::Date(String)` using canonical ISO civil formats (`YYYY-MM-DD`, `HH:MM`, `YYYY-MM-DDTHH:MM`).
- **Context/dropdown menus**: `@ui.menu(id, title, icon~, disabled~, actions~)` presents platform menu actions (`Array[UiButton]`) without cluttering the form.
- **Row secondary actions**: `@ui.ui_row(..., actions=[...])` attaches swipe/context actions on Apple, long-press + overflow menu on Android, and inline action buttons on Web (`row_action` targets in `UiSession`).
- **Page pull-to-refresh** uses `on_refresh?` and `refreshing~` on `@ui.ui_page` (or `refresh` on `UiLayout`). Web supports both a downward touch pull at the top and the header button. Both use the `$refresh` target in `UiSession`.

The [shared fixture](../ui/rows/__snapshot__/inventory.json) includes editable and disabled fields and an expected edit generated by MoonBit. The host tests use this fixture for keyboard editing on iOS, cursor movement on Android, editing and refocusing on macOS, and composition events and focus in Chrome. The [session tests](../ui/text_field_test.mbt) cover hidden, disabled and stale targets. Upgrade the host before emitting `text_field` and handle `TextField` in exhaustive matches on `UiItem`.

### Multiline text

For a note, message or profile, keep the entire text in the model.

```mbt
let bio = @ui.text_area(
  "bio", Literal("Bio"), model.bio,
  placeholder=Literal("Tell your story"), min_lines=2, max_lines=5,
)
```

Supply `on_input=(id, input) => ...` to `@ui.app`, `@ui.app_with_selector`
or `@ui.decode_input_event`. A multiline text area sends `kind: "text_area"` inside
`{"$dengui_input":{"id":"bio","kind":"text_area","value":"a\nb"}}` and
decodes as `UiInput::Text(text)`. Both the constructor and decoder convert CRLF and bare CR to LF.
The [profile example](../ui/driver/fixtures/navigation/navigation.mbt)
handles text fields, text areas, sliders, and date pickers in one reducer.

The default height range is 3–8 lines. `min_lines` is clamped to 1–64 and
`max_lines` to 2–64, with the upper bound at least the lower bound. The
editor scrolls when full. The bounds never truncate text. Browsers with
`field-sizing: content` grow the textarea as you type. Other browsers
start at `min_lines` and support scrolling and vertical resizing. The
hosts retain native selection, focus and keyboard behavior. Update the
renderers before emitting `text_area` and add `TextArea` to exhaustive
`UiItem` matches.

`inspect` and `content` omit field values. An explicit `control` request
includes the last presented text. Individual edits, traces and snapshots
can contain the entire value. Use these controls for plain text only.

## Headless and Web commands

Create one `@ui.UiSession::new()` per mounted screen. Call `session.present_layout(page)` for typed MoonBit pages or `session.present_json(step.slices["journal"])` for a wire slice. The latter checks style and group coverage as well as IDs, sheet links and picker values before replacing the screen. Use `present(screen)` for interaction-only tests without layout queries. An error leaves the previous session intact. Call `clear()` on removal or to hide a rejected screen, as the Web host does.

The [headless test](../demos/reading/reading_test.mbt) passes JSON to `session.command` and dispatches each returned `event_json` once.
The Web mount handles dispatch itself. In the served build, try the following in the browser console.

```js
const { journal, core } = await import('./reading.js')
journal.command({ cmd: 'layout', width: 1024, font_scale: 1.5, reduce_motion: true })
const before = journal.command({ cmd: 'control', id: 'goal', option: '50' })
journal.command({ cmd: 'activate', id: 'goal', option: '50', rev: before.rev })
journal.command({ cmd: 'activate', id: 'log', rev: journal.command({ cmd: 'state' }).rev })
core.getViewModel()
```

| Command | Behavior |
| --- | --- |
| `inspect` | Returns the UI revision, screen, sheet, confirmation and currently reachable controls. Event payloads stay private. |
| `actions` | [Discover commands](./projects.md#discover-available-actions) with the current revision. Use `role` and `id` to select static actions, or `key` and a bounded range for paged actions. Fields have no default value. |
| `content` | Reads display items from the foreground surface. Optional `pane` selects a visible `page` or `detail`. Defaults to offset 0 and limit 20, with a maximum of 100. Returns `title`, `offset`, `total` and `items` with section IDs. A pending confirmation blocks this read. Field values and event payloads are omitted. |
| `control` | Looks up one `id` and optional picker `option`. Returns the same metadata as `inspect` for that target, including disabled and selected flags. A text field also returns the last presented `value` at the top level. |
| `edit` | Requires `rev`, a reachable and enabled field `id` and a string `value`. Use one line for `text_field`. Use LF or CRLF for `text_area`. An empty string clears either field. Returns an edit event. The next presented screen supplies the updated value. |
| `rows` | Inspect the foreground list without scrolling. For the other visible list in a split view, pass `key` from `page_row_source`. Defaults to offset 0 and limit 20, accepts 1–100 rows. Returns `rev`, `generation`, `total`, `offset`, `next_offset` and `items`. Retain `key` when present or fall back to `row_source`. Optional `generation` and `rev` must match. |
| `row_control` | Reads one active row action by `key`, zero-based `index` and `generation`. Returns control metadata, including its ID, without scrolling or exposing the business event. |
| `activate_row` | Requires the same address plus the observed control `id` and UI `rev`. A row marked `requires_confirmation` returns `confirm` and `confirm_row` and withholds the event until acceptance. |
| `state` | Returns modal state and revision without enumerating controls. |
| `layout` | Predicts root groups for the supplied safe `width` including page insets. Returns `content_leading`, `content_width`, `gap` and each group's section IDs, columns, `column_width`, `row_count` and motion. Optional `font_scale` defaults to 1 and `reduce_motion` to false. Add `elapsed_ms` for a [frame prediction](#inspecting-a-motion-frame). Hidden roots reject queries. |
| `activate` | Requires `rev`, `id` and a picker `option` where applicable. Hidden, disabled and already selected options are rejected. |
| `confirm`, `cancel` | Require `rev` and a pending confirmation. Only `confirm` executes the action. |
| `dismiss` | Requires `rev` and an open sheet with no pending confirmation. |

Read a fresh revision before each action. Presenting a new screen, clearing it or accepting a mutation advances the UI revision independently of core revisions. Read commands leave it unchanged. Dispatch can cause a synchronous presentation before a Web command returns. During confirmation, other controls are unreachable. Replacing the screen cancels pending confirmation. Clearing a slice also closes its sheet. Core traces record dispatched events. Local dialog navigation is covered separately by UI tests.

For paged commands in MoonBit use `@rows.command(session, core, input)`. Dispatch a returned `event_json` once and present the resulting screen slice if changed. In the Web host, open the sample history and use the mounted journal. Unmounted rows are still addressable. Closing the sheet or opening a confirmation makes them unavailable.

Start with `rows` to discover the count and generation without reading core slices. Every item has an index, ID, role, label, subtitle and value. Interactive rows also expose the disabled flag, `action`, and secondary `actions`. Only an enabled interactive `row` accepts activation. To continue, pass the returned `next_offset` as `offset` and retain the key, revision and generation. A null cursor ends the list. On a stale result, inspect again before acting.

```js
const {journal} = await import('./reading.js')
const page = journal.command({cmd:'rows', limit: 5})
const target = page.items?.find(row => row.role === 'row' && !row.disabled && row.clickable)
if (target) {
  journal.command({
    cmd: 'activate_row', key: page.key ?? page.row_source, generation: page.generation,
    rev: page.rev, index: target.index, id: target.id
  })
}
```

Run `moon test demos/reading ui/rows --target native --deny-warn` to check the reducer and the [wire snapshot](../demos/reading/__snapshot__/journal.json) consumed by both native host suites. After building Web, run `moon run hosts/web/test-reading.mbtx` with Python 3 and Chrome available. Set `CHROME_BIN` if Chrome is outside your PATH. This checks offline mounting, 320/360/771/772/1024px viewports, large text, motion, cancellation, stale commands and seven-event replay.

## Large lists

For fixed-height data use `@ui.row_window(count, row_height=52, viewport=756, scroll=offset)` before constructing rows. Render only `start..<end` at the returned absolute `offset` in a scroll surface of height `extent`. Four rows on each side are prefetched by default. Hosts with a physical height limit can pass `extent_limit` to map their scroll range proportionally to the logical list. The [orders example](../demos/gui_bench/orders.mbt) uses eight million physical pixels to keep the last of a million rows reachable.

When all elements need to remain in the document, the Web host has two [DOM helpers](../hosts/web/deng-keyed.js). Give `reconcile(parent, next)` a dedicated parent and an array of unique elements in display order. Reuse the same element for each surviving semantic ID. The reconciler skips matching prefixes and suffixes and retains a longest common subsequence to minimize moves.

For a fixed-height list inside a scrolling element, `bindFixedRows` keeps the same identities in ordered blocks. It reserves space for every row and lets the browser skip layout of distant blocks. This still uses memory proportional to the row count. The row height must include all spacing.

```js
import { bindFixedRows } from './deng-keyed.js'
const list = bindFixedRows(scrollPort, rowsContainer, 52)
list.update(orderedElements)
// Before unmounting the list
list.destroy()
```

### Wrapping content

Use [`MeasuredRows`](../ui/measured_rows.mbt) for a fixed ordering of variable-height rows. A sparse Fenwick tree stores deviations from the estimate for blocks of 32 rows. A block stores its first exception inline and allocates a fixed array when another row differs. Construction needs no per-row storage. Lookups and updates take logarithmic time. Measurements accumulate as new rows are visited.

1. Create one index per list and available width. Use `window` to place the mounted range as above.
2. Capture `rows.anchor(scroll~, viewport~, gap=12.0)` before measuring if cards are spaced 12 units apart. The default gap is zero. Call `rows.measure(i, height)` with the logical height including the following gap. Omit spacing after the final row. If the viewport starts in a gap, the next visible row becomes the anchor with a negative inset equal in magnitude to the remaining space.
3. Call `rows.restore(anchor, viewport~)` once after the batch. This keeps the leading row and inset where possible, or pins the bottom when already at the end. On width changes capture with the old index and restore with a fresh one. Use the same `extent_limit` throughout.
4. Restore `@ui.RowAnchor::at(i)` to seek to a zero-based row. Near the end the scroll offset is clamped so the viewport stays full.

On Web, [`bindMeasuredRows`](../hosts/web/deng-keyed.js) runs this loop with a [MoonBit JS module](../hosts/web/measured/entry.mbt) and `ResizeObserver`. Give the list a dedicated scroll container with a bounded height and `overflow:auto`. Return one element without margins per item. A call to `read` must synchronously return exactly the requested items.

The browser can round `scrollTop` by a fraction of a pixel. With a compressed scrollbar this can shift content several logical pixels. The binding keeps the precise anchor until the scroll position changes, compensates for rounding when placing the mounted block and preserves the anchor on reflow. See the [million-message measurements](./gui-bench.md#one-million-wrapping-messages).

```js
import { bindMeasuredRows } from './deng-keyed.js'
import * as index from './measured.js'

const { count, generation } = core.getSlices().feed
const list = bindMeasuredRows(port, {
  index, count, gap: 12, estimate: width => width < 480 ? 135 : 85,
  read: (offset, limit) => core.readRows('feed', offset, limit, generation).items,
  render: (item, i) => renderCard(item, i),
})
if (count) list.scrollToRow(count - 1)
// On unmount or before replacing the source
list.destroy()
```

The [dashboard](../hosts/web/dashboard.js) bundles the JS module and exports the optional `deng_rows` bridge function. [`Slice::rows`](../core/rows.mbt) projects a pure, immutable key into a count and an item accessor. Include all dependencies of both in the key. The ordinary step carries just the list descriptor. Hosts can read up to 100 items per call with `Core::read_rows`. The [agent protocol](./agent-native-v2.md#commands) supports the same reads. Recreate the binding on generation changes, including reorders. Only mounted cards participate in browser find and accessibility traversal. Use full rendering when the whole document must be available at once.

## Primitive Mapping

| `dengui/ui` | Apple (`DengSemanticUI.swift`) | Android (`DengSemanticUI.kt`) |
| --- | --- | --- |
| `UiScreen` + `UiTitleMode` + `refresh` | `NavigationStack` + `List(.insetGrouped)` / `ScrollView` + `.refreshable` | `Column` + `TopAppBar` + `PullToRefreshBox` + `LazyColumn` |
| `UiSection` (+ `composition`) | `Section(header:footer:)` or `DengNodeView` (page & sheet) | Grouped `Surface` or `DengComposition` (page & sheet) |
| `NodeSpec` (`wrap` / `scroll` / `weight` / `elevation`) | `DengFlowLayout` / `ScrollView` / proportional `Layout` / `.shadow` + dark hairline highlight | `FlowRow` / `horizontalScroll`–`verticalScroll` / `Modifier.weight` / `Modifier.shadow` + dark hairline highlight |
| `UiGradient` & `UiMaterial` (`Thin` / `Regular` / `Thick`) | `LinearGradient` / `EllipticalGradient` + `.thinMaterial`/`.regularMaterial`/`.thickMaterial` | Adaptive `ShaderBrush` + M3 tonal `surfaceColorAtElevation` surfaces (CSS gradients + `backdrop-filter` on Web) |
| `@ui.custom_slot(id, slice, fallback, ratio~=)` | Embedded `DenguiView(..., customSlot:)` view with neutral fallback | Embedded `DengSemanticScreen(..., customSlot =)` composable with fallback (Web `renderCustomSlot`) |
| `UiToast` (`@ui.ui_toast` / `ui_page(..., toast?=)`) | Bottom `.regularMaterial` floating toast overlay + `.task` auto-dismiss | Bottom M3 floating `Surface` toast + `LaunchedEffect` auto-dismiss (Web `.du-toast`) |
| `UiSearch` (`@ui.ui_search` / `ui_page(..., search?=)`) | Top search input bar (`TextField` + clear button + `.onSubmit`) | Top M3 search `OutlinedTextField` (`ImeAction.Search` + clear icon; Web `.du-search`) |
| `UiFocus` (`@ui.ui_focus` / `ui_page(..., focus?=)`) | `DengFocusRelay` + `@FocusState` keyed by `(id, seq)` | `DengFocusRegistry` (`LocalDengFocusRegistry` + `FocusRequester`) keyed by `(id, seq)` (Web `focus()`) |
| `UiShortcut` (`@ui.ui_shortcut` / `ui_page(..., shortcuts?=)`) | Hidden zero-size `Button`s with `.keyboardShortcut(_:modifiers:)` | Root `.onPreviewKeyEvent` matching `Primary` (`Ctrl`/`Meta`), `Shift`, `Alt` (Web `window` `keydown`) |
| `@ui.hero`, `@ui.metric_strip`, `@ui.empty_state` | Pure MoonBit helpers expanding to `NodeSpec` compositions | Pure MoonBit helpers expanding to `NodeSpec` compositions |
| `UiItem::Row` (+ `action`, `actions`) | Display / `Button` row + `.swipeActions` & `.contextMenu` | M3 list row + `combinedClickable` long-press & overflow `DropdownMenu` |
| `UiItem::Picker` | `Picker` (`.segmented` / `.menu`) | `SingleChoiceSegmentedButtonRow` (collapses vertically >= 1.3x font scale) |
| `UiItem::Slider` | `Slider` (`$dengui_input` `"slider"`) | M3 `Slider` (`$dengui_input` `"slider"`) |
| `UiItem::DatePicker` | `DatePicker` (`$dengui_input` `"date"`) | M3 `DatePickerDialog` / `TimePicker` (`$dengui_input` `"date"`) |
| `UiItem::Menu` | `Menu` with action `Button`s | M3 `DropdownMenu` of `DropdownMenuItem`s |
| `UiItem::Toggle` | `Toggle` | M3 `Switch` row |
| `UiItem::Progress` | Linear `ProgressView` | `LinearProgressIndicator` with range and state description |
| `UiItem::Graphic` | `Canvas` with an accessible label and value | Cached paths and image semantics |
| `UiItem::TextField` | Labeled `TextField` | M3 `OutlinedTextField` |
| `UiItem::Banner` | Inline status/error row + Retry | `Surface` banner + `Icons.Rounded.WifiOff`/`Sync` |
| `UiItem::Button` + `UiConfirm` | `Button(role:)` + `.alert` or `.confirmationDialog` | M3 `Button`/`OutlinedButton` + `AlertDialog` |
| `UiSheet` | `.sheet` + `NavigationStack` | `ModalBottomSheet` |

## Escape-Hatch Rule

Do **not** cram custom visual canvases, complex timelines, or bespoke gestures into `dengui/ui`. Use native views alongside `view_slices` for bespoke surfaces (e.g., animated parallax onboarding, bubble chat streams, custom `FaceView` rendering via `avatarContent` slots), and use `dengui/ui` for form, account, settings, hub, and directory screens.

### Incremental `$values` Slot Patching & Native `view_slices`

The first host reply includes full slices, even when an event arrives before the first snapshot. On later steps, a mirrored `view_model` still contains full values. Only the `slices` delta can carry patches. Subscribers created during native slice delivery read the merged value.

When screen structure, layout, styles, actions, and IDs are unchanged and only leaf control or text values update, `@ui.app_with_selector` and `@ui.stored_app_with_selector` automatically emit a compact `{"$values": { ... }}` patch via `@core.Slice::select_with_patch`:

- `"$title"`: compact text (`"literal"` string or `{"kind":"key",...}`)
- `Row`: `<id>` (title), `<id>.$subtitle`, `<id>.$value`
- `Slider`: `<id>` (`Double`), `<id>.$label`
- `TextField` / `TextArea` / `DatePicker`: `<id>` (`String`)
- `TextField` / `TextArea` validation errors use `<id>.$error` (compact text or `null` to clear).
- `SearchPicker` uses `<id>` for the selected choice value (`String` or `null` to clear).
- `Toggle`: `<id>` (`Bool`)
- `Progress`: `<id>` (`{"completed": Int32?, "label": ...}`)

Structural or action changes transparently fall back to full `UiLayout` wire emission, while `Core::slice_raw`, `debug_command` (`"slice"`, `"slices"`), and trace checkpoints always materialize full screen JSON. All hosts keep their stored slice map merged while updating only narrow leaf slot states without re-evaluating parent layouts:

- **Web**: [`deng-semantic.js`](../hosts/web/deng-semantic.js) patches registered DOM slot elements in place and subscribes to auxiliary slices via `core.subscribeSlice(key, cb)`.
- **Apple SwiftUI**: [`DengSemanticUI.swift`](../hosts/apple/DengSemanticUI.swift) routes `$values` through `DengScreenBox` into `@Observable` `DengSlotCell` instances without firing `DengScreenBox.objectWillChange`. Auxiliary slices use `DenguiApplication.slice(_:initial:)` and `DenguiApplication.dispatchJSON(_:)`.
- **Android Jetpack Compose**: [`DengSemanticUI.kt`](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticUI.kt) routes `$values` through `DengSlotStore` (`LocalDengSlots` via `staticCompositionLocalOf`) using narrow `mutableStateOf` leaf cells so untouched parent/sibling composables do not recompose. Auxiliary slices use `rememberDengSlice(core, key, initial, decode)`.

#### Control IDs

Give each search field, shortcut, toast action and page control a unique ID. Split panes share this space. Modal sheets have their own controls. When enabled, refresh, search submission, toast dismissal and field submission also reserve `$refresh`, `$search_submit`, `$toast_dismiss` and `<id>.$submit`, respectively. `UiSession` rejects a conflicting presentation and keeps the previous page active.

#### Embedding native custom views (`@ui.custom_slot`)

To place a bespoke native canvas, map, waveform, or gesture surface inside a shared composition tree while reading its data from an auxiliary `view_slices` entry, emit `@ui.custom_slot(id, slice, fallback, ratio~=1.8)` inside `@ui.composed_section`:

- **Apple**: Pass `customSlot: { slot in ... }` to `DenguiView(app, customSlot:)`, returning an `AnyView?` subscribed to `app.slice(slot.slice, initial: ...)`.
- **Android**: Pass `customSlot = { slot -> { ... } }` to `DenguiView(core, customSlot = ...)` or `DengSemanticScreen(..., customSlot = ...)`, reading `rememberDengSlice(...)`.
- **Web**: Pass `renderCustomSlot(slot)` to `mountSemantic(..., { renderCustomSlot })` (return a DOM `Element` or `{ element, destroy }`), or declare `"web_slots": "web/slots.js"` in `dengui.json`; unmounted slots automatically run `destroy()`.

When a host omits `customSlot` / `renderCustomSlot` or returns `nil` / `null`, every host renders the accessible `fallback` label cleanly. See the [Hybrid CustomSlot + `view_slices` Guide](./hybrid-custom-slot.md) and [`demos/hybrid_wave/`](../demos/hybrid_wave/wave.mbt) for a complete runnable walkthrough.

#### Transient feedback (`@ui.ui_toast`)

Pass `toast=@ui.ui_toast(id, message, tone~=Default, duration_ms~=3000, action?=..., on_dismiss?=...)` to `@ui.ui_page(...)` to show a non-blocking bottom toast overlay:

- Key auto-dismiss by `toast.id` (`duration_ms=0` keeps the toast visible until dismissed by the user or cleared by state).
- Optional `action` (`UiButton`) and `on_dismiss` (`UiAction`) are indexed by `UiSession` under roles `"toast_action"` (`btn.id`) and `"toast_dismiss"` (`"$toast_dismiss"`).
- Any change to `toast` bails out of `$values` slot patching cleanly so overlays appear immediately, while unrelated `$values` slider/text updates leave an active toast intact.

#### Page search, programmatic focus & keyboard shortcuts

Desktop and searchable mobile pages can declare page-level input ergonomics directly on `@ui.ui_page(...)`:

- **Page Search Bar (`search? : UiSearch`)**: Construct with `@ui.ui_search(id, value, placeholder?=..., disabled~=false, on_submit?=...)`. Edits emit `$dengui_input` (`kind: "text"`, routed through `on_input` under `id`), render a native clear button when non-empty, and fire `on_submit` on Return / Search key (`"$search_submit"` in `UiSession`).
- **Programmatic Focus (`focus? : UiFocus`)**: Construct with `@ui.ui_focus(id, seq)` (`seq >= 1`). Hosts deduplicate by `(id, seq)` so focus moves once when `seq` increments without stealing focus on unrelated re-renders.
- **Keyboard Shortcuts (`shortcuts~ : Array[UiShortcut] = []`)**: Construct with `@ui.ui_shortcut(id, key, action, modifiers~=[Primary], label?=..., allow_in_input~=false)`. `UiKeyModifier::Primary` maps cleanly to `⌘` on Apple (`macOS`/`iPadOS`), `Ctrl` on Android, and `Meta || Ctrl` on Web; `key` accepts `"a".."z"`, `"0".."9"`, `"enter"`, `"escape"`, `"slash"` (`"/"`), `"backspace"`, and `"tab"` (max 32 per page). Hosts guard against IME composition, active confirmations, modal sheets, and bare-key collisions inside focused text inputs when `allow_in_input` is `false`.

#### Form fields & searchable picker (`@ui.search_picker`)

`@ui.text_field` and `@ui.text_area` support production form workflows while preserving the default v1 wire shape when optional parameters are left at their defaults:

- **`secure~ : Bool = false`** (`text_field` only): Renders a masked password field (`SecureField` on Apple, `PasswordVisualTransformation` on Android, `<input type="password">` on Web) and omits the field value from `UiSession` control lookups (`"secure": true`).
- **`keyboard~ : UiKeyboard = Default`** (`text_field` only): `Default`, `Email`, `Number`, `Decimal`, `Phone`, `Url` mapped to native keyboard types / Web `inputmode`.
- **`submit_label~ : UiSubmitLabel = Default` & `on_submit? : UiAction`** (`text_field` only): Sets the return-key label (`Done`, `Next`, `Go`, `Search`, `Send`) and exposes `<id>.$submit` in `UiSession`. Pair `on_submit` with `ui_page(..., focus=@ui.ui_focus(next_id, seq))` to advance through multi-field forms.
- **`error? : UiText`** (`text_field` and `text_area`): Shows an inline validation error message, marks the control invalid (`aria-invalid` / `isError` / red border), and patches cleanly via `$values` under `<id>.$error` (including `null` to clear).

For long single-choice lists (countries, time zones, members), use `@ui.search_picker(id, title, options, selected?=..., placeholder?=..., clearable~=false, disabled~=false)` with `@ui.choice(value, label, detail?=..., icon?=...)`:

- Hosts present a native searchable picker (SwiftUI `.sheet`, Compose `AlertDialog` with `LazyColumn`, Web `<dialog>`) and filter locally by `label`, `detail`, and `value` with zero round trips per keystroke (1–2,000 unique non-empty single-line choices).
- Selecting a choice emits `$dengui_input` with `kind: "choice"` decoded as `UiInput::Text(value)`; clearing a `clearable` picker emits `Text("")`.
- Updating `selected` (including clearing to `null`) patches in-place via `$values` without rebuilding the surrounding section.

#### Sticky section headers, drag-to-reorder & data tables (`@ui.data_table`)

**Sticky headers** require a `header`. Pass `sticky_header=true` to `@ui.ui_section` or `@ui.composed_section`. Use a single-column group for consistent pinning across hosts.

**Reordering** is available on a non-composed `@ui.ui_section` with `reorderable=true`. Give each item a stable ID and omit dividers. The section ID is itself an input target, so keep it distinct from all control IDs on the same surface. Drag a handle or, on Web, focus it and press `Alt+ArrowUp` or `Alt+ArrowDown`. The resulting `$dengui_input` event has kind `"reorder"` and carries the complete ordered list of item IDs. Handle `UiInput::Reorder(ids)` by updating the model and rendering the items in that order.

**Tables** support horizontal scrolling, optional striping, column alignment and row actions. Supply 1–24 columns and up to 500 rows, with one cell per column. Optional column widths range from 40 to 600. Column IDs and row IDs must each be unique within the table. An actionable row also needs a unique control ID on its surface.

```mbt
let table = @ui.data_table(
  "metrics",
  Literal("Services"),
  [
    @ui.table_column("name", Literal("Service"), width=160),
    @ui.table_column("ms", Literal("Latency"), align=End, sortable=true),
  ],
  [
    @ui.table_row("api", [Literal("API"), Literal("18")]),
    @ui.table_row("worker", [Literal("Worker"), Literal("42")]),
  ],
  sort=@ui.table_sort("ms", Ascending),
  striped=true,
)
```

Selecting a sortable header emits a `$dengui_input` event of kind `"sort"`. Handle `UiInput::Sort(column, direction)` by sorting the underlying data and passing the new rows and `sort` state back to the table. The host uses `sort` to display the indicator and choose the next direction.

#### Cross-platform interaction regression

The [CI workflow](../.github/workflows/ci.yml) builds the [same fixture](../ui/driver/fixtures/lists/lists.mbt) for headless Chrome, an iPhone simulator and an Android emulator. The tests drag tasks in both directions across a taller row, toggle latency sorting, select rows before and after horizontal scrolling, and check that pinned headers yield to the next section and leave the screen over the activity log.

Each test opens the editor from the log, filters the country picker, submits an invalid code, corrects it and saves with Enter. On return it compares the screen position of `Log 13` with its position before navigation. Reopening the editor checks that the submitted values survived the round trip. This exercises in-memory push and pop within one session.

Run from the repository root with `DENGUI` pointing to the current CLI. For Chrome set `CHROME_BIN` if the executable is not named `google-chrome`. For native tests use a booted portrait phone with default text size. CI uses an iPhone 17 and a Pixel 7 API 36 emulator. Set `ANDROID_SERIAL` to the test emulator and `ABI` to its architecture (`x86_64` in CI, `arm64-v8a` on Apple silicon).

```sh
SOURCE=ui/driver/fixtures/lists/lists.mbt
APP=org.dengui.preview.plists

# Chrome with a temporary profile and local DevTools port
"$DENGUI" build web --source "$SOURCE"
moon run hosts/web/test-interactions.mbtx

# Android emulator
"$DENGUI" build android --abi "$ABI" --source "$SOURCE"
"$ANDROID_HOME/platform-tools/adb" -s "$ANDROID_SERIAL" install -r "dist/$APP/android/$APP.apk"
moon run hosts/android/test-reading.mbtx lists

# iOS simulator with XcodeGen
"$DENGUI" build ios --source "$SOURCE"
xcrun simctl install "$DENGUI_SIMULATOR_UDID" "dist/$APP/ios/$APP.app"
mkdir -p _build/lists-ios-ui
xcodegen generate -s hosts/ios/catalog-tests.yml -r _build/lists-ios-ui -p _build/lists-ios-ui
xcodebuild -project _build/lists-ios-ui/CatalogTests.xcodeproj -scheme Lists \
  -destination "platform=iOS Simulator,id=$DENGUI_SIMULATOR_UDID" \
  -derivedDataPath _build/lists-ios-ui/DerivedData -parallel-testing-enabled NO test
```
