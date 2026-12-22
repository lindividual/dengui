# Gesture Lab

Build the SDK CLI from the checkout and run these commands from the repository root.

```sh
moon build scripts/cmd/dengui
cli=_build/native/debug/build/scripts/cmd/dengui/dengui.exe
"$cli" build web --project demos/gestures --out dist/gl-web
"$cli" build ios --project demos/gestures --out dist/gl-ios
"$cli" build android --project demos/gestures --out dist/gl-android
open dist/gl-web/preview.html
xcrun simctl install booted dist/gl-ios/org.dengui.gesturelab.app
xcrun simctl launch booted org.dengui.gesturelab
adb install -r dist/gl-android/org.dengui.gesturelab.apk
adb shell am start -n org.dengui.gesturelab/ai.dengui.compose.MainActivity
```

The counter records completed actions. Each refresh updates the counter immediately without network traffic. Reload or restart between sequences.

| Start | Motion | Expected action |
| --- | --- | --- |
| Button | Tap | Button |
| Button | Drag horizontally | Drag only, stay on page 1 |
| Mint area | Pull down from the top | Feed refresh only |
| Mint area | Swipe left | Canvas |
| Pink card | Pinch and rotate | Pinch and Rotate, one completion per recognized gesture |
| Pink card | Swipe right | Feed |
| Event counter | Pull down | Page refresh only |
| Numbered rows | Scroll up then drag down a short distance before reaching the top | No change |

The iOS test uses normalized coordinates for a portrait iPhone 17. Install the demo first, then use XcodeGen in this directory and run the Lab scheme against the simulator. The stub hosts the test runner. The test launches the installed app by bundle ID.

For the Chrome check, insert browser.test.mjs before the final closing script tag in a copy of the built preview. It dispatches synthetic DOM events and writes the result to the document title.

The Android Probe.java instrumentation targets the same debug-signed application on the 1080×2400 emulator. It switches to the second page, then injects one pinch and one rotation. The expected final status is “#3 Rotate” with “Previous / Pinch”. This check uses Android SDK tools, a debug-signed instrumentation APK and the running emulator. The Android manifest for the probe must target org.dengui.gesturelab and use org.dengui.gesturetest.Probe as the instrumentation class.
