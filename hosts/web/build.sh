#!/bin/bash
# Build the Web Todo shell linked against MoonBit's shared JS ESM foreign library.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

ENTRY="${1:-demos/todo/app}"
OUT_DIR="dist/web/todo"
BUILD_LOG="_build/web-moon-build.log"

mkdir -p _build "$OUT_DIR"

echo "== moon build (js: $ENTRY) =="
moon build -q --target js --output-json "$ENTRY" >"$BUILD_LOG"

JS_BUNDLE="$(python3 - "$BUILD_LOG" <<'PY'
import json
import sys

path = None
with open(sys.argv[1], encoding="utf-8") as fh:
    for line in fh:
        try:
            item = json.loads(line)
        except json.JSONDecodeError:
            continue
        if item.get("$message_type") == "artifact" and item.get("target_backend") == "js":
            path = item.get("path")
if not path:
    raise SystemExit("error: moon build did not report a js artifact")
print(path)
PY
)"

cp "$JS_BUNDLE" "$OUT_DIR/bundle.js"
cp hosts/web/deng-core.js "$OUT_DIR/deng-core.js"
cp hosts/web/todo.js "$OUT_DIR/todo.js"
cp hosts/web/index.html "$OUT_DIR/index.html"

echo "built: $OUT_DIR"
