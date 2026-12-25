#!/usr/bin/env python3
"""Make sure the Denial session is powered on and unlocked (password default alarm)."""
import json
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
E = "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1"
PASSWORD = sys.argv[1] if len(sys.argv) > 1 else "alarm"


def status():
    try:
        r = subprocess.run(["bash", SSH, E + " /usr/bin/denialctl --json status"], capture_output=True, text=True, timeout=15)
    except subprocess.TimeoutExpired:
        return None
    txt = r.stdout.strip()
    i = txt.find("{")
    j = txt.rfind("}")
    if i < 0 or j < 0:
        return None
    try:
        return json.loads(txt[i:j + 1])
    except Exception:
        return None


def main():
    st = None
    for _ in range(30):
        st = status()
        if st:
            break
        time.sleep(2)
    if not st:
        print("ERROR: denialctl not reachable", file=sys.stderr)
        return 1
    for attempt in range(8):
        out = st.get("outputs", {}).get("outputs", [])
        if not out:
            break
        o = out[0]
        powered = bool(o.get("powered"))
        locked = bool(st.get("ui", {}).get("session_activity", {}).get("locked"))
        print(f"attempt={attempt+1} powered={powered} locked={locked}", flush=True)
        if powered and not locked:
            print("Denial visible and unlocked")
            return 0
        if not powered:
            subprocess.run(["python3", W + "/build/a3-wake.py"], timeout=30)
            time.sleep(2)
        elif locked:
            subprocess.run(["python3", W + "/build/a3-type.py", PASSWORD], timeout=30)
            time.sleep(2)
        st = status() or st
    out = st.get("outputs", {}).get("outputs", [])
    print("state after wake attempts:", {"powered": bool(out[0].get("powered")) if out else None,
          "locked": bool(st.get("ui", {}).get("session_activity", {}).get("locked"))})
    return 0


if __name__ == "__main__":
    sys.exit(main())
