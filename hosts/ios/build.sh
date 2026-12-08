#!/bin/bash
# Build a demo's iOS simulator app through the reusable packaging scaffold:
#   ./build.sh <demo> [canvas|semantic]
set -euo pipefail
DEMO="${1:?usage: build.sh <demo> [canvas|semantic]}"
BACKEND="${2:-canvas}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

case "$BACKEND" in
  canvas) OUT="dist/ios/$DEMO" ;;
  semantic) OUT="dist/ios/$DEMO-semantic" ;;
  *) echo "error: backend must be canvas or semantic" >&2; exit 2 ;;
esac

exec "$ROOT/hosts/ios/build-app.sh" \
  --root "$ROOT" \
  --entry "demos/$DEMO/mac/entry.mbt" \
  --entry-imports "dengui/core,dengui/shell,dengui/demos/$DEMO" \
  --module dengui \
  --bundle-id org.moonbit.dengui.demo \
  --app-name dengui-demo \
  --output "$OUT" \
  --backend "$BACKEND" \
  --sdk simulator
