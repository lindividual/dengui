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
python3 scripts/android-smoke.py todo
```

## Architecture notes

- `jni/deng_android_shell.c` owns the runtime loop on a dedicated pthread:
  events arrive through a Kotlin blocking queue, op batches are pushed back
  through the `onOps` callback, mirror application is acknowledged with
  `output_ack(seq, mirror_applied)`. Debug commands round-trip through the
  core thread — the MoonBit runtime is single-threaded.
- `DebugServer.kt` is only a socket transport; all semantics live in
  MoonBit, same as the Apple hosts.
- Settle scope on Android is the honest baseline `dirty_plus_output_ack`:
  there is no native geometry probe yet (Compose `onGloballyPositioned`
  is the obvious future hook).

## Known limits

- `screenshot` command is not implemented on Android (use `adb shell
  screencap` meanwhile).
- Newer alignment props (`hstack-alignment` etc.) are ignored by the
  Compose mirror v0; layout falls back to the weight/fill dialect.
- Only the `todo` demo has been validated end-to-end so far.
