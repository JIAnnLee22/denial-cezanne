#!/usr/bin/env bash
# Start the serial capture daemon in the background (idempotent enough for testing).
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
PIDFILE="$W/logs/a3-serial-capture.pid"
if [ -f "$PIDFILE" ]; then
  old=$(cat "$PIDFILE" 2>/dev/null || true)
  if [ -n "${old:-}" ] && kill -0 "$old" 2>/dev/null; then
    echo "serial capture already running pid=$old"
    exit 0
  fi
fi
nohup python3 "$W/build/a3-serial-capture.py" >/dev/null 2>&1 </dev/null &
echo $! > "$PIDFILE"
echo "started serial capture pid=$(cat "$PIDFILE") log=$W/logs/a3-serial-live.log"
