#!/bin/bash
# Build a demo APK: the demo's web bundle inside the Android WebView shell.
# Uses the Android SDK tools directly (aapt2, d8, zipalign, apksigner) —
# no gradle, no kotlin, no network dependencies.
set -e
cd "$(dirname "$0")/.."

demo="${1:-todo}"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
PLATFORM="$SDK/platforms/android-37.0/android.jar"
BT="$SDK/build-tools/36.0.0"
KEYSTORE="$HOME/.android/debug.keystore"
OUT="dist/android/$demo"
PKG="hosts/android"

for tool in "$PLATFORM" "$BT/aapt2" "$BT/d8" "$BT/zipalign" "$BT/apksigner"; do
  if [ ! -e "$tool" ]; then echo "missing: $tool" >&2; exit 1; fi
done
if [ ! -d "dist/$demo" ]; then
  echo "dist/$demo missing — run ./scripts/build-web.sh first" >&2
  exit 1
fi

rm -rf "$OUT"
mkdir -p "$OUT/assets/www" "$OUT/classes" "$OUT/dex"
cp dist/"$demo"/index.html dist/"$demo"/dengui.js dist/"$demo"/audio.js dist/"$demo"/bundle.js "$OUT/assets/www/"

echo "[android] compiling java"
javac -source 11 -target 11 \
  -cp "$PLATFORM" \
  -d "$OUT/classes" \
  "$PKG/src/ai/dengui/shell/MainActivity.java"

echo "[android] dexing"
"$BT/d8" --lib "$PLATFORM" --min-api 24 --output "$OUT/dex" \
  "$OUT/classes/ai/dengui/shell/"*.class 2>/dev/null || \
"$BT/d8" --lib "$PLATFORM" --min-api 24 --output "$OUT/dex" \
  "$OUT/classes/ai/dengui/shell/MainActivity.class" "$OUT/classes/ai/dengui/shell/MainActivity\$1.class"

echo "[android] linking resources"
"$BT/aapt2" link \
  -o "$OUT/base.apk" \
  -I "$PLATFORM" \
  --manifest "$PKG/AndroidManifest.xml" \
  -A "$OUT/assets"

cd "$OUT"
cp base.apk with-dex.apk
zip -q -j with-dex.apk dex/classes.dex
"$BT/zipalign" -f 4 with-dex.apk aligned.apk
"$BT/apksigner" sign \
  --ks "$KEYSTORE" --ks-pass pass:android --key-pass pass:android \
  --out "$demo.apk" aligned.apk
cd - >/dev/null

echo "[android] built dist/android/$demo/$demo.apk"
