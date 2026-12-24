#!/bin/bash
# Build the iOS Simulator Madolumo Chat.app linked against DenguiCore.xcframework.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

./hosts/ios/build-xcframework.sh --entry demos/chat_realtime/app --output dist/ios-chat

SDK_PATH="$(xcrun --sdk iphonesimulator --show-sdk-path)"
TARGET="arm64-apple-ios17.0-simulator"
SIM_SLICE="dist/ios-chat/DenguiCore.xcframework/ios-arm64-simulator"
APP_DIR="dist/ios-chat/chat.app"

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"

python3 - "$APP_DIR/Info.plist" <<'PY'
import plistlib
import sys

plist = {
    "CFBundleIdentifier": "org.moonbit.dengui.chat",
    "CFBundleName": "Madolumo Chat",
    "CFBundleDisplayName": "Madolumo Chat",
    "CFBundleExecutable": "chat",
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "0.6.0",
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
  hosts/ios/ChatApp.swift \
  -import-objc-header "$SIM_SLICE/Headers/bridge.h" \
  -target "$TARGET" -sdk "$SDK_PATH" \
  -Xcc -isysroot -Xcc "$SDK_PATH" \
  -Xlinker -syslibroot -Xlinker "$SDK_PATH" \
  "$SIM_SLICE/libdengui_core.a" \
  -lsqlite3 -lm \
  -o "$APP_DIR/chat"

echo "built: $APP_DIR"
