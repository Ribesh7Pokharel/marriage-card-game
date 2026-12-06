#!/usr/bin/env python3
"""Front door for the Marriage server (standard library only).

Listens on the public port ($PORT) and:
  • passes WebSocket connections (the game) straight through to the
    Godot server on an internal port, byte for byte;
  • answers normal browser visits with a friendly landing page;
  • answers /health with "ok" (for the host's health checks);
  • answers /stats with how many people are playing (JSON, for the
    "players online" line on the game's Play Online screen).

Usage: front.py <public_port> <godot_port>
"""
import asyncio
import json
import os
import sys
import time

PUBLIC_PORT = int(sys.argv[1]) if len(sys.argv) > 1 else int(os.environ.get("PORT", "10000"))
GODOT_PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 7778
HERE = os.path.dirname(os.path.abspath(__file__))
PLAY_URL = os.environ.get("PLAY_URL", "https://duplicate-6919.itch.io/marriage-card-game")
# The Godot server writes its numbers here every few seconds (see ServerMain.gd)
STATS_FILE = os.environ.get("STATS_FILE", "/tmp/marriage_stats.json")
ws_open = 0   # Game connections passing through right now (fallback count)

with open(os.path.join(HERE, "landing.html"), encoding="utf-8") as f:
    LANDING = f.read().replace("{{PLAY_URL}}", PLAY_URL).encode("utf-8")


def stats() -> bytes:
    data = None
    try:
        if time.time() - os.path.getmtime(STATS_FILE) < 30:
            with open(STATS_FILE, encoding="utf-8") as f:
                data = json.load(f)
    except (OSError, ValueError):
        pass
    if not isinstance(data, dict):
        data = {"players": ws_open, "open_waiting": 0}
    return json.dumps(data).encode()


def http_response(status: str, body: bytes, ctype: str = "text/html; charset=utf-8", head_only=False,
                  extra: str = "") -> bytes:
    headers = (
        f"HTTP/1.1 {status}\r\n"
        f"Content-Type: {ctype}\r\n"
        f"{extra}"
        f"Content-Length: {len(body)}\r\n"
        "Cache-Control: no-cache\r\n"
        "Connection: close\r\n\r\n"
    ).encode()
    return headers if head_only else headers + body


async def pipe(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
    try:
        while True:
            data = await reader.read(65536)
            if not data:
                break
            writer.write(data)
            await writer.drain()
    except (ConnectionError, asyncio.CancelledError):
        pass
    finally:
        try:
            writer.close()
        except Exception:
            pass


async def handle(client_r: asyncio.StreamReader, client_w: asyncio.StreamWriter) -> None:
    global ws_open
    try:
        head = await asyncio.wait_for(client_r.readuntil(b"\r\n\r\n"), timeout=20)
    except Exception:
        client_w.close()
        return

    text = head.decode("latin-1")
    first = text.split("\r\n", 1)[0].split(" ")
    method = first[0] if first else "GET"
    path = first[1] if len(first) > 1 else "/"
    is_ws = any(
        line.lower().startswith("upgrade:") and "websocket" in line.lower()
        for line in text.split("\r\n")
    )

    if is_ws:
        # The game: hand the whole connection to Godot unchanged
        try:
            godot_r, godot_w = await asyncio.open_connection("127.0.0.1", GODOT_PORT)
        except OSError:
            client_w.write(http_response("503 Service Unavailable", b"Game server is starting, try again shortly.", "text/plain"))
            await client_w.drain()
            client_w.close()
            return
        ws_open += 1
        try:
            godot_w.write(head)
            await godot_w.drain()
            await asyncio.gather(pipe(client_r, godot_w), pipe(godot_r, client_w))
        finally:
            ws_open -= 1
        return

    head_only = method == "HEAD"
    if path.startswith("/stats"):
        # Read by the game from other sites (e.g. itch.io), so allow any origin
        reply = http_response("200 OK", stats(), "application/json", head_only,
                              "Access-Control-Allow-Origin: *\r\n")
    elif path.startswith("/health"):
        reply = http_response("200 OK", b"ok", "text/plain", head_only)
    elif path in ("/", "/index.html") or path.startswith("/?"):
        reply = http_response("200 OK", LANDING, head_only=head_only)
    elif path == "/favicon.ico":
        reply = http_response("204 No Content", b"", "image/x-icon", head_only)
    else:
        reply = http_response("302 Found", b"", "text/plain", head_only).replace(
            b"\r\n\r\n", b"\r\nLocation: /\r\n\r\n", 1)
    client_w.write(reply)
    try:
        await client_w.drain()
    finally:
        client_w.close()


async def main() -> None:
    # host=None listens on every interface, IPv4 and IPv6
    server = await asyncio.start_server(handle, host=None, port=PUBLIC_PORT)
    print(f"[front] Landing page + game proxy on :{PUBLIC_PORT} → Godot :{GODOT_PORT}", flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
