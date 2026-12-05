#!/usr/bin/env bash
# Package the browser version for itch.io → build/Marriage-itch.zip
# (Build first with tools/build_all.sh, after setting DEFAULT_SERVER in
#  scripts/core/GameConfig.gd so the page joins your permanent server.)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT/build/web"
[[ -f index.html ]] || { echo "No web build — run tools/build_all.sh first"; exit 1; }
rm -f ../Marriage-itch.zip
zip -qr ../Marriage-itch.zip index.html index.js index.wasm index.pck index.png \
  index.icon.png index.apple-touch-icon.png index.audio.worklet.js index.audio.position.worklet.js
ls -lh ../Marriage-itch.zip
grep -q 'DEFAULT_SERVER := ""' "$ROOT/scripts/core/GameConfig.gd" && \
  echo "Note: DEFAULT_SERVER is empty — players will have to type the server address." || true
