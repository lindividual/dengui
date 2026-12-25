#!/bin/bash
# Build the native iOS Simulator .app bundle for the Apple Music V3 demo.
# Usage: ./hosts/ios/build-music-sim.sh [build|launch]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

MODE="${1:-build}"
APP_DIR="dist/ios/DengUIMusic.app"
BUNDLE_ID="ai.dengui.music"

./hosts/ios/build-xcframework.sh --entry demos/music_player --output dist/ios

SIM_LIB="dist/ios/DenguiCore.xcframework/ios-arm64-simulator/libdengui_core.a"
if [ ! -f "$SIM_LIB" ]; then
  echo "error: expected simulator library missing: $SIM_LIB" >&2
  exit 1
fi

SDK_PATH="$(xcrun --sdk iphonesimulator --show-sdk-path)"
mkdir -p "$APP_DIR"

echo "== swiftc link (iOS Simulator: $APP_DIR) =="
xcrun --sdk iphonesimulator swiftc -O \
  -target arm64-apple-ios17.0-simulator \
  -sdk "$SDK_PATH" \
  hosts/apple/DengWireV3Protocol.generated.swift \
  hosts/apple/DengPrimitiveTree.swift \
  hosts/apple/App/DengV3MusicShell.swift \
  hosts/ios/MusicApp.swift \
  -import-objc-header hosts/apple/bridge.h \
  "$SIM_LIB" \
  -o "$APP_DIR/DengUIMusic"

cat > "$APP_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>DengUIMusic</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>DengUI Music</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.7.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSRequiresIPhoneOS</key>
  <true/>
  <key>UIApplicationSceneManifest</key>
  <dict>
    <key>UIApplicationSupportsMultipleScenes</key>
    <false/>
  </dict>
  <key>UILaunchScreen</key>
  <dict/>
</dict>
</plist>
EOF

echo "built: $APP_DIR"

if [ "$MODE" = launch ]; then
  xcrun simctl install booted "$APP_DIR"
  xcrun simctl launch booted "$BUNDLE_ID"
fi
