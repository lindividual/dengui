# Framework development

Run these commands at the root of a Dengui checkout. For application
development, start with the [project guide](./projects.md).

## Pre-push local gate

Run the local CI gate before pushing to catch toolchain, script permission,
coverage, codegen drift, Web, Apple, and Android regressions early:

```sh
# Install pinned esbuild once (matches CI)
npm install --prefix _build/tools/esbuild --ignore-scripts --no-package-lock --no-audit --no-fund esbuild@0.28.2

# Full local gate (or pass fast / scripts / moon / web / apple / android)
moon run scripts/ci-gate.mbtx
moon run scripts/ci-gate.mbtx fast
```

`scripts/ci-gate.mbtx` automatically falls back to `swift --build-system native`
when Xcode's `MetalToolchain` component is not downloaded locally, and picks up
macOS Chrome and `_build/tools/esbuild/node_modules/.bin/esbuild` when present.

## MoonBit and generated interfaces

```sh
moon check --target native --deny-warn
moon test --target native --enable-coverage --deny-warn
moon check --target js --deny-warn
moon test --target js --deny-warn
moon test --target wasm-gc --deny-warn
```

The test suites include the `mbt check` blocks in package guides. After
changing a public API, run `moon info` for each affected target and review
the generated `pkg.generated.mbti` files. [CI](../.github/workflows/ci.yml)
generates coverage reports and applies an 80% minimum to each package
listed in its coverage step.

Run the [native bridge check](../scripts/verify_ffi_asan.sh) on a host
with AddressSanitizer. It exercises UTF-16 string ownership in a single
thread and across four serialized callers.

```sh
./scripts/verify_ffi_asan.sh
```

## Generated bindings

`codegen` writes bindings for MoonBit, Swift, Kotlin and TypeScript. Use
`--check` in CI to catch differences without changing the checked-in files.
The [schema fixture](../codegen/kitchen_sink_schema.json) exercises nested
collections and optional values. For other generators see
[design tokens](./design-tokens.md) and [localization](./i18n.md).

```sh
# Generate Swift 6, TypeScript, MoonBit, and Kotlin bindings
moon run --target native scripts/cmd/dengui -- codegen demos/chat_realtime/schema.json \
  --swift /tmp/Chat.swift --ts /tmp/chat.ts --mbt /tmp/chat.mbt --kotlin /tmp/Chat.kt

# Check the generated Madolumo Register bindings and tokens
moon run --target native scripts/cmd/dengui -- codegen demos/madolumo_register/schema.json \
  --swift hosts/ios/madolumo_register/Generated/MadolumoRegisterGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoRegisterGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated --check
moon run --target native scripts/cmd/dengui -- tokens demos/madolumo_register/tokens.json \
  --swift hosts/ios/madolumo_register/Generated/MadolumoTokensGenerated.swift \
  --kotlin hosts/android/madolumo-register/src/main/java/ai/dengui/madolumo/register/generated/MadolumoTokensGenerated.kt \
  --kotlin-package ai.dengui.madolumo.register.generated --check
```

## Host checks

Use the [temporary project tests](./projects.md#reproduce-framework-tests)
to check an app from creation to published artifacts. The following commands
exercise the individual renderers. A device capture requires the tools
listed under [rendered windows](./projects.md#capture-a-rendered-window).

### Web

Set `CHROME_BIN` to a Chrome executable when `google-chrome` is absent
from `PATH`. The conformance suite also requires Node.js.

```sh
./hosts/web/build.sh demos/todo/app
./hosts/web/build.sh demos/chat_realtime/app
node hosts/web/conformance.test.mjs ./dist/web/todo/bundle.js ./dist/web/chat/bundle.js
node --test hosts/web/deng-navigation.test.mjs
moon run hosts/web/build-reading.mbtx
moon run hosts/web/test-reading.mbtx
```

Open `dist/web/reading.html` offline. See the
[journal walkthrough](./semantic-ui.md#run-one-screen-on-four-platforms)
for manual checks.

### Apple

Run the Swift package tests on macOS with Xcode. The simulator builds
use the installed Apple SDKs.

```sh
swift build --package-path hosts/apple -c release
swift test --package-path hosts/apple
moon run hosts/macos/build-reading.mbtx
./hosts/ios/build-sim.sh
./hosts/ios/build-chat-sim.sh
./hosts/ios/build-madolumo-register-sim.sh
```

The Todo host supports a [local debug session](./agent-native-v2.md#core-debug-commands).
Use `DENGUI_RELEASE=1 ./hosts/macos/build.sh` for the release build.

### Android

Set `ANDROID_HOME` and install the [required SDK and NDK](./projects.md#build-outputs).
Choose the ABI for your device. The examples below use ARM64.

```sh
./hosts/android/build.sh --abi arm64-v8a build
./hosts/android/build-madolumo-register.sh --abi arm64-v8a build
```

The [Android library](../hosts/android/dengui-android/) contains the
Compose host and JVM tests. The Gradle task `:dengui-android:testDebugUnitTest`
covers the host, subscription lifecycle and storage acknowledgements.

The Android CI job caches Gradle dependencies and sets
`DENGUI_CI_CENTRAL_MIRROR=1` to consult the
[Google-hosted Maven Central mirror](https://docs.cloud.google.com/docs/buildpacks/java#google_cloud_hosted_maven_central_mirror)
before Maven Central for plugins and libraries. Google Maven remains first
for Android artifacts. Local builds keep the standard repository order
unless you explicitly set the same variable. For a warm local cache you
can also run the Gradle task with `--offline`.

## Performance evidence

Use [core measurements](./benchmarks-v0.8.md) to isolate projections and
serialization. Use the [GUI report](./gui-bench.md) for rendering, sampling
methods and the limits of each workload. The platform protocols for
[Web](../benchmarks/web-orders/README.md), [Android](../benchmarks/android-orders/README.md)
and [iOS](../benchmarks/ios-orders/README.md) describe the paired NSH runs.
