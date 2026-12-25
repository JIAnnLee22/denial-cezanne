#!/usr/bin/env python3
"""Focused post-boot Denial/DRM query on the device."""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
ENV = "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus"

CMDS = [
    ("denial_status_late", "systemctl status denial.service --no-pager -l -n 40"),
    ("deniald_comm_journal", "journalctl -b _COMM=deniald --no-pager -o short-precise -n 250"),
    ("journal_tail", "journalctl -b --no-pager -n 160"),
    ("user_failed", ENV + " systemctl --user --failed --no-pager -l"),
    ("user_units", ENV + " systemctl --user list-units --state=running --no-pager --plain"),
    ("runtime_dir", "for f in /run/user/1000/*; do echo \"$f\"; done"),
    ("denialctl_help", ENV + " WAYLAND_DISPLAY=wayland-0 /usr/bin/denialctl --help 2>&1"),
    ("kms_state", "for f in /sys/class/drm/card0-DSI-1/status /sys/class/drm/card0-DSI-1/enabled /sys/class/drm/card0-DSI-1/dpms /sys/class/drm/card0-DSI-1/modes; do echo \"== $f\"; head -6 \"$f\"; done"),
    ("output_state", "head -80 /home/alarm/.local/state/denial/outputs.conf 2>&1"),
    ("drm_dmesg", "dmesg | grep -i -E 'panfrost|mediatek-drm|dsi|panel|drm' | tail -100"),
    ("logind", "loginctl list-sessions --no-pager; loginctl show-user alarm --no-pager 2>&1 | head -20"),
]


def main():
    ts = time.strftime("%Y%m%dT%H%M%S")
    out_path = f"{W}/logs/a3-query-{ts}.txt"
    parts = []
    for name, cmd in CMDS:
        print("collecting", name, flush=True)
        try:
            r = subprocess.run(["bash", SSH, cmd], capture_output=True, text=True, timeout=30)
            txt = r.stdout + r.stderr
        except subprocess.TimeoutExpired as exc:
            txt = f"TIMEOUT: {exc}"
        parts.append(f"\n===== {name} =====\n$ {cmd}\n{txt}\n")
    data = "".join(parts)
    with open(out_path, "w") as f:
        f.write(data)
    print("saved", out_path, "bytes", len(data))
    return 0


if __name__ == "__main__":
    sys.exit(main())
