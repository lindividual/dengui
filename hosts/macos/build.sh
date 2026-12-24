#!/bin/bash
# Build the macOS SwiftUI Todo shell linked against MoonBit's shared foreign library.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

ENTRY="${1:-demos/todo/app}"
OUT_DIR="dist/mac"
OUT_BIN="$OUT_DIR/todo"
BUILD_LOG="_build/macos-moon-build.log"

mkdir -p _build "$OUT_DIR"

echo "== moon build (native: $ENTRY) =="
moon build -q --target native --output-json "$ENTRY" >"$BUILD_LOG"

ARTIFACT_ARCHIVE="$(python3 - "$BUILD_LOG" <<'PY'
import json
import sys

path = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        try:
            item = json.loads(line)
        except json.JSONDecodeError:
            continue
        if item.get("$message_type") == "artifact" and item.get("target_backend") == "native":
            path = item.get("path")
if not path:
    raise SystemExit("error: moon build did not report a native artifact")
print(path)
PY
)"

ARTIFACT_DIR="$(dirname "$ARTIFACT_ARCHIVE")"
LINK_DIR="$ARTIFACT_DIR/__moonbit_link_core__"
if [ ! -d "$LINK_DIR" ]; then
  echo "error: link objects not found at $LINK_DIR" >&2
  exit 1
fi
OBJS="$(find "$LINK_DIR" -name '*.o')"

RT_A="_build/native/debug/build/libruntime.a"
if [ ! -f "$RT_A" ]; then
  ar rcs "$RT_A" _build/native/debug/build/runtime-*.o
fi
DEP_AS="$(find _build/native/debug/build -name '*.a' ! -name 'libruntime.a' 2>/dev/null | tr '\n' ' ')"

echo "== swiftc link ($OUT_BIN) =="
SWIFT_DEBUG_FLAG=""
if [ "${DENGUI_RELEASE:-0}" != "1" ]; then
  SWIFT_DEBUG_FLAG="-DDENGUI_ENABLE_DEBUG_SERVER"
fi
swiftc -O $SWIFT_DEBUG_FLAG \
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
  hosts/macos/TodoApp.swift \
  -import-objc-header hosts/apple/bridge.h \
  $OBJS "$RT_A" $DEP_AS "$HOME/.moon/lib/libmoonbitrun.o" \
  -lsqlite3 -lm "$HOME/.moon/lib/libbacktrace.a" \
  -o "$OUT_BIN"

echo "built: $OUT_BIN"
