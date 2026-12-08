#!/bin/bash
# Build the Apple geometry validation fixture for the iOS simulator.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

exec "$ROOT/hosts/ios/build-app.sh" \
  --root "$ROOT" \
  --entry "fixtures/applegeometry/entry.mbt" \
  --entry-imports "dengui/core,dengui/shell" \
  --module dengui \
  --bundle-id org.moonbit.dengui.demo \
  --app-name dengui-demo \
  --output dist/ios/applegeometry-semantic \
  --backend semantic \
  --sdk simulator
