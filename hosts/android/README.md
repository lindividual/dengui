# dengui Android shell v0

A dependency-free WebView host for the webcanvas backend. No gradle, no
Kotlin, no androidx — just `javac`, `d8`, `aapt2`, `zipalign` and
`apksigner` from the Android SDK.

## What it proves

The same MoonBit-compiled demo bundle that runs in a desktop browser runs
inside an Android process: rendering, taps, scrolling and text input all
flow through the standard web shell. It is deliberately not a native
canvas shell — that milestone needs the NDK cross-compile plus a JNI
painter.

## How it works

`MainActivity` serves the demo's web bundle (copied into `assets/www`) to
the WebView over a virtual `https://dengui.app/` origin via
`shouldInterceptRequest`. A virtual origin is required because ES modules
are subject to CORS and do not load from `file://` URLs.

## Build and run

```sh
./scripts/build-web.sh                 # produces dist/<demo>/ web bundles
./scripts/build-android.sh reminder    # produces dist/android/reminder/reminder.apk
emulator -avd <your-avd> &             # any arm64 emulator image
adb install -r dist/android/reminder/reminder.apk
adb shell am start -n ai.dengui.shell/.MainActivity
```

Requirements: Android SDK with `platforms/android-37.0` (adjust the script
for other versions), `build-tools`, JDK 11+, and a debug keystore at
`~/.android/debug.keystore` (created automatically by Android tooling, or
with `keytool`).

## Known limits

- The demos are desktop-shaped layouts; nothing is responsive yet. Rotate
  the emulator to landscape for a sensible reminder demo layout.
- Text input uses the WebView's HTML input overlay, so the soft keyboard
  works, but it is the web input path, not a native Android widget.
- No debug bridge socket yet: agent driving on Android is future work.
