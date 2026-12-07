#!/bin/bash
# Native Android semantic shell: MoonBit native core over JNI, mirrored
# into Jetpack Compose. Adapted from the wei-agent shell — the MoonBit
# toolchain cross-compiles the runtime itself when MOON_CC/MOON_AR point
# at the NDK toolchain.
#   ./build.sh <demo> [build|install|launch]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
DEMO="${1:-todo}"
MODE="${2:-build}"
if [ -z "${ABI:-}" ]; then
  case "$(uname -m)" in
    arm64|aarch64) ABI=arm64-v8a ;;
    *) ABI=x86_64 ;;
  esac
fi
API=28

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
  echo "error: Android NDK 27.2.12479018 not found; install with:" >&2
  echo "  sdkmanager 'ndk;27.2.12479018'" >&2
  exit 1
fi
case "$ABI" in
  x86_64) TRIPLE=x86_64-linux-android ;;
  arm64-v8a) TRIPLE=aarch64-linux-android ;;
  *) echo "error: unsupported ABI $ABI" >&2; exit 2 ;;
esac

TOOLCHAIN="$NDK/toolchains/llvm/prebuilt/$HOST_TAG"
CLANG="$TOOLCHAIN/bin/${TRIPLE}${API}-clang"
AR="$TOOLCHAIN/bin/llvm-ar"
OUT="_build/android-deng/$ABI"
PKG="ai.dengui.compose"
APK="$OUT/deng-$DEMO-android.apk"

rm -rf "$OUT/obj" "$OUT/lib" "$OUT/moon"
mkdir -p "$OUT/obj" "$OUT/lib/$ABI" "$OUT/moon"

CCWRAP="$OUT/android-clang"
cat > "$CCWRAP" <<EOF2
#!/bin/sh
exec "$TOOLCHAIN/bin/clang" --target="$TRIPLE$API" -fPIC "\$@"
EOF2
chmod +x "$CCWRAP"

echo "== moon build (android $ABI) =="
MOON_BUILD_TYPE=debug
set -- "demos/$DEMO/mac"
if [ "$MODE" = release ]; then
  MOON_BUILD_TYPE=release
  set -- --release "$@"
fi
PATH="$HOME/.moon/bin:$HOME/.local/bin:$PATH" \
MOON_CC="$ROOT/$CCWRAP" \
MOON_AR="$AR" \
moon build -q --target native --target-dir "$OUT/moon" "$@"

ARCHIVE=$(find "$OUT/moon/native/$MOON_BUILD_TYPE/build/demos/$DEMO/mac" -maxdepth 1 -name 'mac.a' | head -1)
if [ -z "$ARCHIVE" ]; then
  echo "error: entry archive not found under $OUT/moon" >&2
  exit 1
fi

echo "== linking libdeng_core.so =="
"$CLANG" -fPIC -O2 \
  -c hosts/android-compose/jni/deng_android_shell.c -o "$OUT/obj/deng_android_shell.o"
"$CLANG" -shared -O2 -o "$OUT/lib/$ABI/libdeng_core.so" \
  "$OUT/obj/deng_android_shell.o" \
  "$ROOT/$ARCHIVE" \
  -llog -ldl -lm

echo "== gradle assembleDebug =="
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

export ABI
export ANDROID_HOME
"$GRADLE" -p hosts/android-compose --no-daemon :app:assembleDebug
APK_SOURCE="hosts/android-compose/app/build/outputs/apk/debug/app-debug.apk"
if [ ! -f "$APK_SOURCE" ]; then
  echo "error: expected APK missing: $APK_SOURCE" >&2
  exit 1
fi
mkdir -p "dist/android-compose"
cp "$APK_SOURCE" "dist/android-compose/$DEMO.apk"
echo "built: dist/android-compose/$DEMO.apk"

case "$MODE" in
  build|release) ;;
  install|launch)
    "$ANDROID_HOME/platform-tools/adb" wait-for-device
    "$ANDROID_HOME/platform-tools/adb" install -r "dist/android-compose/$DEMO.apk"
    ;;
esac
if [ "$MODE" = launch ]; then
  "$ANDROID_HOME/platform-tools/adb" shell am start -n "$PKG/.MainActivity"
fi
