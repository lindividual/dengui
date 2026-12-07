#!/bin/bash
# Build a demo's macOS semantic SwiftUI binary: ./build-semantic.sh <demo>
# The canvas build remains ./build.sh; both consume the same demo entry.
set -e
set -o pipefail
DEMO="${1:?usage: build-semantic.sh <demo>}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

echo "== moon build (native) =="
moon build --target native "demos/$DEMO/mac" 2>&1 | grep -v Finished || true

LINK_DIR=$(find "_build/native/debug/build/demos/$DEMO/mac/__moonbit_link_core__" -type d 2>/dev/null | head -1)
if [ -z "$LINK_DIR" ]; then
  echo "link objects not found for demos/$DEMO/mac" >&2
  exit 1
fi
OBJS=$(find "$LINK_DIR" -name '*.o')
RT_A=_build/native/debug/build/libruntime.a
if [ ! -f "$RT_A" ]; then
  ar rcs "$RT_A" _build/native/debug/build/runtime-*.o
fi
DEP_AS="$(find _build/native/debug/build -name '*.a' ! -name 'libruntime.a' 2>/dev/null | grep -v '/demos/' | tr '\n' ' ') $(find "_build/native/debug/build/demos/$DEMO" -name '*.a' 2>/dev/null | tr '\n' ' ')"

OUT="dist/mac"
mkdir -p "$OUT"

echo "== swiftc link (semantic SwiftUI) =="
swiftc -O \
  hosts/apple/AudioService.swift hosts/apple/Mirror.swift hosts/apple/VectorPath.swift hosts/apple/DebugServer.swift hosts/apple/Capture.swift hosts/apple/NativeLayout.swift hosts/macos/swiftui-main.swift hosts/macos/measure.swift \
  -import-objc-header hosts/macos/bridge.h \
  $OBJS "$RT_A" $DEP_AS "$HOME/.moon/lib/libmoonbitrun.o" \
  -lm "$HOME/.moon/lib/libbacktrace.a" \
  -o "$OUT/$DEMO-semantic" 2>&1 | head -80

echo "built: $OUT/$DEMO-semantic"
