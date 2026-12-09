#!/usr/bin/env bash
# Levish — reload.sh : restart only the Quickshell UI (backend keeps running)
set -euo pipefail

LEVISH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QS_DIR="$LEVISH_DIR/quickshell"
BACKEND="$LEVISH_DIR/backend/main.py"

mkdir -p /tmp/levish
if ! [ -f /tmp/levish/levish.pid ] || ! kill -0 "$(cat /tmp/levish/levish.pid 2>/dev/null)" 2>/dev/null; then
    echo "[levish] Backend not running — starting backend…"
    setsid -f python3 "$BACKEND" </dev/null > /tmp/levish-backend.log 2>&1
    sleep 0.3
fi

echo "[levish] Reloading Quickshell…"
qs kill -p "$QS_DIR" 2>/dev/null || true
sleep 0.5
qs -p "$QS_DIR" -d > /tmp/levish-quickshell.log 2>&1
echo "[levish] Done."
