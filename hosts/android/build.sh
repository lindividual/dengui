#!/bin/bash
# Build reusable Android :dengui-android AAR + Compose Todo APK from any MoonBit foreign_library entry.
# Usage: ./hosts/android/build.sh [--entry demos/todo/app] [--abi arm64-v8a] [build|install|launch]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

ENTRY="demos/todo/app"
ABI="${ABI:-arm64-v8a}"
MODE="build"
API=28

while [ "$#" -gt 0 ]; do
  case "$1" in
    --entry) ENTRY="${2:?missing value for --entry}"; shift 2 ;;
    --abi) ABI="${2:?missing value for --abi}"; shift 2 ;;
    build|install|launch|release) MODE="$1"; shift ;;
    *) echo "error: unknown argument: $1" >&2; exit 2 ;;
  esac
done

ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
NDK="${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/27.2.12479018}"
HOST_TAG=""
for candidate in darwin-arm64 darwin-x86_64 linux-x86_64; do
  if [ -d "$NDK/toolchains/llvm/prebuilt/$candidate" ]; then
    HOST_TAG="$candidate"
    break
  fi
done
if [ -z "$HOST_TAG" ]; then
  echo "error: Android NDK 27.2.12479018 not found under $NDK" >&2
  exit 1
fi

case "$ABI" in
  arm64-v8a) TRIPLE=aarch64-linux-android ;;
  x86_64) TRIPLE=x86_64-linux-android ;;
  *) echo "error: unsupported ABI $ABI" >&2; exit 2 ;;
esac

TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/$HOST_TAG"
CLANG="$TOOLCHAIN/bin/${TRIPLE}${API}-clang"
AR="$TOOLCHAIN/bin/llvm-ar"
OUT="_build/android-deng/$ABI"
MOON_LOG="$OUT/moon-build.log"

rm -rf "$OUT/obj" "$OUT/lib" "$OUT/moon"
mkdir -p "$OUT/obj" "$OUT/lib/$ABI" "$OUT/moon"

CCWRAP="$OUT/android-clang"
cat > "$CCWRAP" <<EOF2
#!/bin/sh
exec "$TOOLCHAIN/bin/clang" --target="$TRIPLE$API" -fPIC "\$@"
EOF2
chmod +x "$CCWRAP"

echo "== moon build (android $ABI: $ENTRY) =="
MOON_BUILD_TYPE=debug
MOON_ARGS=("$ENTRY")
if [ "$MODE" = release ]; then
  MOON_BUILD_TYPE=release
  MOON_ARGS=(--release "$ENTRY")
fi

MOON_CC="$ROOT/$CCWRAP" \
MOON_AR="$AR" \
moon build -q --target native --target-dir "$OUT/moon" --output-json "${MOON_ARGS[@]}" >"$MOON_LOG"

ARTIFACT_ARCHIVE="$(python3 - "$MOON_LOG" <<'PY'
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
LINK_OBJS="$(find "$LINK_DIR" -name '*.o')"

BUILD_ROOT="$OUT/moon/native/$MOON_BUILD_TYPE/build"
RT_A="$BUILD_ROOT/libruntime.a"
if [ ! -f "$RT_A" ]; then
  "$AR" rcs "$RT_A" "$BUILD_ROOT"/runtime-*.o
fi
DEP_AS="$(find "$BUILD_ROOT" -name '*.a' ! -name 'libruntime.a' 2>/dev/null | tr '\n' ' ')"

echo "== linking libdeng_core.so ($ABI) =="
"$CLANG" -fPIC -O2 -c hosts/android/jni/deng_jni_bridge.c -o "$OUT/obj/deng_jni_bridge.o"
"$CLANG" -shared -O2 -o "$OUT/lib/$ABI/libdeng_core.so" \
  "$OUT/obj/deng_jni_bridge.o" \
  $LINK_OBJS \
  -Wl,--start-group $DEP_AS "$RT_A" -Wl,--end-group \
  -llog -ldl -lm

GRADLE_DIR=_build/gradle-dist
GRADLE="$GRADLE_DIR/gradle-8.13/bin/gradle"
GRADLE_SHA256=20f1b1176237254a6fc204d8434196fa11a4cfb387567519c61556e8710aed78
if [ ! -x "$GRADLE" ]; then
  mkdir -p "$GRADLE_DIR"
  curl -fsSL -o "$GRADLE_DIR/gradle.zip" https://services.gradle.org/distributions/gradle-8.13-bin.zip
  if command -v sha256sum >/dev/null 2>&1; then
    echo "$GRADLE_SHA256  $GRADLE_DIR/gradle.zip" | sha256sum -c - >/dev/null
  else
    echo "$GRADLE_SHA256  $GRADLE_DIR/gradle.zip" | shasum -a 256 -c - >/dev/null
  fi
  unzip -q -o "$GRADLE_DIR/gradle.zip" -d "$GRADLE_DIR"
fi

echo "== gradle :dengui-android:assembleRelease & :app:assembleDebug =="
export ABI
export ANDROID_HOME
"$GRADLE" -p hosts/android --no-daemon :dengui-android:assembleRelease :app:assembleDebug

AAR_SOURCE="hosts/android/dengui-android/build/outputs/aar/dengui-android-release.aar"
APK_SOURCE="hosts/android/app/build/outputs/apk/debug/app-debug.apk"
if [ ! -f "$AAR_SOURCE" ]; then
  echo "error: expected AAR missing: $AAR_SOURCE" >&2
  exit 1
fi
if [ ! -f "$APK_SOURCE" ]; then
  echo "error: expected APK missing: $APK_SOURCE" >&2
  exit 1
fi

mkdir -p "dist/android"
cp "$AAR_SOURCE" "dist/android/dengui-android.aar"
cp "$APK_SOURCE" "dist/android/todo.apk"
echo "built: dist/android/dengui-android.aar"
echo "built: dist/android/todo.apk"

PKG="ai.dengui.compose"
ADB="$ANDROID_HOME/platform-tools/adb"
case "$MODE" in
  install|launch)
    "$ADB" wait-for-device
    "$ADB" install -r "dist/android/todo.apk"
    ;;
esac
if [ "$MODE" = launch ]; then
  "$ADB" shell am start -n "$PKG/.MainActivity"
fi
