#!/bin/bash
# Build a demo's iOS simulator app: ./build.sh <demo>
#
# The moonbit native toolchain targets the host by default; iOS is the
# same arm64 codegen with different cc-flags (in the entry's moon.pkg).
# What the toolchain cannot know is how to build its runtime support
# objects for iOS — so this script compiles them itself from the C
# sources that ship with the toolchain (~/.moon/lib/runtime).
set -e
set -o pipefail
DEMO="${1:?usage: build.sh <demo> [canvas|semantic]}"
BACKEND="${2:-canvas}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

SIM_SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
TARGET=arm64-apple-ios17.0-simulator
RTSRC="$HOME/.moon/lib/runtime"
RTBUILD="_build/ios-runtime"
mkdir -p "$RTBUILD"

echo "== generating ios entry package =="
# the ios entry is the mac composition root verbatim — only the cc-flags
# differ. it is generated rather than checked in for two reasons: the sdk
# path is machine-local, and a permanent ios-targeted package would break
# `moon test` for the host (test binaries link the host runtime)
ENTRY_DIR="demos/$DEMO/ios"
rm -rf "$ENTRY_DIR"
mkdir -p "$ENTRY_DIR"
cp "demos/$DEMO/mac/entry.mbt" "$ENTRY_DIR/entry.mbt"
cat > "$ENTRY_DIR/moon.pkg" <<EOF
import {
  "dengui/core",
  "dengui/shell",
  "dengui/demos/$DEMO",
}

pkgtype(kind: "foreign_library")

options(
  link: {
    "native": {
      "cc-flags": "-target $TARGET -isysroot $SIM_SDK",
    },
  },
  targets: {
    "entry.mbt": [ "native" ],
  },
)

warnings = "-unused_package"
EOF

echo "== moon build (native, ios cc-flags) =="
moon build --target native "demos/$DEMO/ios" 2>&1 | grep -v Finished || true
rm -rf "$ENTRY_DIR"

LINK_OBJ=$(find "_build/native/debug/build/demos/$DEMO/ios/__moonbit_link_core__" -name '*.o' 2>/dev/null | head -1)
if [ -z "$LINK_OBJ" ]; then
  echo "link object not found for demos/$DEMO/ios" >&2
  exit 1
fi

echo "== compiling moonbit runtime for iOS simulator =="
# the portable posix subset: everything the linker can possibly need,
# platform-specific files for other OSes excluded
# minimal set: what the demos actually pull in. async-dependent files
# (event loops, process spawning) are needed only because shell links
# the async runtime for its debug server and paint clock — several are
# not portable to iOS and the demos never call them, so dead symbols
# stay dead
RTFILES="runtime.c utf.c stdio.c sync_io.c c_buffer.c env.c dir.c fs.c signal.c tty.c event_bus.c fd_util.c io_unix.c kqueue.c watch_kqueue.c backtrace.c"
RT_OBJS=""
for f in $RTFILES; do
  obj="$RTBUILD/${f%.c}.o"
  if [ ! -f "$obj" ] || [ "$RTSRC/$f" -nt "$obj" ]; then
    clang -c "$RTSRC/$f" -o "$obj" \
      -target "$TARGET" -isysroot "$SIM_SDK" \
      -I"$HOME/.moon/include" -Ihosts/ios/rtstubs -O2 -fPIC 2>&1 | head -5
  fi
done
clang -c hosts/ios/rtstubs/backtrace_stub.c -o "$RTBUILD/backtrace_stub.o" \
  -target "$TARGET" -isysroot "$SIM_SDK" -O2 2>&1 | head -5
clang -c hosts/ios/rtstubs/mimalloc_shim.c -o "$RTBUILD/mimalloc_shim.o" \
  -target "$TARGET" -isysroot "$SIM_SDK" -O2 2>&1 | head -5
RT_OBJS=""
for f in $RTFILES; do
  RT_OBJS="$RT_OBJS $RTBUILD/${f%.c}.o"
done
RT_OBJS="$RT_OBJS $RTBUILD/backtrace_stub.o $RTBUILD/mimalloc_shim.o"
# archive, never a bare object list: the linker pulls only what the app
# references, so non-portable dead weight (fs, process spawning) neither
# breaks the link nor ships in the binary
ar rcs "$RTBUILD/libruntime-ios.a" $RT_OBJS

echo "== swiftc link (iOS) =="
if [ "$BACKEND" = "semantic" ]; then
  OUT="dist/ios/$DEMO-semantic"
  SWIFT_INPUTS="hosts/apple/AudioService.swift hosts/apple/Mirror.swift hosts/apple/VectorPath.swift hosts/apple/DebugServer.swift hosts/apple/Capture.swift hosts/apple/NativeLayout.swift hosts/ios/swiftui-main.swift hosts/ios/measure.swift"
else
  OUT="dist/ios/$DEMO"
  SWIFT_INPUTS="hosts/apple/DebugServer.swift hosts/apple/Capture.swift hosts/ios/main.swift hosts/ios/measure.swift"
fi
rm -rf "$OUT"
mkdir -p "$OUT/dengui-demo.app"
cp hosts/ios/Info.plist "$OUT/dengui-demo.app/Info.plist"

SDKROOT="$SIM_SDK" swiftc -O \
  $SWIFT_INPUTS \
  -import-objc-header hosts/ios/bridge.h \
  -target "$TARGET" -sdk "$SIM_SDK" \
  -Xcc -isysroot -Xcc "$SIM_SDK" \
  -Xlinker -syslibroot -Xlinker "$SIM_SDK" \
  "$LINK_OBJ" "$RTBUILD/libruntime-ios.a" \
  -lm \
  -o "$OUT/dengui-demo.app/dengui-demo" 2>&1 | head -100

echo "built: $OUT/dengui-demo.app"
