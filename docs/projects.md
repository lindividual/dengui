# One MoonBit UI project, four targets

Build the CLI from a local dengui checkout with MoonBit installed. Keep
the executable in the checkout so it can find the hosts and templates.
If you move the executable, export `DENGUI_DIR` pointing to the checkout.

```sh
moon build --target native --release scripts/cmd/dengui
DENGUI="$PWD/_build/native/release/build/scripts/cmd/dengui/dengui.exe"
"$DENGUI" new ../Notes --ui --name 'Notes' --id org.example.notes
cd ../Notes
moon test client
"$DENGUI" inspect --width 390
"$DENGUI" dev --open
"$DENGUI" build web
```

The CLI accepts `--project path/to/app` when called from another directory.
A module can contain several app directories. Keep each `dengui.json`,
`agent/` package and entry under its own app directory. Moon resolves the
enclosing module. The [journal](../demos/reading/dengui.json) is one such
app. Run `"$DENGUI" inspect --project demos/reading --width 390` from the SDK.
Use an empty directory for `new`. Without `--ui`, the legacy command still
creates a core package inside an existing module.

## Single-file apps

Start with one `.mbt` file exporting
`pub fn runtime() -> @core.Core[Model, Event]`. The CLI supplies the
`@core`, `@ui` and optional `@rows` packages and generates host entry
points in a temporary workspace. It reads only that file. For other
imports, assets or multiple client files use a standalone project.

The [orders client](../demos/gui_bench/catalog/catalog.mbt) has a
million-row source. Try its last two orders, an iPhone-sized safe area
and a native build from the SDK root.

```sh
SOURCE=demos/gui_bench/catalog/catalog.mbt
"$DENGUI" inspect --source "$SOURCE" --commands '{"cmd":"rows","offset":999998,"limit":2}'
"$DENGUI" inspect --source "$SOURCE" --width 874 --height 402 --safe-area 0,62,21,62
"$DENGUI" build web --source "$SOURCE"
"$DENGUI" build macos --source "$SOURCE"
"$DENGUI" build ios --source "$SOURCE"
"$DENGUI" build android --source "$SOURCE" --abi arm64-v8a
"$DENGUI" new ../Orders --source "$SOURCE" --id org.example.orders
```

`--source` and `--project` select different input formats. A file preview
uses the `main` slice and a temporary application ID derived from the file
name. In this example, build results go under
`dist/org.dengui.preview.pcatalog/`. Files of the same name share an ID.
Read the reported ID for mixed case, punctuation and Unicode filenames.
They use an encoded or shortened stem so generated files fit the output
directory and special characters stay distinct from literal escape text.
Use `new --source` to adopt the client into an editable project with its
own ID. The generated client has no dependency on the original file.

### Capture a rendered window

Each capture runs a fresh app. Use a local test configuration for clients
that contact external services. Select one of the following hosts.

| Target | Requirements | Window |
| --- | --- | --- |
| `web` | Local Chrome, optionally set `CHROME_BIN` | `--width` and `--height` |
| `macos` | Xcode and a graphical session on a Mac | `--width` and `--height` |
| `ios` | Xcode, XcodeGen and a booted full-screen iOS simulator | `--device-id <UDID>`, `DENGUI_SIMULATOR_UDID` or the only booted iOS simulator |
| `android` | Android build tools, NDK and a full-screen emulator | `--device-id emulator-…` or `ANDROID_SERIAL` |

```sh
"$DENGUI" capture web --source "$SOURCE" --width 402 --height 874 --out dist/phone.png
"$DENGUI" capture web --source "$SOURCE" --width 874 --height 402 \
  --safe-area 0,62,21,62 --font-scale 1.5 --reduce-motion --out dist/landscape.png
"$DENGUI" capture macos --source "$SOURCE" --width 940 --height 740 --dark \
  --taps '["reverse","order-999999"]' --out dist/orders-dark.png
"$DENGUI" capture ios --source "$SOURCE" --taps '["reverse","order-999999"]'
"$DENGUI" capture android --source "$SOURCE" --dark --taps '["reverse","order-999999"]'
```

The JSON response includes the PNG path, screen, window size, scale,
appearance, activation count and visible controls. Each control has a
unique semantic ID within its pane, an `enabled` flag and a clipped
rectangle in logical units with a top-left origin. A segmented picker is
one control. On desktop hosts choose dimensions from 1 through 4096.
Mobile captures take their size and scale from the device. Multiply the
coordinates by `scale` for PNG pixels. The Mac probe also reports
`page_reads`. Its control markers and event counters are excluded from
regular app builds.

All four capture targets accept `--locale zh-Hans-CN` and `--rtl`.
The matching matrix fields are `"locale": "ar-EG"` and `"rtl": true`.
They apply only to the capture window. The test process reads back the
host's language tag and layout direction. Setting only a locale requests
left-to-right layout, so add `--rtl` to verify mirroring. `left_of`
always compares physical positions. See the
[translated page and matrices](./i18n.md#check-a-real-window).

### Text size, motion and safe areas

Use `--font-scale 1.6 --reduce-motion` to check a layout with larger
text and reduced motion. Captures leave the device settings unchanged.
These controls also work in a [window matrix](#verify-several-windows).

| Matrix field | Targets | Effect |
| --- | --- | --- |
| `"font_scale": 1.6` | Web, iOS and Android | Scales Web root text from 16 CSS pixels, sets Android's app configuration or picks the nearest iOS Dynamic Type category using the system body font |
| `"reduce_motion": true` | All four | Requests reduced motion in Chrome or in the native Dengui renderer and MoonBit environment |
| `"safe_area": [0,62,21,62]` | Web | Sets CSS insets in top, leading, bottom, trailing order, equivalent to `--safe-area 0,62,21,62` |

Read `font_scale` and `reduce_motion` for the applied values. An explicit
text size also records `requested_font_scale`. The two can differ on iOS,
where `dynamic_type` identifies the applied category. The mobile test
range is 0.5 through 4. Text scale is independent of pixel density.
The Mac keeps its native text size. All native windows retain their real
safe areas and system-owned transitions. Omit the text setting on mobile
to keep the device preference.

`--taps` accepts a JSON array of visible action IDs, including switches.
Use `inspect` for text entry and picker options. Missing, disabled or
ambiguous targets and failed activations stop the capture before replacing
the PNG. The CLI checks the reported appearance, number of received
actions, control rectangles, PNG dimensions and end marker.

Mobile capture installs a temporary test package with a separate ID and
removes it on exit. No physical devices are selected. `--dark` changes the
app appearance, leaving device settings alone. Keep the simulator or
emulator dedicated to the test. The PNG includes system bars. The iOS
runner uses XCTest and Android uses instrumentation touch events.

Each host reports the current `sheet` ID or `null`, including sheets
opened by a local action. `split` is true when the detail shares the window
with the list. The Mac probe composites the app's main content view and
its marked attached sheet at their actual relative positions. OS chrome,
compositor shadows and unrelated windows are excluded. During a modal
sheet only foreground controls can be tapped. An unmarked native dialog
stops the Mac capture. Use the [headless driver](../ui/driver/README.mbt.md)
to inspect confirmation actions, sample animations and address offscreen rows.
Captures are functional checks and include instrumentation overhead.

For a [two-pane window](./semantic-ui.md#open-details-from-any-row), both
columns are interactive. This capture opens one detail and switches records
without closing it.

```sh
"$DENGUI" capture web --source ui/driver/fixtures/detail.mbt \
  --width 804 --height 710 --taps '["message-3","message-1"]' --out dist/inbox.png
```

The [project tests](../scripts/test-project.mbtx) compare a file to its
generated project, verify the same safe width and row selection, exercise
real button geometry and protect the previous output on failure.

## Verify several windows

Run one set of interactions and layout checks across real renderers.
The first two examples use local Chrome. The others also need macOS, an
iPhone simulator and an Android phone emulator in portrait orientation.

```sh
"$DENGUI" verify --source ui/driver/fixtures/detail.mbt \
  --matrix ui/driver/fixtures/detail.windows.json
"$DENGUI" verify --project demos/reading --matrix demos/reading/accessibility.windows.json
"$DENGUI" verify --project demos/reading --matrix demos/reading/windows.json
"$DENGUI" verify --project demos/reading --matrix demos/reading/history.windows.json
"$DENGUI" verify --source ui/driver/fixtures/detail.mbt \
  --matrix ui/driver/fixtures/detail.platforms.json
"$DENGUI" verify --source ui/driver/fixtures/navigation/navigation.mbt \
  --matrix ui/driver/fixtures/navigation/scales.json --keep-going
```

The [detail cases](../ui/driver/fixtures/detail.windows.json) exercise
the last compact width, first split width, reselection and return from
a sheet. The [text size cases](../demos/reading/accessibility.windows.json)
check tap targets and alignment down to 320 logical pixels wide and up
to 150% text size. The [navigation and form cases](../ui/driver/fixtures/navigation/scales.json)
request up to 200% text on phones, check that the fields stay clear of
the bottom bar and verify the leading rail on Mac. Add `--only phone-large`
to run just the Chrome case. The [four-platform cases](../ui/driver/fixtures/detail.platforms.json)
repeat selection and save in native windows. The [journal cases](../demos/reading/windows.json)
record an entry and toggle the statistics twice. The [history cases](../demos/reading/history.windows.json)
open a local sheet and bookmark the new entry. Adapt the following matrix to your
own screen.

Each `verify` run builds the Web page, Mac app and iOS simulator app once
per target used. Android builds one APK per emulator ABI. An iPhone and
iPad in the same run share a simulator build. A failed build can be
retried by the next case with `--keep-going`.

Every case gets a fresh process and working directory. Mobile cases
install and remove the test package separately. Only the current request
goes to the simulator or emulator. The cache is discarded when the
command exits, so a source edit takes effect on the next run.

```json
{
  "taps": ["message-3"],
  "expect": { "screen": "inbox", "enabled": ["save"] },
  "cases": [
    {
      "name": "phone", "target": "web", "width": 390, "height": 812,
      "expect": { "sheet": "detail-3", "split": false, "hidden": ["message-1"] }
    },
    {
      "name": "tablet", "target": "web", "width": 804, "height": 710,
      "dark": true, "taps": ["message-1"],
      "expect": { "sheet": "detail-1", "split": true, "left_of": [["message-1", "save"]] }
    }
  ]
}
```

- Give each case a unique filename stem using letters, digits, `-` and `_`.
  Start with a letter or digit. Mobile cases accept `device_id` for
  targeting a particular simulator or emulator.
- Shared taps run before case taps. Both sets of expectations apply to
  the final window. `visible`, `enabled` and `disabled` require exactly one
  matching control. `hidden` requires zero matches. Each `left_of` or
  `above` pair must have non-overlapping frames on the specified axis.
- `min_size` maps IDs to positive `[width, height]` values in logical
  units. `aligned` compares pairs on `left`, `right`, `top`, `bottom`,
  `center_x`, `center_y`, `width` or `height`. Alignment allows one
  logical unit for rounding. Minimum sizes are strict. Both checks use
  visible control frames. A native control can report a smaller frame
  than its surrounding tap area.
- An omitted `sheet` skips the presentation check. Use `"sheet": null`
  to require dismissal. Set `"split": false` and a sheet ID for a modal
  or `"split": true` and a sheet ID for an inline detail.
- Open the returned `gallery` locally to compare PNGs, show control frames
  and inspect IDs. `report.json` contains relative image paths, device
  metadata and per-case issues. The default is a new directory under
  `dist/verify`. An explicit `--out` must name a new directory.
- A failed expectation publishes the evidence and exits nonzero. By
  default invalid input or a renderer failure stops before publication.
  Use `--keep-going` to record a failed render and continue with the other
  cases. Invalid matrices and output errors still stop the run.
- `failed_cases` lists names in matrix order. An expectation failure has
  `failure_kind: "expectation"` and a PNG. A rendering failure has
  `failure_kind: "render"`, an issue and a null `path`. Either kind makes
  the command exit nonzero. Run `--only phone,tablet` with the same matrix
  to isolate those two cases. Give each run a new output directory.

For example, share these expectations across devices to keep a pair of
buttons aligned while the rest of the page adapts. Widths can differ
between phones and tablets. Each pair is compared inside its own window.

```json
{
  "expect": {
    "left_of": [["log", "show_history"]],
    "aligned": {
      "width": [["log", "show_history"]],
      "center_y": [["log", "show_history"]]
    },
    "min_size": {"log": [100, 44], "show_history": [100, 44]}
  },
  "cases": [
    {"name": "phone", "target": "web", "width": 402, "height": 874},
    {"name": "mac", "target": "macos", "width": 940, "height": 740}
  ]
}
```

The [Reader matrix](../demos/reading/windows.json) and [sheet
matrix](../demos/reading/history.windows.json) extend this to the two
mobile hosts, including platform-specific minimums for native controls.

## Where to write application code

Edit `client/client.mbt`. The generated [client](../scripts/templates/ui/client.mbt.in)
contains the model, events, reducer and a single `view` returning
`@ui.UiLayout`. It uses native controls for editing the label, a metric, and
a reset with confirmation. A grid puts the two sections side by side when
they fit at the current font scale. The group motion is disabled when
the user requests reduced motion.

The [form tutorial](../ui/README.mbt.md) includes an executable example.
Use an immutable model and derive `Eq`. The `@ui.app` helper skips the view
and JSON encoder for an equal model and environment. Keep the view pure.
For a large model or background updates, use
[`@ui.app_with_selector`](../ui/README.mbt.md#choose-what-refreshes-the-page)
and derive `Eq` only for the page input. Additional
[`@core.Slice::select`](../core/README.mbt.md) projections and
[`@rows.source`](./semantic-ui.md#paged-sheets) lists can update independently.

The generated `app` package exports the MoonBit runtime to SwiftUI,
Compose and the browser. The small `agent` executable imports the same
`client.runtime()` for headless tests. Neither package contains platform UI.
Do not put app logic in a generated bundle under `dist/`.

Commit the client, app, agent, `moon.mod` and `dengui.json`. The generated
`moon.work` points to your local SDK and is ignored by Git. On a fresh
clone, run `"$DENGUI" link` inside the project before testing. The command
refuses to overwrite a different workspace. In a custom workspace, include
the project and the SDK as members yourself.

| Field in `dengui.json` | Meaning |
| --- | --- |
| `name` | Display name in the platform shell. Page titles are supplied by the MoonBit view. |
| `id` | Dotted app ID, for example `org.example.notes`. Each component begins with a letter and uses ASCII letters and digits. |
| `entry` | Relative path to the foreign library package, normally `app`. |
| `slice` | Name of the screen slice, normally `main`. Match the `key` argument of `@ui.app`. |

## Save drafts and preferences

Use [`@ui.stored_app`](../ui/README.mbt.md#save-a-draft-across-restarts)
for a small local record. The framework handles the initial read, pauses
writes on failure and coalesces edits while a save is pending. Use a
[typed projection](../core/README.mbt.md#store-part-of-a-model) to omit
navigation, transient errors and large lists. Give each owner its own key.
The platform stores are plain local storage. Keep secrets out of the record.

Run the [complete flow](../ui/driver/fixtures/storage/storage.steps.json)
from the SDK root.

```sh
S=ui/driver/fixtures/storage/storage
"$DENGUI" inspect --source "$S.mbt" --script "$S.steps.json"
```

The script flushes a series of edits, interrupts one final change and
relaunches the same screen at its previous viewport. Only committed
values survive. The [test host](./agent-native-v2.md#cold-restart) keeps
those values in memory until the end of the session.

## Inspect or replay a flow

An inspection starts a fresh core and prints one JSON report. Without a
script it returns the first 20 static items in the visible screen or sheet
and the reachable controls. With a width it also reports layout groups.
The first command updates the application environment. The read-only
`layout` command can preview a different width without changing the model.
The `viewport` response includes the usable width and height, text
scale, reduced motion preference and known size classes. Locale and
color scheme can be supplied with `--width` or set in a viewport command.

```sh
"$DENGUI" inspect --width 900 --height 650
"$DENGUI" inspect --width 900 --font-scale 1.5 --reduce-motion
"$DENGUI" inspect --width 390 --locale zh-Hans-CN --color-scheme dark
"$DENGUI" inspect --width 390 --explore
"$DENGUI" inspect --strings strings.json --width 390 --locale zh-Hans-CN
"$DENGUI" inspect --commands '{"cmd":"layout","width":390,"elapsed_ms":90}'
"$DENGUI" inspect --commands '{"cmd":"contrast","expect":{"passed":true}}'
```

Save the following array as `steps.json`. Run
`"$DENGUI" inspect --script steps.json` to edit the field, increment the
counter, open a confirmation, cancel and read the resulting value.

```json
[
  {"cmd":"edit","id":"label","value":"Pages","rev":1},
  {"cmd":"activate","id":"add","rev":"current"},
  {"cmd":"activate","id":"reset","rev":"current"},
  {"cmd":"cancel","rev":"current"},
  {"cmd":"content","offset":1,"limit":1,
   "expect":{"items":[{"item":{"id":"value-value-0","title":{"text":"1"}}}]}}
]
```

Check the top-level `ok` and the last response in `steps`. On error the CLI
exits with a nonzero status and stops before later commands. A stale numeric
revision fails. The `current` shorthand binds a step to the freshly observed
revision inside a synchronous batch. A live interactive session requires
the numeric revision. Queries for `content` are capped at 100 items and hide
event payloads and field values. Query `control` with a field ID to read
that field explicitly. Displayed labels and metrics can still contain
personal data. Use `rows` for a paged list on the active page or sheet.

Add an `expect` object to any command in a driver script to check its
response. Object fields not named by the check are ignored. Arrays match
by position and length. A mismatch returns a nonzero exit code, the
zero-based `failed_step` and a `mismatch` path such as `/groups/0/columns`.
The command already ran. Later steps stay unexecuted. If you supplied
`--width`, the inserted viewport step counts as step 0.

The [driver](../ui/driver/README.mbt.md) reports pending effects and active
subscriptions without executing host services. Use [requests and resolve](./agent-native-v2.md#simulating-a-service)
to simulate connectivity changes. [Advance virtual time](./agent-native-v2.md#virtual-time)
to test debounce, cancellation, intervals and timeouts. Add
`{"cmd":"audit","expect":{"passed":true,"settled":true}}` to check for
overlapping database migrations and pending effects. The driver does not measure pixels,
text wrapping, focus behavior or frame times. Use
[host checks](./semantic-ui.md) and [timed runs](./gui-bench.md) for these.

### Keep an inspection session open

For interactive tools, `inspect --stdio` starts the headless app once.
Write one UTF-8 JSON object per line to standard input and read one line
of JSON from standard output before the next command. Read compiler
diagnostics separately from standard error. Closing the input ends the
session. There is no listening socket or external service.

New projects and `--source` use [the shared entry](../ui/driver/cli/agent.mbt).
To upgrade a generated project, import `"dengui/ui/driver/cli" @cli`
beside the client in `agent/moon.pkg` and use
`async fn main { @cli.run(@client.runtime(), restart=@client.runtime) }` in `agent/main.mbt`.
Keep this package native-only. This entry also accepts batch inspection.

```sh
N=ui/driver/fixtures/navigation
"$DENGUI" inspect --source "$N/navigation.mbt" --stdio
```

With the default viewport, send the following lines one at a time. The
first reply gives revision 1 for this example. Always use the actual
numeric `rev` from the last reply, especially if starting with `--width`.

```jsonl
{"cmd":"actions","role":"destination"}
{"cmd":"activate","id":"profile","rev":1}
{"cmd":"actions","role":"text_area"}
```

The session retains the model, requests, selection, confirmation and
viewport. An invalid line or stale mutation produces `ok: false` and the
session continues. An expectation mismatch happens after the command
executed. Inspect the returned state before retrying. Batch-only features
include `--commands`, `--script` and `"rev":"current"`.

### Discover available actions

Start with `{"cmd":"actions"}` when a tool needs to choose the next step.
Each entry in `items` has a `role`, a label when available, and a `command`
containing the actual revision and target. Only execute the intended
command. Read again after every mutation. The [tested example](../ui/driver/README.mbt.md#discover-a-command)
uses a returned command directly.

* Filter static controls by exact `id` or `role`. A disabled control and an
  already selected picker option have no action. Use `inspect` to see both.
* An editor sets `needs_value`. Supply a string `value` in its `command`.
  The template omits the existing text. Sending it unchanged is an error.
* A control with `requires_confirmation` opens a dialog. Only `cancel` and
  `confirm` are available until it closes. Inspect the dialog before
  confirming. The initiating action and its final `confirm` entry both
  report `destructive`. A sheet exposes `dismiss` while no dialog is pending.
* By default no row provider runs. For a list use `{"cmd":"actions","key":"entries","offset":0,"limit":10}`
  with the actual `row_source` or `page_row_source`. Each returned row command
  includes `key`, `generation`, `index`, `id` and `rev`. Source pages count
  all rows in `total` and skip disabled or read-only rows in `items`.
  An empty page may still have a `next_offset`.

The default `limit` is 20 and the maximum is 100. For static controls,
`offset` and `total` count available actions after filtering. Use the
returned `next_offset` and `rev` on the next query, plus `generation` for
a row source. A stale request fails. Static filters and row keys cannot
be combined. Action labels can contain user text.

## Build outputs

Each command prints the target, variant, app ID, slice and artifact path
as JSON. A failed compile leaves the previous build intact. Pass
`--out path` to choose a directory. Preserve the `.dengui-*.json` files
there so subsequent builds can identify their own outputs. Files outside
the generated set are left alone. If a process was killed during publication,
check `.dengui-staging/previous` for the old output before removing the staging
directory or building into a fresh directory.

| Command after `"$DENGUI"` | Output | Host requirements |
| --- | --- | --- |
| `build web` | `dist/web/preview.html` for offline use, `dist/web/index.html` and modules for HTTP | MoonBit JS target and a modern browser |
| `build web --minify` | Same files with minified application and host modules and CSS | Also needs a local esbuild executable |
| `build macos` | `dist/macos/org.example.notes.app`, ad hoc signed | Xcode and macOS 14+ |
| `build ios` | `dist/ios/org.example.notes.app` | Xcode on Apple Silicon with iOS 17+ simulator |
| `build ios --device` | `dist/ios-device/org.example.notes.app`, unsigned | Xcode and the iPhoneOS SDK |
| `build android` | `dist/android/org.example.notes.apk`, debug signed | JDK 17, Android SDK 36 and NDK 27.2.12479018 |
| `build android --benchmark` | `dist/android/org.example.notes-benchmark.apk`, locally signed for measurement | Same Android tools |
| `build android --release` | `dist/android/org.example.notes-release-unsigned.apk` | Same Android tools |

For a smaller Web build, install esbuild once in your project or use an
existing copy on `PATH`. The CLI never runs a package installer. For example,
from the app directory:

```sh
npm install --save-dev --save-exact esbuild@0.28.2
DENGUI_ESBUILD="$PWD/node_modules/.bin/esbuild" "$DENGUI" build web --minify
```

This also works with `--source` and `--project`. The JSON result includes
`minified`. The flag preserves the ES module exports and the self-contained
offline preview for linked and separate runtimes. A failed minifier leaves
the previous build in place. Network compression is a separate server option.

The generated [Apple bundle](../scripts/cmd/dengui/build_apple.mbt) targets
iPhone and iPad. It declares portrait and both landscape orientations on
iPhone and all four on iPad. See the [Apple property list keys](https://developer.apple.com/library/archive/documentation/General/Reference/InfoPlistKeyReference/Articles/iPhoneOSKeys.html).

The Android default is `arm64-v8a`. Use `--abi arm64-v8a,x86_64` for both
architectures. Install Android Build Tools 35 or newer. Set `ANDROID_HOME`
and optionally `ANDROID_NDK_HOME`. The builder first uses the checkout's
Gradle 8.13 distribution. If absent, it looks for Gradle 8.13 under
`GRADLE_HOME` and ignores other versions. Otherwise it downloads the pinned
distribution and checks its SHA-256. Set `DENGUI_GRADLE_OFFLINE=1` to
require an installed distribution and use Gradle's dependency cache.
Store distribution also requires your own platform signing and packaging.

The linker targets both 4 KiB and 16 KiB Android devices. Before publishing,
the CLI checks each Dengui library's ELF load segments with `llvm-readelf`
and runs `zipalign -c -P 16 4` on the finished APK. Test any additional
native dependencies on a [16 KiB Android system image](https://developer.android.com/guide/practices/page-sizes).
Check `adb shell getconf PAGE_SIZE` for `16384`.

Both optimized variants use release MoonBit code, R8 and resource shrinking.
They require the host `zip` command. Store both companion artifacts privately
with the exact APK before rebuilding. The CLI JSON includes their paths.

| JSON field | File beside the APK | Use |
| --- | --- | --- |
| `mapping` | `.apk.mapping.txt` | Decode obfuscated Kotlin and Java stacks with R8 retrace. |
| `native_symbols` | `.apk.symbols.zip` | Match the crash ABI and Build ID to the unstripped `<abi>/libdeng_core.so`. |

For native crashes, unzip the archive and point `ndk-stack -sym` at the
appropriate ABI directory. The APK carries stripped Dengui libraries.
The unstripped files may contain local build paths. Source line information
depends on the compiler's debug metadata.

Use `--benchmark` to run the optimized app without a store key. It uses
the local debug signing key with debugging disabled and an application
ID ending in `.benchmark`. It can coexist with the regular app. This
separate install starts with its own preferences and app data. Use
`--release` for an unsigned APK to sign for distribution.

## Embed the same screen in an existing app

Standalone builds already do this. In an existing host, link the MoonBit
foreign library once per process. Give the semantic root the same slice key
as the MoonBit app. Keep one runtime alive across window and Activity changes.

On Apple platforms, link `DenguiApple` and `DenguiCore.xcframework`.
Use the [SwiftUI entry](../hosts/apple/App/DenguiApp.swift) as a reference.

```swift
import SwiftUI
import DenguiApple

@main
@MainActor
struct NotesApp: App {
  private let notes = DenguiApplication(slice: "main")

  var body: some Scene {
    WindowGroup { DenguiView(notes) }
  }
}
```

On Android, include the `dengui-android` library and the target ABI's
`libdeng_core.so`. Keep the host core in application scope using the
application context. The [Compose root](../hosts/android/dengui-android/src/main/java/ai/dengui/android/DenguiView.kt)
starts the core and forwards lifecycle, window dimensions, locale, font
scale, insets, keyboard and motion changes. Pass an optional `resolveText`
callback for localization on either native host.

```kotlin
val core = DengCore(JSONObject(), { it }, EffectRuntime(applicationContext))
// In the Activity, using that same core after recreation
setContent { MaterialTheme { DenguiView(core, slice = "main") } }
```

The default Android subscription host uses the effect runtime's application
context. For `sub_network`, an embedded host must declare
`android.permission.ACCESS_NETWORK_STATE` like the generated app. The host
checks the default route's internet capability. This does not probe a server.
If the service or permission is unavailable the initial state is offline.
Use `SubscriptionRuntime(applicationContext, effects)` explicitly to share
the HTTP client and cookies with WebSockets. Local screens can start without
opening preferences, creating HTTP clients or resolving database paths.

In a browser, [create a semantic mount](../hosts/web/app.js) and call
`core.startBrowser(element)` once. It sets up the application and publishes
the first page at the measured size. If you have already called `core.start()`,
use `core.bindBrowserEnvironment(element)` to attach the environment alone.
Give the container a size through its parent or CSS. Omitting the element
uses window dimensions. Keep and invoke the returned cleanup function when
unmounting. The host coalesces resize notifications and tracks root font
size in units of 16 CSS pixels.

The Web binding observes changes to `lang` and `dir` on the document and
the container's ancestors. Pass `{locale: 'ja-JP'}` as the second argument
to pin a host language. Standalone builds additionally set `manageDocument`
to supply missing HTML language and direction attributes, using the browser's
language and `Intl.Locale` when available. Embedded mounts leave the
surrounding document alone.

## Live development server (`dengui dev`)

`dengui dev` serves a Web preview with incremental rebuilds and automatic browser refresh:

```sh
dengui dev [--project <dir> | --source <file.mbt>] [--port 4173] [--host 127.0.0.1] [--open] [--dengui-dir <dir>]
```

- Performs a fast debug Web JS build (`moon build --target js`) into a dev cache directory and serves `preview.html`, `index.html`, and generated SDK/app assets over HTTP.
- Watches the project or `--source` file directory and sends Server-Sent Events on `/__dengui/events` when a rebuild completes (with `/__dengui/status` exposing `{ ok, rev, building, duration_ms, error, app, slice }`).
- Injects a floating status pill and a dismissible build-error overlay (`/__dengui/dev-client.js`) while preserving the last working bundle whenever a compile error occurs.
- Supports `"web_slots"` in `dengui.json` (a relative `.js`/`.mjs` ES module exporting `renderCustomSlot(slot)`, wired into both `dengui dev` and `dengui build web`). Editing the `web_slots` file triggers a `SlotsOnly` fast-path copy and immediate reload without recompiling MoonBit.

See [Hybrid CustomSlot + `view_slices` Guide](./hybrid-custom-slot.md) and [`demos/hybrid_wave/`](../demos/hybrid_wave/dengui.json) for a full multi-host example using `"web_slots"` and `dengui dev`.

### Link the Web runtime

New projects and single-file builds link the MoonBit app, UI session and
measured list index into one ES module. `semantic.js` and `measured.js`
remain available as small adapters. Older `dengui.json` manifests continue
to load independent modules. To opt in, add these declarations to your
`app/moon.pkg` above `pkgtype`. Keep any existing target restrictions that
include JS.

```text
#cfg(target="js")
import { "dengui/hosts/web/runtime" @web }

supported_targets = "+all"
```

Add the following export to the [entry](../scripts/templates/ui/entry.mbt.in)
and set `"linked_web": true` in `dengui.json`. The generated iOS package
preserves target conditions, so the native ABI is unchanged.

```moonbit
///|
#cfg(target="js")
#export_name("deng_web_host")
pub fn web_host() -> @web.Exports {
  @web.web_host()
}
```

## Reproduce framework tests

Run from the SDK root. Each test creates and removes its own temporary
project. Set `CHROME_BIN` to the Chrome executable when it is not available as
`google-chrome`.

```sh
moon test ui ui/driver ui/rows scripts/cmd/dengui --target native --deny-warn
moon run scripts/test-project.mbtx web
moon run scripts/test-project.mbtx macos ios
moon run scripts/test-project.mbtx android
```

The Web check runs the offline preview in headless Chrome, exercises native
DOM controls, checks narrow and wide layouts, and forces a failed rebuild.
The [storage check](../hosts/web/storage.test.html) covers input composition,
caret and selection retention, write failure, retry and a fresh runtime
loading the saved data.
The Apple and Android checks verify built artifacts. The Android check
covers a debug APK, a locally signed benchmark APK and a two-ABI unsigned
release APK, including R8 and native symbols. It also checks migration
from builds with only an R8 map, including a conflicting user archive.

For a device test, install the optimized catalog on a dedicated emulator
and set `ANDROID_SERIAL`. This exercises the same indexed source and native
renderer at either page size.

```sh
"$DENGUI" build android --source demos/gui_bench/catalog/catalog.mbt --benchmark
"$ANDROID_HOME/platform-tools/adb" -s "$ANDROID_SERIAL" install -r \
  dist/org.dengui.preview.pcatalog/android/org.dengui.preview.pcatalog-benchmark.apk
moon run hosts/android/test-reading.mbtx catalog benchmark
```
