# dengui Android Compose shell

Native semantic shell: the MoonBit core cross-compiled for Android (NDK,
`MOON_CC`/`MOON_AR`), bridged over JNI, mirrored into Jetpack Compose.
Adapted from the wei-agent Android shell.

## Build and run

```sh
hosts/android-compose/build.sh todo build    # APK -> dist/android-compose/todo.apk
adb install -r dist/android-compose/todo.apk
adb shell am start -n ai.dengui.compose/.MainActivity
```

Requires Android SDK platform 36+, NDK 27.2.12479018 (`sdkmanager
'ndk;27.2.12479018'`), Java 17+. Gradle 8.13 is bootstrapped into
`_build/gradle-dist` on first run.

## Debug bridge

Debug builds run the line-based debug server on port 9879 (same protocol
as the Apple hosts). Reach it from the host machine:

```sh
adb forward tcp:45879 tcp:9879
moon run -q --target native scripts/cmd/agent_smoke android-compose todo
```

## Runtime evidence

After building the relevant APKs, the repeatable emulator/device validation
entry point is:

```sh
moon run -q --target native scripts/cmd/android_evidence all
```

It exercises the snake raster leaf against both the host view capture and an
`adb screencap`, verifies vertical and horizontal viewport/scroll readback in
virtualprobe with real `adb input swipe` gestures, and checks bounded music
playlist materialization/window movement. JSON, XML, PNG, and BMP artifacts
are written under `dist/android-evidence/`. Pixel conversion currently uses the
macOS `sips` tool.

## Architecture notes

- `jni/deng_android_shell.c` owns the runtime loop on a dedicated pthread:
  events arrive through a Kotlin blocking queue, op batches are pushed back
  through the `onOps` callback, mirror application is acknowledged with
  `output_ack(seq, mirror_applied)`. Debug commands round-trip through the
  core thread — the MoonBit runtime is single-threaded.
- `DebugServer.kt` is only a socket transport; all semantics live in
  MoonBit, same as the Apple hosts.
- Compose `onGloballyPositioned` reports test-id frames back into the core;
  like the Apple semantic hosts, Android settle extends to
  `dirty_plus_output_ack_plus_native_geometry` once geometry tracking is
  active.

## Known limits

- `screenshot` is a host view capture written to a device-local path; fetch
  it with `adb pull` when a local file is needed. It is intentionally not
  compositor-presentation proof.
- Newer alignment props (`hstack-alignment` etc.) are ignored by the
  Compose mirror v0; layout falls back to the weight/fill dialect.
