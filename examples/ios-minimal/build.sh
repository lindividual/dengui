#!/bin/bash
# Minimal in-repo consumer of the reusable iOS packaging scaffold.
# It intentionally reuses the todo demo entry instead of copying framework
# linking steps; downstream applications should point --entry at their own
# composition root.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

exec "$ROOT/hosts/ios/build-app.sh" \
  --root "$ROOT" \
  --entry demos/todo/mac \
  --module dengui \
  --bundle-id org.moonbit.dengui.examples.minimal \
  --app-name dengui-ios-minimal \
  --output dist/ios/examples/minimal \
  --backend semantic \
  --sdk simulator
