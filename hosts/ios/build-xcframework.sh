#!/bin/bash
# Build a reusable DenguiCore.xcframework from any MoonBit foreign_library package.
# Usage: ./hosts/ios/build-xcframework.sh [--entry demos/music_player] [--output dist/ios] [--device]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

ENTRY="demos/music_player"
OUTPUT="dist/ios"
INCLUDE_DEVICE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --entry) ENTRY="${2:?missing value for --entry}"; shift 2 ;;
    --output) OUTPUT="${2:?missing value for --output}"; shift 2 ;;
    --device) INCLUDE_DEVICE=1; shift ;;
    *) echo "error: unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ ! -d "$ENTRY" ] || [ ! -f "$ENTRY/moon.pkg" ]; then
  echo "error: entry must be a MoonBit package directory: $ENTRY" >&2
  exit 1
fi

ENTRY_IMPORTS="$(python3 - "$ENTRY/moon.pkg" <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"import\s*\{(.*?)\}", text, re.S)
if match:
    print(",".join(re.findall(r'"([^"]+)"', match.group(1))))
PY
)"
if [ -z "$ENTRY_IMPORTS" ]; then
  echo "error: entry $ENTRY/moon.pkg has no imports" >&2
  exit 1
fi

ENTRY_ABS="$(cd "$ENTRY" && pwd)"
GENERATED_ENTRY="$(dirname "$ENTRY_ABS")/dengui_ios_xcf_$$"
cleanup() {
  rm -rf "$GENERATED_ENTRY"
}
trap cleanup EXIT

mkdir -p "$GENERATED_ENTRY"
TARGET_FILES=()
while IFS= read -r -d '' source_file; do
  base="$(basename "$source_file")"
  cp "$source_file" "$GENERATED_ENTRY/$base"
  TARGET_FILES+=("$base")
done < <(find "$ENTRY_ABS" -maxdepth 1 -type f -name '*.mbt' ! -name '*_test.mbt' -print0)

ENTRY_REL="${GENERATED_ENTRY#"$ROOT"/}"

HEADERS_DIR="$ROOT/_build/ios-xcf-headers"
rm -rf "$HEADERS_DIR"
mkdir -p "$HEADERS_DIR"
cp "$ROOT/hosts/apple/bridge.h" "$HEADERS_DIR/bridge.h"
cat > "$HEADERS_DIR/module.modulemap" <<'EOF'
module DenguiCore {
  header "bridge.h"
  export *
}
EOF

build_slice() {
  local sdk_kind="$1"
  local sdk_name target min_flag
  if [ "$sdk_kind" = "simulator" ]; then
    sdk_name="iphonesimulator"
    target="arm64-apple-ios17.0-simulator"
    min_flag="-mios-simulator-version-min=17.0"
  else
    sdk_name="iphoneos"
    target="arm64-apple-ios17.0"
    min_flag="-miphoneos-version-min=17.0"
  fi
  local sdk_path
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"

  {
    printf 'import {\n'
    local old_ifs="$IFS"
    IFS=','
    for imp in $ENTRY_IMPORTS; do
      imp="$(printf '%s' "$imp" | sed 's/^ *//; s/ *$//')"
      [ -n "$imp" ] && printf '  "%s",\n' "$imp"
    done
    IFS="$old_ifs"
    printf '}\n\npkgtype(kind: "foreign_library")\n\noptions(\n  link: {\n    "native": {\n      "cc-flags": "-target %s -isysroot %s %s",\n    },\n  },\n  targets: {\n' "$target" "$sdk_path" "$min_flag"
    for tf in "${TARGET_FILES[@]}"; do
      printf '    "%s": [ "native" ],\n' "$tf"
    done
    printf '  },\n)\n\nwarnings = "-unused_package"\n'
  } > "$GENERATED_ENTRY/moon.pkg"

  local build_root="$ROOT/_build/ios-xcf-$sdk_kind"
  local moon_target="$build_root/moonbit"
  local moon_log="$build_root/moon-build.log"
  rm -rf "$build_root"
  mkdir -p "$build_root"

  echo "== moon build (iOS $sdk_kind: $ENTRY) =="
  moon build -q --target native --release --target-dir "$moon_target" --output-json "$ENTRY_REL" >"$moon_log"

  local artifact_archive
  artifact_archive="$(python3 - "$moon_log" <<'PY'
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
  local link_obj
  link_obj="$(find "$(dirname "$artifact_archive")/__moonbit_link_core__" -maxdepth 1 -name '*.o' | head -1)"

  echo "== compiling moonbit runtime (iOS $sdk_kind) =="
  local rtsrc="$HOME/.moon/lib/runtime"
  local rtbuild="$build_root/runtime"
  mkdir -p "$rtbuild"
  local rtfiles="runtime.c utf.c stdio.c sync_io.c c_buffer.c env.c dir.c fs.c signal.c tty.c event_bus.c fd_util.c io_unix.c kqueue.c watch_kqueue.c backtrace.c"
  local rt_objs=""
  for f in $rtfiles; do
    local obj="$rtbuild/${f%.c}.o"
    xcrun --sdk "$sdk_name" clang -c "$rtsrc/$f" -o "$obj" \
      -target "$target" -isysroot "$sdk_path" "$min_flag" \
      -I"$HOME/.moon/include" -I"$ROOT/hosts/ios/rtstubs" -O2 -fPIC
    rt_objs="$rt_objs $obj"
  done
  xcrun --sdk "$sdk_name" clang -c "$ROOT/hosts/ios/rtstubs/backtrace_stub.c" \
    -o "$rtbuild/backtrace_stub.o" -target "$target" -isysroot "$sdk_path" "$min_flag" -O2
  xcrun --sdk "$sdk_name" clang -c "$ROOT/hosts/ios/rtstubs/mimalloc_shim.c" \
    -o "$rtbuild/mimalloc_shim.o" -target "$target" -isysroot "$sdk_path" "$min_flag" -O2
  rt_objs="$rt_objs $rtbuild/backtrace_stub.o $rtbuild/mimalloc_shim.o"

  local slice_lib="$build_root/libdengui_core.a"
  libtool -static -o "$slice_lib" "$link_obj" $rt_objs
  echo "$slice_lib" >&2
}

build_slice simulator
XCF_ARGS=(-library "$ROOT/_build/ios-xcf-simulator/libdengui_core.a" -headers "$HEADERS_DIR")

if [ "$INCLUDE_DEVICE" -eq 1 ]; then
  build_slice device
  XCF_ARGS+=(-library "$ROOT/_build/ios-xcf-device/libdengui_core.a" -headers "$HEADERS_DIR")
fi

mkdir -p "$OUTPUT"
XCF_OUT="$OUTPUT/DenguiCore.xcframework"
rm -rf "$XCF_OUT"
xcodebuild -create-xcframework "${XCF_ARGS[@]}" -output "$XCF_OUT" >/dev/null
echo "built: $XCF_OUT"
