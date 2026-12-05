# ═══════════════════════════════════════════════════════════════
#  Marriage — permanent online game server
#  Runs the game headless as a dedicated WebSocket server behind a small
#  front door (server/front.py) that serves a landing page to browsers
#  and passes game connections through. The host passes the port in $PORT.
# ═══════════════════════════════════════════════════════════════
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.6.2
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates wget unzip libfontconfig1 python3 \
 && wget -q "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip" -O /tmp/godot.zip \
 && unzip -q /tmp/godot.zip -d /tmp/godot \
 && mv /tmp/godot/Godot_v${GODOT_VERSION}-stable_linux.x86_64 /usr/local/bin/godot \
 && chmod +x /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip \
 && apt-get purge -y wget unzip && apt-get autoremove -y && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY . /app

# Import the project once at build time so the server starts quickly
RUN godot --headless --path /app --import || true

ENV PORT=10000
EXPOSE 10000
CMD ["/app/server/start.sh"]
