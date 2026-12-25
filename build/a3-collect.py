#!/usr/bin/env python3
"""Collect A3 on-device diagnostics over the link-local SSH connection."""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"

COMMANDS = [
    ("uname", "uname -a"),
    ("failed_units", "systemctl --failed --no-pager -l"),
    ("denial_status", "systemctl status denial.service --no-pager -l -n 80"),
    ("denial_journal", "journalctl -u denial.service -b --no-pager -o short-precise -n 400"),
    ("deniald_journal", "journalctl -t deniald -b --no-pager -o short-precise -n 300"),
    ("boot_errors", "journalctl -b -p err --no-pager -n 200"),
    ("dmesg_tail", "dmesg | tail -120"),
    ("drm_sysfs", "for c in /sys/class/drm/card*-*/status; do echo \"$c: $(cat $c)\"; done; for m in /sys/class/drm/card*-*/modes; do echo \"$m:\"; head -4 \"$m\"; done; ls -l /dev/dri"),
    ("denial_session_check_root", "DENIAL_DRM_DEVICE=/dev/dri/card0 DENIAL_RENDER_DEVICE=/dev/dri/renderD128 DENIAL_DISPLAY_WAIT=2 /usr/bin/denial-session --check 2>&1"),
    ("denial_session_check_alarm", "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DENIAL_DRM_DEVICE=/dev/dri/card0 DENIAL_RENDER_DEVICE=/dev/dri/renderD128 DENIAL_DISPLAY_WAIT=2 /usr/bin/denial-session --check 2>&1"),
    ("vulkaninfo_summary", "vulkaninfo --summary 2>&1"),
    ("eglinfo_gbm", "EGL_PLATFORM=gbm eglinfo 2>&1 | head -120"),
    ("processes", "ps -eo pid,user,pcpu,pmem,comm,args --sort=-pcpu | head -30"),
    ("user_manager", "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user is-system-running 2>&1; runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user list-units --no-pager --plain 2>&1 | head -50"),
    ("pipewire", "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user status wireplumber.service --no-pager -l -n 20 2>&1"),
]


def main():
    ts = time.strftime("%Y%m%dT%H%M%S")
    out_path = f"{W}/logs/a3-collect-{ts}.txt"
    chunks = []
    for name, cmd in COMMANDS:
        print(f"== collecting {name} ...", flush=True)
        try:
            r = subprocess.run(["bash", SSH, cmd], capture_output=True, text=True, timeout=45)
            txt = r.stdout + r.stderr
        except subprocess.TimeoutExpired as exc:
            txt = f"TIMEOUT: {exc}"
        chunks.append(f"\n===== {name} =====\n$ {cmd}\n{txt}\n")
    data = "".join(chunks)
    with open(out_path, "w") as f:
        f.write(data)
    print("saved", out_path)
    # print compact highlights
    for block in chunks:
        head = block.splitlines()[0] if block.splitlines() else ""
        print(head)


if __name__ == "__main__":
    sys.exit(main())
