#!/bin/bash
# Reusable iOS packaging scaffold for dengui applications.
#
# The scaffold owns the machine-specific parts of an iOS build: injecting
# simulator/device cc-flags into a temporary MoonBit entry package, locating
# the foreign-library artifact through `moon build --output-json`, compiling
# the MoonBit runtime support subset for iOS, linking the Swift host, and
# assembling a minimal .app bundle. Applications provide their composition
# root and, when needed, additional Swift bridge files.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: build-app.sh --entry <package-dir-or-entry.mbt> --output <dir> [options]

required:
  --entry PATH           MoonBit entry package directory, or a single entry.mbt
                         file to wrap in a generated iOS entry package
  --output DIR           directory that will receive <app-name>.app

options:
  --entry-imports LIST   comma-separated MoonBit imports for file mode
                         (required when --entry is an .mbt file)
  --module NAME          expected root module name; validated when supplied
  --bundle-id ID         CFBundleIdentifier (default: org.moonbit.dengui.app)
  --app-name NAME        app/display/executable name (default: dengui-demo)
  --backend KIND         canvas or semantic (default: canvas)
  --sdk KIND             simulator or device (default: simulator)
  --root DIR             application workspace root (default: caller's cwd)
  --bridge-header PATH   Objective-C bridging header
                         (default: dengui's hosts/ios/bridge.h)
  --swift PATH           additional Swift input; repeatable
  --release              build MoonBit in release mode
  -h, --help             show this help

Example for a simple downstream app whose composition root is one file:
  path/to/dengui/hosts/ios/build-app.sh \
    --entry ios/entry.mbt \
    --entry-imports 'dengui/core,dengui/shell,myapp/main' \
    --module myapp \
    --bundle-id com.example.myapp \
    --output dist/ios \
    --sdk simulator \
    --backend semantic
EOF
}

DENGUI_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APP_ROOT="$(pwd)"
ENTRY=""
ENTRY_IMPORTS=""
MODULE=""
BUNDLE_ID="org.moonbit.dengui.app"
APP_NAME="dengui-demo"
BACKEND="canvas"
SDK_KIND="simulator"
OUTPUT=""
BRIDGE_HEADER=""
RELEASE=0
EXTRA_SWIFT=()

while [ "$#" -gt 0 ]; do
  case "$1" in
    --entry) ENTRY="${2:?missing value for --entry}"; shift 2 ;;
    --entry-imports) ENTRY_IMPORTS="${2:?missing value for --entry-imports}"; shift 2 ;;
    --module) MODULE="${2:?missing value for --module}"; shift 2 ;;
    --bundle-id) BUNDLE_ID="${2:?missing value for --bundle-id}"; shift 2 ;;
    --app-name) APP_NAME="${2:?missing value for --app-name}"; shift 2 ;;
    --backend) BACKEND="${2:?missing value for --backend}"; shift 2 ;;
    --sdk) SDK_KIND="${2:?missing value for --sdk}"; shift 2 ;;
    --root) APP_ROOT="${2:?missing value for --root}"; shift 2 ;;
    --output) OUTPUT="${2:?missing value for --output}"; shift 2 ;;
    --bridge-header) BRIDGE_HEADER="${2:?missing value for --bridge-header}"; shift 2 ;;
    --swift) EXTRA_SWIFT+=("${2:?missing value for --swift}"); shift 2 ;;
    --release) RELEASE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [ -z "$ENTRY" ] || [ -z "$OUTPUT" ]; then
  echo "error: --entry and --output are required" >&2
  usage >&2
  exit 2
fi
case "$BACKEND" in canvas|semantic) ;; *) echo "error: --backend must be canvas or semantic" >&2; exit 2 ;; esac
case "$SDK_KIND" in simulator|device) ;; *) echo "error: --sdk must be simulator or device" >&2; exit 2 ;; esac

APP_ROOT="$(cd "$APP_ROOT" && pwd)"
cd "$APP_ROOT"
if [ ! -f moon.mod ] && [ ! -f moon.work ]; then
  echo "error: application root has neither moon.mod nor moon.work: $APP_ROOT" >&2
  exit 1
fi
if [ ! -e "$ENTRY" ]; then
  echo "error: entry not found: $ENTRY" >&2
  exit 1
fi
if [ -z "$BRIDGE_HEADER" ]; then
  BRIDGE_HEADER="$DENGUI_ROOT/hosts/ios/bridge.h"
fi
if [ ! -f "$BRIDGE_HEADER" ]; then
  echo "error: bridge header not found: $BRIDGE_HEADER" >&2
  exit 1
fi

case "$SDK_KIND" in
  simulator)
    SDK_NAME=iphonesimulator
    TARGET=arm64-apple-ios17.0-simulator
    MIN_VERSION_FLAG=-mios-simulator-version-min=17.0
    ;;
  device)
    SDK_NAME=iphoneos
    TARGET=arm64-apple-ios17.0
    MIN_VERSION_FLAG=-miphoneos-version-min=17.0
    ;;
esac
SDK_PATH="$(xcrun --sdk "$SDK_NAME" --show-sdk-path)"

SAFE_APP_NAME="$(printf '%s' "$APP_NAME" | tr -c 'A-Za-z0-9_.-' '_')"
BUILD_ROOT="$APP_ROOT/_build/dengui-ios/$SAFE_APP_NAME-$BACKEND-$SDK_KIND"
rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT"

ENTRY_PACKAGE="$ENTRY"
GENERATED_ENTRY=""
cleanup() {
  if [ -n "$GENERATED_ENTRY" ]; then
    rm -rf "$GENERATED_ENTRY"
  fi
}
trap cleanup EXIT

if [ ! -f "$ENTRY" ] && [ ! -d "$ENTRY" ]; then
  echo "error: --entry must be a package directory or an .mbt file" >&2
  exit 2
fi

if [ -d "$ENTRY" ] && [ -z "$ENTRY_IMPORTS" ]; then
  ENTRY_IMPORTS="$(python3 - "$ENTRY/moon.pkg" <<'PY'
import re
import sys

try:
    text = open(sys.argv[1], encoding="utf-8").read()
except OSError:
    raise SystemExit(0)
match = re.search(r"import\s*\{(.*?)\}", text, re.S)
if match:
    print(",".join(re.findall(r'"([^"]+)"', match.group(1))))
PY
)"
fi
if [ -z "$ENTRY_IMPORTS" ]; then
  echo "error: supply --entry-imports, or use an entry package whose moon.pkg has an import block" >&2
  exit 2
fi

if [ -f "$ENTRY" ]; then
  ENTRY_SOURCE_DIR="$(cd "$(dirname "$ENTRY")" && pwd)"
  GENERATED_ENTRY="$ENTRY_SOURCE_DIR/dengui_ios_entry_$$"
else
  ENTRY_SOURCE_DIR="$(cd "$ENTRY" && pwd)"
  GENERATED_ENTRY="$(dirname "$ENTRY_SOURCE_DIR")/dengui_ios_entry_$$"
fi
mkdir -p "$GENERATED_ENTRY"
TARGET_FILES=()
if [ -f "$ENTRY" ]; then
  cp "$ENTRY_SOURCE_DIR/$(basename "$ENTRY")" "$GENERATED_ENTRY/entry.mbt"
  TARGET_FILES+=("entry.mbt")
else
  while IFS= read -r -d '' source_file; do
    base="$(basename "$source_file")"
    cp "$source_file" "$GENERATED_ENTRY/$base"
    TARGET_FILES+=("$base")
  done < <(find "$ENTRY_SOURCE_DIR" -maxdepth 1 -type f -name '*.mbt' ! -name '*_test.mbt' -print0)
fi
if [ "${#TARGET_FILES[@]}" -eq 0 ]; then
  echo "error: entry contains no non-test .mbt files: $ENTRY" >&2
  exit 1
fi
# `deng_host_event` is part of the production ABI. MoonBit requires exports
# to live in the foreign-library entry package, so the scaffold supplies the
# forwarding shim unless the application already exports it explicitly.
if ! grep -q 'deng_host_event' "$GENERATED_ENTRY"/*.mbt 2>/dev/null; then
  cat > "$GENERATED_ENTRY/host_event_export.mbt" <<'EOF'
///|
#export_name("deng_host_event")
pub fn deng_host_event(payload : String) -> Unit {
  @shell.host_event(payload)
}
EOF
  TARGET_FILES+=("host_event_export.mbt")
fi

{
  printf 'import {\n'
  old_ifs="$IFS"
  IFS=','
  for import in $ENTRY_IMPORTS; do
    import="$(printf '%s' "$import" | sed 's/^ *//; s/ *$//')"
    [ -n "$import" ] && printf '  "%s",\n' "$import"
  done
  IFS="$old_ifs"
  printf '}\n\n'
  cat <<EOF
pkgtype(kind: "foreign_library")

options(
  link: {
    "native": {
      "cc-flags": "-target $TARGET -isysroot $SDK_PATH $MIN_VERSION_FLAG",
    },
  },
  targets: {
EOF
  for target_file in "${TARGET_FILES[@]}"; do
    printf '    "%s": [ "native" ],\n' "$target_file"
  done
  cat <<EOF
  },
)

warnings = "-unused_package"
EOF
} > "$GENERATED_ENTRY/moon.pkg"
ENTRY_PACKAGE="${GENERATED_ENTRY#"$APP_ROOT"/}"
if [ "$ENTRY_PACKAGE" = "$GENERATED_ENTRY" ]; then
  echo "error: generated entry must live inside the application workspace" >&2
  exit 1
fi
echo "== generated iOS entry package: $ENTRY_PACKAGE =="

echo "== moon build (native, ios $SDK_KIND) =="
MOON_TARGET_DIR="$BUILD_ROOT/moonbit"
MOON_LOG="$BUILD_ROOT/moon-build.log"
MOON_ARGS=(build -q --target native --target-dir "$MOON_TARGET_DIR" --output-json)
if [ "$RELEASE" -eq 1 ]; then
  MOON_ARGS+=(--release)
fi
if ! moon "${MOON_ARGS[@]}" "$ENTRY_PACKAGE" >"$MOON_LOG" 2>&1; then
  cat "$MOON_LOG" >&2
  echo "error: MoonBit build failed; refusing to link stale iOS artifacts" >&2
  exit 1
fi

ARTIFACT_INFO="$(python3 - "$MOON_LOG" <<'PY'
import json
import sys

package = None
path = None
with open(sys.argv[1], encoding="utf-8") as lines:
    for line in lines:
        try:
            item = json.loads(line)
        except json.JSONDecodeError:
            continue
        if item.get("$message_type") == "artifact" and item.get("target_backend") == "native":
            package = item.get("package")
            path = item.get("path")
if not path:
    raise SystemExit("error: moon build did not report a native artifact")
print(f"{package or ''}\t{path}")
PY
)"
ARTIFACT_PACKAGE="${ARTIFACT_INFO%%$'\t'*}"
ARTIFACT_ARCHIVE="${ARTIFACT_INFO#*$'\t'}"
if [ -n "$MODULE" ]; then
  case "$ARTIFACT_PACKAGE" in
    "$MODULE"/*) ;;
    *)
      echo "error: artifact package '$ARTIFACT_PACKAGE' is outside module '$MODULE'" >&2
      exit 1
      ;;
  esac
fi
if [ ! -f "$ARTIFACT_ARCHIVE" ]; then
  echo "error: reported artifact does not exist: $ARTIFACT_ARCHIVE" >&2
  exit 1
fi

ARTIFACT_DIR="$(dirname "$ARTIFACT_ARCHIVE")"
ARTIFACT_BASE="$(basename "$ARTIFACT_ARCHIVE" .a)"
LINK_OBJ="$ARTIFACT_DIR/__moonbit_link_core__/$ARTIFACT_BASE.o"
if [ ! -f "$LINK_OBJ" ]; then
  LINK_OBJ="$(find "$ARTIFACT_DIR/__moonbit_link_core__" -maxdepth 1 -name '*.o' 2>/dev/null | head -1 || true)"
fi
if [ -z "$LINK_OBJ" ] || [ ! -f "$LINK_OBJ" ]; then
  echo "error: MoonBit link object not found beside $ARTIFACT_ARCHIVE" >&2
  exit 1
fi
echo "artifact: $ARTIFACT_PACKAGE -> $ARTIFACT_ARCHIVE"

echo "== compiling moonbit runtime for iOS $SDK_KIND =="
RTSRC="$HOME/.moon/lib/runtime"
RTBUILD="$BUILD_ROOT/runtime"
mkdir -p "$RTBUILD"
RTFILES="runtime.c utf.c stdio.c sync_io.c c_buffer.c env.c dir.c fs.c signal.c tty.c event_bus.c fd_util.c io_unix.c kqueue.c watch_kqueue.c backtrace.c"
RT_OBJS=""
for f in $RTFILES; do
  obj="$RTBUILD/${f%.c}.o"
  xcrun --sdk "$SDK_NAME" clang -c "$RTSRC/$f" -o "$obj" \
    -target "$TARGET" -isysroot "$SDK_PATH" "$MIN_VERSION_FLAG" \
    -I"$HOME/.moon/include" -I"$DENGUI_ROOT/hosts/ios/rtstubs" -O2 -fPIC
  RT_OBJS="$RT_OBJS $obj"
done
xcrun --sdk "$SDK_NAME" clang -c "$DENGUI_ROOT/hosts/ios/rtstubs/backtrace_stub.c" \
  -o "$RTBUILD/backtrace_stub.o" -target "$TARGET" -isysroot "$SDK_PATH" "$MIN_VERSION_FLAG" -O2
xcrun --sdk "$SDK_NAME" clang -c "$DENGUI_ROOT/hosts/ios/rtstubs/mimalloc_shim.c" \
  -o "$RTBUILD/mimalloc_shim.o" -target "$TARGET" -isysroot "$SDK_PATH" "$MIN_VERSION_FLAG" -O2
RT_OBJS="$RT_OBJS $RTBUILD/backtrace_stub.o $RTBUILD/mimalloc_shim.o"
# Archive rather than a bare object list: the linker pulls only referenced
# runtime objects, so non-portable dead weight neither breaks linking nor ships.
ar rcs "$RTBUILD/libruntime-ios.a" $RT_OBJS

echo "== swiftc link (iOS $SDK_KIND, $BACKEND) =="
if [ "$BACKEND" = "semantic" ]; then
  SWIFT_INPUTS=(
    "$DENGUI_ROOT/hosts/apple/AudioService.swift"
    "$DENGUI_ROOT/hosts/apple/Mirror.swift"
    "$DENGUI_ROOT/hosts/apple/VectorPath.swift"
    "$DENGUI_ROOT/hosts/apple/DebugServer.swift"
    "$DENGUI_ROOT/hosts/apple/Capture.swift"
    "$DENGUI_ROOT/hosts/apple/NativeLayout.swift"
    "$DENGUI_ROOT/hosts/ios/swiftui-main.swift"
    "$DENGUI_ROOT/hosts/ios/measure.swift"
  )
else
  SWIFT_INPUTS=(
    "$DENGUI_ROOT/hosts/apple/DebugServer.swift"
    "$DENGUI_ROOT/hosts/apple/Capture.swift"
    "$DENGUI_ROOT/hosts/ios/main.swift"
    "$DENGUI_ROOT/hosts/ios/measure.swift"
  )
fi
if [ "${#EXTRA_SWIFT[@]}" -gt 0 ]; then
  for swift_file in "${EXTRA_SWIFT[@]}"; do
    if [ ! -f "$swift_file" ]; then
      echo "error: additional Swift input not found: $swift_file" >&2
      exit 1
    fi
    SWIFT_INPUTS+=("$(cd "$(dirname "$swift_file")" && pwd)/$(basename "$swift_file")")
  done
fi

mkdir -p "$OUTPUT"
APP_DIR="$OUTPUT/$APP_NAME.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"
python3 - "$APP_DIR/Info.plist" "$BUNDLE_ID" "$APP_NAME" <<'PY'
import plistlib
import sys

path, bundle_id, app_name = sys.argv[1:4]
plist = {
    "CFBundleIdentifier": bundle_id,
    "CFBundleName": app_name,
    "CFBundleExecutable": app_name,
    "CFBundlePackageType": "APPL",
    "CFBundleShortVersionString": "0.1",
    "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": False},
    "UILaunchScreen": {},
}
with open(path, "wb") as output:
    plistlib.dump(plist, output, fmt=plistlib.FMT_XML)
PY

xcrun --sdk "$SDK_NAME" swiftc -O \
  "${SWIFT_INPUTS[@]}" \
  -import-objc-header "$BRIDGE_HEADER" \
  -target "$TARGET" -sdk "$SDK_PATH" \
  -Xcc -isysroot -Xcc "$SDK_PATH" \
  -Xlinker -syslibroot -Xlinker "$SDK_PATH" \
  "$LINK_OBJ" "$RTBUILD/libruntime-ios.a" \
  -lm \
  -o "$APP_DIR/$APP_NAME"

echo "built: $APP_DIR"
if [ "$SDK_KIND" = device ]; then
  echo "note: device bundles still require a valid Apple signing step before installation" >&2
fi
