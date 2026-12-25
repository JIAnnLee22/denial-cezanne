#!/usr/bin/env python3
"""Collect post-unlock Denial/UI state and rendering stats."""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
E = "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1"

CMDS = [
    ("status_json", E + " /usr/bin/denialctl --json status 2>&1"),
    ("outputs", E + " /usr/bin/denialctl outputs 2>&1"),
    ("windows", E + " /usr/bin/denialctl windows 2>&1"),
    ("ui_status", E + " /usr/bin/denialctl ui status 2>&1"),
    ("denial_service", "systemctl status denial.service --no-pager -l -n 10"),
    ("denial_log_tail", "journalctl -b _COMM=deniald --no-pager -o short-precise -n 120"),
    ("stagecraft_frames", "journalctl -b _COMM=deniald --no-pager | grep -E 'output frames|presented=|locked=|GLES|atomic TEST_ONLY|Stagecraft initialized|DMABUF|dmabuf|panfrost' | tail -50"),
    ("kms", "for f in /sys/class/drm/card0-DSI-1/status /sys/class/drm/card0-DSI-1/enabled /sys/class/drm/card0-DSI-1/dpms; do echo \"== $f\"; head -2 \"$f\"; done"),
]


def main():
    ts = time.strftime("%Y%m%dT%H%M%S")
    path = f"{W}/logs/a3-post-unlock-{ts}.txt"
    parts = []
    for name, cmd in CMDS:
        try:
            r = subprocess.run(["bash", SSH, cmd], capture_output=True, text=True, timeout=30)
            txt = r.stdout + r.stderr
        except subprocess.TimeoutExpired as exc:
            txt = f"TIMEOUT: {exc}"
        parts.append(f"\n===== {name} =====\n$ {cmd}\n{txt}\n")
    data = "".join(parts)
    open(path, "w").write(data)
    print("saved", path, "bytes", len(data))
    # print compact key lines
    for block in parts:
        lines = block.splitlines()
        print("---", lines[0])
        for line in lines[2:14]:
            print(line[:240])


if __name__ == "__main__":
    sys.exit(main())
