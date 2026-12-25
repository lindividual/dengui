#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dengui-test-quiet.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

run_suite() {
  local name="$1"
  local summary_pattern="$2"
  shift 2
  local log="$TMP_DIR/${name}.log"
  local start_ts end_ts elapsed
  start_ts="$(date +%s)"

  if "$@" >"$log" 2>&1; then
    end_ts="$(date +%s)"
    elapsed="$((end_ts - start_ts))"
    local summary=""
    if [[ -n "$summary_pattern" ]]; then
      summary="$(grep -E "$summary_pattern" "$log" | tail -n 1 | sed 's/^[[:space:]]*//')" || true
    fi
    if [[ -n "$summary" ]]; then
      printf '✔ %-7s (%ss)  %s\n' "$name" "$elapsed" "$summary"
    else
      printf '✔ %-7s (%ss)  ok\n' "$name" "$elapsed"
    fi
  else
    local rc=$?
    end_ts="$(date +%s)"
    elapsed="$((end_ts - start_ts))"
    printf '✘ %-7s (%ss)  FAILED (exit %d)\n' "$name" "$elapsed" "$rc" >&2
    cat "$log" >&2
    return "$rc"
  fi
}

run_moon() {
  local failed=0
  run_suite "moon-wire-v3" 'Total tests:|Ok, passed!' \
    moon test wire_v3 --target native --deny-warn || failed=1
  run_suite "moon-v3" 'Total tests:|Ok, passed!' \
    moon test v3 --target native --deny-warn || failed=1
  run_suite "moon-studio" 'Total tests:|Ok, passed!' \
    moon test demos/studio --target native --deny-warn || failed=1
  run_suite "moon-music" 'Total tests:|Ok, passed!' \
    moon test demos/music_player --target native --deny-warn || failed=1
  run_suite "moon" 'Total tests:|Ok, passed!' \
    moon test ui --target native --deny-warn || failed=1
  run_suite "moon-driver" 'Total tests:|Ok, passed!' \
    moon test ui/driver --target native --deny-warn || failed=1
  run_suite "moon-codegen" 'Total tests:|Ok, passed!' \
    moon test codegen --target native --deny-warn || failed=1
  run_suite "wire-v3-drift" 'ok|checked' \
    moon run --target native scripts/cmd/dengui -- codegen \
      --wire-v3 wire_v3/wire_v3_protocol.schema.json --check \
      --swift hosts/apple/DengWireV3Protocol.generated.swift \
      --kotlin hosts/android/dengui-android/src/main/java/ai/dengui/android/DengWireV3Protocol.generated.kt \
      --kotlin-package ai.dengui.android \
      --js hosts/web/deng-wire-v3-protocol.generated.js || failed=1
  return "$failed"
}

run_apple() {
  run_suite "apple" 'Executed [0-9]+ tests?' \
    swift test --build-system native --package-path hosts/apple -q
}

run_android() {
  local gradle_bin="${GRADLE_BIN:-_build/gradle-dist/gradle-8.13/bin/gradle}"
  local android_home="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  run_suite "android" 'BUILD SUCCESSFUL' \
    env ANDROID_HOME="$android_home" "$gradle_bin" -p hosts/android --no-daemon test
}

run_web() {
  local failed=0
  run_suite "web-v3" 'v3 PrimitiveTree.*checks passed' \
    moon run hosts/web/test-v3.mbtx || failed=1
  run_suite "web-geo" 'geometry audit passed' \
    moon run hosts/web/audit-v3.mbtx || failed=1
  run_suite "web" '^ℹ (pass|tests) [0-9]+|ok [0-9]+' \
    node --test \
      hosts/web/semantic-conformance.test.mjs \
      hosts/web/deng-gestures.test.mjs \
      hosts/web/deng-slots.test.mjs \
      hosts/web/expressiveness-conformance.test.mjs \
      hosts/web/deng-v3-worker.test.mjs \
      hosts/web/deng-geometry-audit.test.mjs \
      hosts/web/deng-v3-host.test.mjs || failed=1
  return "$failed"
}

if [[ $# -eq 0 ]]; then
  suites=(moon apple android web)
else
  suites=("$@")
fi

failed=0
for suite in "${suites[@]}"; do
  case "$suite" in
    moon)    run_moon    || failed=1 ;;
    apple)   run_apple   || failed=1 ;;
    android) run_android || failed=1 ;;
    web)     run_web     || failed=1 ;;
    all)
      run_moon    || failed=1
      run_apple   || failed=1
      run_android || failed=1
      run_web     || failed=1
      ;;
    -h|--help)
      echo "Usage: $0 [moon|apple|android|web|all ...]"
      exit 0
      ;;
    *)
      echo "Unknown suite: $suite (expected: moon, apple, android, web, all)" >&2
      exit 2
      ;;
  esac
done

exit "$failed"
