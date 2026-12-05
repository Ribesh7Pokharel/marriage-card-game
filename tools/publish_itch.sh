#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════
#  publish_itch.sh — build and upload Marriage to itch.io with butler.
#
#    tools/publish_itch.sh          → rebuild + upload the browser version
#    tools/publish_itch.sh --all    → also upload the Android / Mac / Windows apps
#    tools/publish_itch.sh --no-build  → upload what's already in build/
#
#  One-time setup: install butler (https://itch.io/docs/butler/) and run
#  `butler login`. Uploads go to the channels below; butler only sends
#  what changed, so updates are quick.
# ═══════════════════════════════════════════════════════════════
set -euo pipefail

ITCH_TARGET="${ITCH_TARGET:-duplicate-6919/marriage-card-game}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUTLER="${BUTLER:-$(command -v butler || true)}"
[[ -z "$BUTLER" && -x "$HOME/bin/butler" ]] && BUTLER="$HOME/bin/butler"

if [[ -z "$BUTLER" ]]; then
  echo "butler isn't installed (or not on your PATH)."
  echo "Install it from https://itch.io/docs/butler/installing.html, then run: butler login"
  exit 1
fi

BUILD=1; ALL=0
for arg in "$@"; do
  case "$arg" in
    --no-build) BUILD=0 ;;
    --all)      ALL=1 ;;
  esac
done

cd "$ROOT"
[[ $BUILD -eq 1 ]] && tools/build_all.sh

VERSION="$(git describe --tags --always --dirty 2>/dev/null || date +%Y.%m.%d)"
echo
echo "Uploading version $VERSION to $ITCH_TARGET ..."

"$BUTLER" push build/web "$ITCH_TARGET:html5" --userversion "$VERSION"
if [[ $ALL -eq 1 ]]; then
  "$BUTLER" push build/Marriage-Android.apk "$ITCH_TARGET:android" --userversion "$VERSION"
  "$BUTLER" push build/Marriage-Mac.zip     "$ITCH_TARGET:osx"     --userversion "$VERSION"
  "$BUTLER" push build/windows              "$ITCH_TARGET:windows" --userversion "$VERSION"
fi

echo
echo "Done → https://${ITCH_TARGET%%/*}.itch.io/${ITCH_TARGET##*/}"
"$BUTLER" status "$ITCH_TARGET" || true
