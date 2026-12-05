#!/bin/bash
# Container entrypoint: Godot game server on an internal port, plus the
# front door (landing page + WebSocket pass-through) on the public $PORT.
PORT="${PORT:-10000}"
GODOT_PORT="${GODOT_PORT:-7778}"
godot --headless --path /app -- --server --port "$GODOT_PORT" &
python3 /app/server/front.py "$PORT" "$GODOT_PORT" &
# If either process stops, stop the container so the host restarts it
wait -n
exit $?
