#!/usr/bin/env python3
"""Serve the web build of Marriage (used by host_online.sh).

Usage: serve_web.py [port] [folder]
Listens on every network interface so phones on the same Wi-Fi can open it.
"""
import http.server
import functools
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8060
FOLDER = sys.argv[2] if len(sys.argv) > 2 else "build/web"


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "application/javascript",
    }

    def end_headers(self):
        # Always serve the latest build (no stale cache after you re-export)
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, fmt, *args):
        sys.stderr.write("[web] " + (fmt % args) + "\n")


handler = functools.partial(Handler, directory=FOLDER)
with http.server.ThreadingHTTPServer(("0.0.0.0", PORT), handler) as httpd:
    print(f"[web] Serving {FOLDER} on port {PORT}", flush=True)
    httpd.serve_forever()
