#!/bin/bash
# Build every demo's web bundle and assemble dist/<demo>/ as a static
# site: index.html + dengui.js/audio.js (the shell) + bundle.js (the app).
set -e
cd "$(dirname "$0")/.."
moon build --target js 2>&1 | grep -v Finished || true
for demo in chat music reminder snake todo virtualprobe; do
  src="_build/js/debug/build/demos/$demo/web"
  [ -f "$src/web.js" ] || continue
  out="dist/$demo"
  mkdir -p "$out"
  cp "$src/web.js" "$out/bundle.js"
  cp webcanvas/dengui.js "$out/dengui.js"
  cp webcanvas/audio.js "$out/audio.js"
  cat > "$out/index.html" <<'HTML'
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
<link rel="icon" href="data:,">
<title>dengui</title>
<style>
  html, body { margin: 0; height: 100%; overflow: hidden; background: #f5f5f7; }
  #app { position: fixed; inset: 0; }
  input {
    font: 15px -apple-system, system-ui, sans-serif;
    padding: 0 12px; border: 1px solid #d1d1d6; border-radius: 18px;
    background: white; outline: none;
  }
  input:focus { border-color: #0a84ff; box-shadow: 0 0 0 3px rgba(10,132,255,.2); }
</style>
</head>
<body>
<div id="app"></div>
<script type="module" src="./dengui.js"></script>
</body>
</html>
HTML
  echo "dist/$demo assembled"
done
