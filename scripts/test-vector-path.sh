#!/bin/bash
# Compile and run the Apple vector-path parser/scaling regression tests.
# These are host-specific Swift tests, complementary to the pure MoonBit
# core tests; they require a macOS toolchain with SwiftUI/AppKit.
set -e
set -o pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

OUT="$(mktemp -t dengui-vector-path-tests)"
trap 'rm -f "$OUT"' EXIT
swiftc -O \
  hosts/apple/VectorPath.swift \
  hosts/apple/VectorPathTests.swift \
  -o "$OUT"
"$OUT"
