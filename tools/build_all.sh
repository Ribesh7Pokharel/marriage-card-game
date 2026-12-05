#!/usr/bin/env bash
# Build every version of Marriage into build/:
#   build/web/            browser version (used by host_online.sh)
#   build/Marriage-Windows.zip, build/Marriage-Mac.zip, build/Marriage-Android.apk
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot.app/Contents/MacOS/Godot}"
cd "$ROOT"
mkdir -p build/web build/windows build/mac build/android
touch build/.gdignore   # keep Godot from importing build output

export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-$HOME/.android/debug.keystore}"
export GODOT_ANDROID_KEYSTORE_DEBUG_USER="${GODOT_ANDROID_KEYSTORE_DEBUG_USER:-androiddebugkey}"
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="${GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD:-android}"

echo "Building Web...";     "$GODOT" --headless --path . --export-release "Web" build/web/index.html >/dev/null 2>&1
echo "Building Windows..."; "$GODOT" --headless --path . --export-release "Windows Desktop" build/windows/Marriage.exe >/dev/null 2>&1
echo "Building Mac...";     "$GODOT" --headless --path . --export-release "macOS" build/mac/Marriage.zip >/dev/null 2>&1
echo "Building Android..."; "$GODOT" --headless --path . --export-debug "Android" build/android/Marriage.apk >/dev/null 2>&1

rm -f build/Marriage-Windows.zip
(cd build/windows && zip -qr ../Marriage-Windows.zip Marriage.exe Marriage.pck)
cp build/mac/Marriage.zip build/Marriage-Mac.zip
cp build/android/Marriage.apk build/Marriage-Android.apk
echo
ls -lh build/web/index.html build/Marriage-*
