#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════
#  host_online.sh — open a Marriage table for your friends.
#
#  Starts, on this Mac:
#    1. the game server (headless Godot, port 7777)
#    2. a little web server for the browser version (port 8060)
#    3. if `cloudflared` is installed: two free temporary internet
#       links (no account needed), so friends anywhere can play
#  Then prints the link to send. Friends open it in any browser —
#  phone or computer — type a name and press "Join table".
#
#  Keep this window open while you play. Ctrl+C closes the table.
# ═══════════════════════════════════════════════════════════════
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot.app/Contents/MacOS/Godot}"
GAME_PORT="${GAME_PORT:-7777}"
WEB_PORT="${WEB_PORT:-8060}"
LOGS="$ROOT/build/logs"
mkdir -p "$LOGS"

if [[ ! -f "$ROOT/build/web/index.html" ]]; then
  echo "No web build yet — run:  tools/build_all.sh"; exit 1
fi
if [[ ! -x "$GODOT" ]]; then
  echo "Godot not found at $GODOT  (set GODOT=/path/to/Godot)"; exit 1
fi

cleanup() { echo; echo "Closing the table..."; kill $(jobs -p) 2>/dev/null || true; }
trap cleanup EXIT INT TERM

"$GODOT" --headless --path "$ROOT" -- --server --port "$GAME_PORT" > "$LOGS/server.log" 2>&1 &
python3 "$ROOT/tools/serve_web.py" "$WEB_PORT" "$ROOT/build/web" > "$LOGS/web.log" 2>&1 &
sleep 2

LAN_IP="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo localhost)"
echo
echo "════════════════════════════════════════════════════════════"
echo "  Marriage table is open!"
echo
echo "  Android app / Mac / Windows app on your Wi-Fi:"
echo "    Play Online → table address:  $LAN_IP:$GAME_PORT"

if command -v cloudflared >/dev/null 2>&1; then
  cloudflared tunnel --no-autoupdate --url "http://localhost:$GAME_PORT" > "$LOGS/tunnel_game.log" 2>&1 &
  cloudflared tunnel --no-autoupdate --url "http://localhost:$WEB_PORT"  > "$LOGS/tunnel_web.log"  2>&1 &
  GAME_URL=""; WEB_URL=""
  for _ in $(seq 1 40); do
    GAME_URL="$(grep -oE 'https://[-a-z0-9]+\.trycloudflare\.com' "$LOGS/tunnel_game.log" | head -1 || true)"
    WEB_URL="$(grep -oE 'https://[-a-z0-9]+\.trycloudflare\.com' "$LOGS/tunnel_web.log" | head -1 || true)"
    [[ -n "$GAME_URL" && -n "$WEB_URL" ]] && break
    sleep 1
  done
  echo
  if [[ -n "$GAME_URL" && -n "$WEB_URL" ]]; then
    echo "  Anywhere in the world (send this to friends):"
    echo "    $WEB_URL/?server=${GAME_URL#https://}"
    echo
    echo "  Android app / desktop app players: Play Online → paste"
    echo "    ${GAME_URL#https://}"
  else
    echo "  (Couldn't create the internet link — see $LOGS/tunnel_*.log)"
  fi
else
  echo
  echo "  To play in a BROWSER (any phone, iPhone included) or from"
  echo "  anywhere in the world, install the free tunnel tool once,"
  echo "  then run this script again (browsers need an https link):"
  echo "    brew install cloudflared"
fi
echo
echo "  The first person to join is the table leader (picks"
echo "  settings and presses Start). Empty seats are CPUs."
echo "  Keep this window open while you play — Ctrl+C to close."
echo "════════════════════════════════════════════════════════════"
wait
