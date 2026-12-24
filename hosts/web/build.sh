#!/bin/bash
# Build the Web Todo shell linked against MoonBit's shared JS ESM foreign library.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
export PATH="$HOME/.moon/bin:$PATH"

ENTRY="${1:-demos/todo/app}"
APP_NAME="todo"
HTML_SRC="hosts/web/index.html"
SCRIPT_SRC="hosts/web/todo.js"
if [ "$ENTRY" = "demos/chat_realtime/app" ]; then
  APP_NAME="chat"
  HTML_SRC="hosts/web/chat.html"
  SCRIPT_SRC="hosts/web/chat.js"
fi
OUT_DIR="dist/web/$APP_NAME"
BUILD_LOG="_build/web-$APP_NAME-moon-build.log"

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
cp hosts/web/deng-wire-binary.js "$OUT_DIR/deng-wire-binary.js"
cp hosts/web/deng-semantic-protocol.generated.js "$OUT_DIR/deng-semantic-protocol.generated.js"
cp "$SCRIPT_SRC" "$OUT_DIR/$(basename "$SCRIPT_SRC")"
cp "$HTML_SRC" "$OUT_DIR/index.html"

echo "built: $OUT_DIR"
