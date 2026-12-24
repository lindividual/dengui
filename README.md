<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/assets/dengui-logo-dark.svg" />
    <source media="(prefers-color-scheme: light)" srcset="./docs/assets/dengui-logo-light.svg" />
    <img src="./docs/assets/dengui-logo-light.svg" width="240" alt="dengui" />
  </picture>
  <p><strong>One MoonBit UI for Web, iOS, Android and macOS</strong></p>
  <p><a href="#quick-start">Quick start</a> · <a href="./docs/README.md">Guides</a> · <a href="./website/">Playground</a> · <a href="./docs/roadmap-v1.md">Road to 1.0</a></p>
</div>

Write the model, events and page once in MoonBit. Dengui renders the page
with SwiftUI on Apple platforms, Jetpack Compose on Android and HTML on the
Web. Each host provides its own text input, focus, scrolling and accessibility.
A headless driver lets tests and coding agents operate the same controls by ID.

![Reading Journal rendered on Web, iOS, Android, macOS and iPadOS](./docs/assets/reading-layout.png)

[Reading Journal](./demos/reading/reading.mbt) shares its cards, actions,
colors and transitions. The page adapts to available space and text size.
[See the layouts](./docs/semantic-ui.md#run-one-screen-on-four-platforms)
and [window checks](./demos/reading/windows.json).

## Quick start

From a checkout with MoonBit and a native C toolchain, build the CLI and
create a project in an empty sibling directory.

```sh
moon build --target native --release scripts/cmd/dengui
DENGUI="$PWD/_build/native/release/build/scripts/cmd/dengui/dengui.exe"
"$DENGUI" new ../Notes --ui --id org.example.notes
cd ../Notes
moon test client --target native
"$DENGUI" inspect --width 390 --reduce-motion
"$DENGUI" build web
```

Open `dist/web/preview.html` offline. Edit `client/client.mbt`, then rerun
the build. Keep the CLI in the checkout or set `DENGUI_DIR` to its root.

| Target | Command from the project | Build requirements |
| --- | --- | --- |
| Web | `"$DENGUI" build web` | MoonBit JS target |
| macOS | `"$DENGUI" build macos` | macOS 14+ and Xcode |
| iOS Simulator | `"$DENGUI" build ios` | Apple Silicon, Xcode and an iOS 17+ simulator SDK |
| Android | `"$DENGUI" build android` | JDK 17, Android SDK 36 and NDK 27.2.12479018 |

The [project guide](./docs/projects.md#build-outputs) covers output paths,
device builds, signing and embedding a screen in an existing application.

## A complete single-file app

Save this as `counter.mbt`. The CLI supplies `@core`, `@ui` and the platform
entry points for [single-file apps](./docs/projects.md#single-file-apps).

```moonbit
///|
pub fn runtime() -> @core.Core[Int32, Int32] {
  @ui.app(
    init=() => @core.pure(0),
    update=(delta, count) => @core.pure(count + delta),
    view=(count, _) => {
      let add = @ui.ui_button("add", Literal("Add one"), @ui.ui_event(1))
      let controls = @ui.ui_section("controls", [Button(add)])
      @ui.ui_page("counter", Literal("Count \{count}"), [@ui.stack([controls])])
    },
  )
}
```

Run the same reducer without a display. The first command presses the button
and checks the new title. A failed expectation returns a nonzero exit code.

```sh
"$DENGUI" inspect --source counter.mbt --commands '[
  {"cmd":"activate","id":"add","rev":"current"},
  {"cmd":"content","expect":{"title":{"text":"Count 1"}}}
]'
"$DENGUI" build web --source counter.mbt --out dist/counter-web
```

For an interactive session, run `"$DENGUI" inspect --source counter.mbt --stdio`.
Send `{"cmd":"actions"}` and use the returned numeric revision for the next
action. The `"current"` shorthand is for batch scripts. Use
[`verify`](./docs/projects.md#verify-several-windows) for screenshots,
layout assertions and interaction checks on real hosts.

## Explore the framework

| Task | Start here |
| --- | --- |
| Render a runtime-defined surface | [Experimental A2UI subset](./ui/dynamic/README.md) and [wallet onboarding demo](./demos/wallet) |
| Share navigation across hosts | [Typed tab stacks, sheets and Back](./navigation/README.mbt.md), [page transitions](./docs/semantic-ui.md#route-and-card-transitions), [Pulse flagship demo](./demos/pulse/pulse.mbt) |
| Adapt a page to different windows | [Grid and motion](./docs/semantic-ui.md#adaptive-groups-and-transitions), [bar or rail](./docs/semantic-ui.md#adaptive-navigation), [sheet or split view](./docs/semantic-ui.md#open-details-from-any-row) |
| Build a form | [Typed input](./ui/README.mbt.md), [draft recovery](./ui/README.mbt.md#save-a-draft-across-restarts), [localization](./docs/i18n.md#typed-messages-in-one-shared-view) |
| Keep updates small | [Typed selectors](./core/README.mbt.md), [indexed lists](./docs/semantic-ui.md#paged-lists-on-a-page), [one million orders](./demos/gui_bench/catalog/catalog.mbt) |
| Show live data | [Progress](./docs/semantic-ui.md#progress), [charts and vector graphics](./docs/semantic-ui.md#charts-and-vector-drawings), [realtime chat](./demos/chat_realtime/chat_realtime.mbt) |
| Test asynchronous behavior | [Headless tests](./ui/driver/README.mbt.md), [virtual time](./docs/agent-native-v2.md#virtual-time), [cold restarts](./docs/agent-native-v2.md#cold-restart) |

## Project status

**0.9.0-rc.1** · [Compatibility contract (v1.0)](./docs/api-freeze-v1.md) ·
[Changelog](./CHANGELOG.md) · [Remaining release checks](./docs/roadmap-v1.md) · [MIT license](./LICENSE)

The [performance report](./docs/gui-bench.md) compares matching workloads
with NSH on Web, Android and iOS. Device type, renderer and workload matter.
See [development checks](./docs/development.md) to run the test suites or
verify generated bindings.

The [DengUI brand guide](./branding/README.md) documents the folding-book-lamp
D mark, the day/night lockups and the Blender source model.
