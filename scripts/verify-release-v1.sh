#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dengui-verify-v1.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

SKIP_ASAN=0
PLATFORMS=()

usage() {
  cat <<'EOF'
Usage: ./scripts/verify-release-v1.sh [--skip-asan] [core|web|macos|ios|android|packaging|all ...]

Runs automated 1.0.0 release verification suites per platform and prints a pass/fail summary.
Defaults to: all
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-asan) SKIP_ASAN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    core|web|macos|ios|android|packaging|all) PLATFORMS+=("$1"); shift ;;
    *) echo "Unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

if [[ ${#PLATFORMS[@]} -eq 0 ]]; then
  PLATFORMS=(all)
fi

# Web smoke tests launch Chrome directly. Resolve the common macOS and Linux
# locations once so subprocesses inherit a usable CHROME_BIN.
if [[ -z "${CHROME_BIN:-}" ]]; then
  if [[ -x "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ]]; then
    export CHROME_BIN="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  else
    for candidate in google-chrome chromium chromium-browser; do
      if command -v "$candidate" >/dev/null 2>&1; then
        export CHROME_BIN="$(command -v "$candidate")"
        break
      fi
    done
  fi
fi

RESULTS=()
FAILED=0

run_check() {
  local group="$1"
  local label="$2"
  shift 2
  local slug="${group}_${label//[^a-zA-Z0-9_-]/_}"
  local log="$TMP_DIR/${slug}.log"
  local start_ts end_ts elapsed
  start_ts="$(date +%s)"

  if "$@" >"$log" 2>&1; then
    end_ts="$(date +%s)"
    elapsed="$((end_ts - start_ts))"
    printf '  [PASS] %-38s (%ss)\n' "$label" "$elapsed"
    RESULTS+=("PASS|$group|$label|${elapsed}s")
  else
    local rc=$?
    end_ts="$(date +%s)"
    elapsed="$((end_ts - start_ts))"
    printf '  [FAIL] %-38s (%ss, exit %d)\n' "$label" "$elapsed" "$rc" >&2
    tail -n 40 "$log" >&2
    RESULTS+=("FAIL|$group|$label|exit $rc")
    FAILED=1
  fi
}

skip_check() {
  local group="$1"
  local label="$2"
  local reason="$3"
  printf '  [SKIP] %-38s (%s)\n' "$label" "$reason"
  RESULTS+=("SKIP|$group|$label|$reason")
}

verify_core() {
  echo "==> [core] MoonBit targets, codegen drift & FFI ASan"
  run_check core "moon check (native)" moon check --target native --deny-warn
  run_check core "moon test (native)" moon test --target native --deny-warn
  run_check core "moon check (js)" moon check --target js --deny-warn
  run_check core "moon test (js)" moon test --target js --deny-warn
  run_check core "moon test (wasm-gc)" moon test --target wasm-gc --deny-warn

  run_check core "codegen drift: semantic_ui_v1" \
    moon run --target native scripts/cmd/dengui -- codegen --protocol ui/protocol/semantic_ui_v1.schema.json --check \
      --swift hosts/apple/DengSemanticProtocol.generated.swift \
      --kotlin hosts/android/dengui-android/src/main/java/ai/dengui/android/DengSemanticProtocol.generated.kt \
      --kotlin-package ai.dengui.android \
      --js hosts/web/deng-semantic-protocol.generated.js \
      --dts hosts/web/deng-semantic-protocol.generated.d.ts

  run_check core "codegen drift: capabilities_v1" \
    moon run --target native scripts/cmd/dengui -- codegen --capabilities core/capabilities_v1.schema.json --check \
      --swift hosts/apple/DengCapabilities.generated.swift \
      --kotlin hosts/android/dengui-android/src/main/java/ai/dengui/android/DengCapabilities.generated.kt \
      --kotlin-package ai.dengui.android \
      --ts hosts/web/deng-capabilities.generated.d.ts

  run_check core "codegen drift: hybrid_wave slots" \
    moon run --target native scripts/cmd/dengui -- codegen --slots demos/hybrid_wave/slot_schema.json --check \
      --swift demos/hybrid_wave/apple/WaveSlot.generated.swift \
      --kotlin demos/hybrid_wave/android/WaveSlot.generated.kt \
      --kotlin-package org.dengui.hybridwave \
      --js demos/hybrid_wave/web/wave_slot.generated.js \
      --dts demos/hybrid_wave/web/wave_slot.generated.d.ts

  if [[ "$SKIP_ASAN" -eq 1 ]]; then
    skip_check core "C-FFI ASan audit" "--skip-asan"
  else
    run_check core "C-FFI ASan audit" ./scripts/verify_ffi_asan.sh
  fi
}

verify_web() {
  echo "==> [web] Conformance, bundles & browser tests"
  run_check web "unit & conformance suite" ./scripts/test-quiet.sh web
  run_check web "navigation & icon tests" \
    node --test hosts/web/deng-navigation.test.mjs hosts/web/deng-icons.test.mjs
  run_check web "build todo bundle" ./hosts/web/build.sh demos/todo/app
  run_check web "build chat bundle" ./hosts/web/build.sh demos/chat_realtime/app
  run_check web "bundle conformance test" \
    node hosts/web/conformance.test.mjs ./dist/web/todo/bundle.js ./dist/web/chat/bundle.js
  run_check web "build reading web app" moon run hosts/web/build-reading.mbtx
  run_check web "reading web tests" moon run hosts/web/test-reading.mbtx
  run_check web "scaffold external web project" moon run scripts/test-project.mbtx web
}

verify_macos() {
  echo "==> [macos] SwiftPM, release build & signing check"
  if [[ "$(uname -s)" != "Darwin" ]]; then
    skip_check macos "all macOS checks" "requires macOS host"
    return
  fi
  run_check macos "Apple SwiftPM tests" ./scripts/test-quiet.sh apple
  run_check macos "release build (strip debug)" env DENGUI_RELEASE=1 ./hosts/macos/build.sh
  run_check macos "verify DENGUI_DEBUG_PORT stripped" \
    bash -c '! strings dist/mac/todo | grep -q DENGUI_DEBUG_PORT'
  run_check macos "build Reading Journal.app" moon run hosts/macos/build-reading.mbtx
  run_check macos "Info.plist lint" plutil -lint "dist/mac/Reading Journal.app/Contents/Info.plist"
  run_check macos "codesign verify" codesign --verify --strict "dist/mac/Reading Journal.app"
  run_check macos "scaffold external macOS project" moon run scripts/test-project.mbtx macos
}

verify_ios() {
  echo "==> [ios] Simulator builds & project scaffold"
  if [[ "$(uname -s)" != "Darwin" ]]; then
    skip_check ios "all iOS checks" "requires macOS + Xcode"
    return
  fi
  run_check ios "build Todo simulator app" ./hosts/ios/build-sim.sh
  run_check ios "build Chat simulator app" ./hosts/ios/build-chat-sim.sh
  run_check ios "build Madolumo Register sim app" ./hosts/ios/build-madolumo-register-sim.sh
  run_check ios "build Reading simulator app" moon run hosts/ios/build-reading.mbtx
  run_check ios "scaffold external iOS project" moon run scripts/test-project.mbtx ios
}

verify_android() {
  echo "==> [android] Gradle unit tests, ARM64 APKs & scaffold"
  local android_home="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  if [[ ! -d "$android_home" ]]; then
    skip_check android "all Android checks" "ANDROID_HOME not found ($android_home)"
    return
  fi
  run_check android "Gradle unit tests" ./scripts/test-quiet.sh android
  run_check android "build Reading APK (arm64-v8a)" \
    env ANDROID_HOME="$android_home" ./hosts/android/build.sh --entry demos/reading/app --abi arm64-v8a build
  run_check android "verify Reading APK libdeng_core.so" \
    unzip -t dist/android/reading.apk lib/arm64-v8a/libdeng_core.so
  run_check android "build Madolumo Register APK" \
    env ANDROID_HOME="$android_home" ./hosts/android/build-madolumo-register.sh --abi arm64-v8a build
  run_check android "scaffold external Android project" \
    env ANDROID_HOME="$android_home" moon run scripts/test-project.mbtx android
}

verify_packaging() {
  echo "==> [packaging] Self-contained CLI tarball & end-to-end smoke"
  local pkg_out="$TMP_DIR/pkg"
  local pkg_tarball="$pkg_out/dengui-cli.tar.gz"
  local smoke_app="$TMP_DIR/smoke_notes"
  mkdir -p "$pkg_out"
  run_check packaging "package-cli.sh tarball" ./scripts/package-cli.sh --out "$pkg_tarball"
  run_check packaging "verify sha256 checksum" \
    bash -c "cd '$pkg_out' && shasum -a 256 dengui-cli.tar.gz > dengui-cli.tar.gz.sha256 && shasum -a 256 -c dengui-cli.tar.gz.sha256"
  run_check packaging "CLI new + inspect + build web" bash -c "
    set -euo pipefail
    moon build --target native --release scripts/cmd/dengui
    DENGUI=\"$ROOT_DIR/_build/native/release/build/scripts/cmd/dengui/dengui.exe\"
    \"\$DENGUI\" new '$smoke_app' --ui --id org.example.v1smoke
    cd '$smoke_app'
    moon test client --target native
    \"\$DENGUI\" inspect --width 390 --reduce-motion
    \"\$DENGUI\" build web
    test -f dist/web/preview.html
  "
}

for p in "${PLATFORMS[@]}"; do
  case "$p" in
    core)      verify_core ;;
    web)       verify_web ;;
    macos)     verify_macos ;;
    ios)       verify_ios ;;
    android)   verify_android ;;
    packaging) verify_packaging ;;
    all)
      verify_core
      verify_web
      verify_macos
      verify_ios
      verify_android
      verify_packaging
      ;;
  esac
done

echo ""
echo "================ 1.0.0 Verification Summary ================"
pass_cnt=0; fail_cnt=0; skip_cnt=0
for r in "${RESULTS[@]}"; do
  IFS='|' read -r st grp lbl info <<<"$r"
  printf '  %-4s | %-9s | %-38s | %s\n' "$st" "$grp" "$lbl" "$info"
  case "$st" in
    PASS) pass_cnt=$((pass_cnt + 1)) ;;
    FAIL) fail_cnt=$((fail_cnt + 1)) ;;
    SKIP) skip_cnt=$((skip_cnt + 1)) ;;
  esac
done
echo "------------------------------------------------------------"
printf 'Total: %d PASS, %d FAIL, %d SKIP\n' "$pass_cnt" "$fail_cnt" "$skip_cnt"
exit "$FAILED"
