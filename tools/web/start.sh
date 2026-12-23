#!/bin/sh
# Stop both services on shutdown or if either exits. Fly restarts the Machine on failure.
set -eu
rooms &
relay=$!
caddy run --config /etc/caddy/Caddyfile &
site=$!
trap 'kill "$relay" "$site" 2>/dev/null || true; wait' EXIT
trap 'exit 0' INT TERM
wait -n || true
exit 1
