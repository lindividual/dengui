#!/bin/bash
# Run cross-host decode & $values patch microbenchmarks (Apple, Android, Web).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "== [1/3] Apple decode & \$values patch microbenchmark =="
if command -v swift >/dev/null 2>&1; then
  swift test --build-system native --package-path hosts/apple --filter DecodeBenchTests
else
  echo "skip: swift not found"
fi

echo "== [2/3] Android decode & COW \$values patch microbenchmark =="
if [ -z "${ANDROID_HOME:-}" ]; then
  for cand in "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    if [ -d "$cand" ]; then
      export ANDROID_HOME="$cand"
      break
    fi
  done
fi
if [ -x "$ROOT/_build/gradle-dist/gradle-8.13/bin/gradle" ]; then
  GRADLE="$ROOT/_build/gradle-dist/gradle-8.13/bin/gradle"
elif command -v gradle >/dev/null 2>&1; then
  GRADLE="$(command -v gradle)"
else
  GRADLE=""
fi
if [ -n "$GRADLE" ] && { [ -n "${ANDROID_HOME:-}" ] || [ -f "$ROOT/hosts/android/local.properties" ]; }; then
  (cd hosts/android && "$GRADLE" --no-daemon :dengui-android:testDebugUnitTest --tests ai.dengui.android.DecodeBenchTest --info | grep -E '\[bench:android\]|BUILD')
else
  echo "skip: gradle or ANDROID_HOME not found"
fi

echo "== [3/3] Web DGW2 wire & live core tests =="
if command -v node >/dev/null 2>&1; then
  node --test hosts/web/deng-wire-binary.test.mjs
else
  echo "skip: node not found"
fi
