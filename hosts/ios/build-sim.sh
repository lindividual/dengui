#!/bin/bash
# Build the iOS Simulator Todo.app linked against DenguiCore.xcframework.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

./hosts/ios/build-xcframework.sh --entry demos/todo/app --output dist/ios

SDK_PATH="$(xcrun --sdk iphonesimulator --show-sdk-path)"
TARGET="arm64-apple-ios17.0-simulator"
SIM_SLICE="dist/ios/DenguiCore.xcframework/ios-arm64-simulator"
APP_DIR="dist/ios/todo.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"

python3 - "$APP_DIR/Info.plist" <<'PY'
import plistlib
import sys

plist = {
    "CFBundleIdentifier": "org.moonbit.dengui.todo",
    "CFBundleName": "dengui Todos",
    "CFBundleDisplayName": "dengui Todos",
    "CFBundleExecutable": "todo",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "0.2.0",
    "CFBundleVersion": "1",
    "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": False},
    "UILaunchScreen": {},
}
with open(sys.argv[1], "wb") as fh:
    plistlib.dump(plist, fh, fmt=plistlib.FMT_XML)
PY

echo "== swiftc link (iOS Simulator: $APP_DIR) =="
SWIFT_DEBUG_FLAG=""
if [ "${DENGUI_RELEASE:-0}" != "1" ]; then
  SWIFT_DEBUG_FLAG="-DDENGUI_ENABLE_DEBUG_SERVER"
fi
xcrun --sdk iphonesimulator swiftc -O $SWIFT_DEBUG_FLAG \
  hosts/apple/Capture.swift \
  hosts/apple/DebugServer.swift \
  hosts/apple/SQLiteStore.swift \
  hosts/apple/SubscriptionRuntime.swift \
  hosts/apple/EffectRuntime.swift \
  hosts/apple/HostPlugins.swift \
  hosts/apple/DengCore.swift \
  hosts/apple/DengWireBinary.swift \
  hosts/apple/DengCapabilities.generated.swift \
  hosts/apple/DengSemanticProtocol.generated.swift \
  hosts/apple/DengSemanticModels.swift \
  hosts/apple/DengSemanticControls.swift \
  hosts/apple/DengSemanticUI.swift \
  hosts/apple/DengInlineContent.swift \
  hosts/apple/DengMotion.swift \
  hosts/apple/DengBars.swift \
  hosts/apple/DengGraphic.swift \
  hosts/apple/DengGestures.swift \
  hosts/apple/TodoModels.swift \
  hosts/ios/TodoApp.swift \
  -import-objc-header "$SIM_SLICE/Headers/bridge.h" \
  -target "$TARGET" -sdk "$SDK_PATH" \
  -Xcc -isysroot -Xcc "$SDK_PATH" \
  -Xlinker -syslibroot -Xlinker "$SDK_PATH" \
  "$SIM_SLICE/libdengui_core.a" \
  -lsqlite3 -lm \
  -o "$APP_DIR/todo"

echo "built: $APP_DIR"
