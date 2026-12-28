#!/usr/bin/env python3
"""Bring the NixOS test Denial session to the visible unlocked state via SSH."""
import json
import subprocess
import sys
import time
import glob

W = "/home/jiannlee22/Project/linux/denial-cezanne"
KEY = W + "/build/diag/ssh/id_ed25519"
SSH_BASE = [
    "ssh", "-i", KEY,
    "-o", "StrictHostKeyChecking=no",
    "-o", "UserKnownHostsFile=/dev/null",
    "-o", "ConnectTimeout=5",
    "-o", "BatchMode=yes",
    "root@172.16.42.1",
]
E = "runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1 PATH=/run/current-system/sw/bin"
CTL = "/run/current-system/sw/bin/denialctl"


def py_path():
    cands = sorted(glob.glob(W + "/build/nixos-test/rootfs/nix/store/*-python3-3.14*/bin/python3"))
    if cands:
        return "/nix/store/" + cands[-1].split("/nix/store/")[-1]
    raise RuntimeError("python3 store path not found in rootfs")


def ssh(cmd, inp=None, timeout=20):
    return subprocess.run(SSH_BASE + [cmd], input=inp, text=True, capture_output=True, timeout=timeout)


def status():
    r = ssh(E + " " + CTL + " --json status", timeout=15)
    txt = r.stdout.strip()
    i, j = txt.find("{"), txt.rfind("}")
    if i < 0 or j < 0:
        return None
    try:
        return json.loads(txt[i:j + 1])
    except Exception:
        return None


WAKE_REMOTE = r'''
import os, fcntl, struct, time
UI_SET_EVBIT=0x40045564
UI_SET_KEYBIT=0x40045565
UI_DEV_SETUP=0x405c5503
UI_DEV_CREATE=0x5501
def ev(fd,typ,code,val):
    os.write(fd, struct.pack('<qqHHi',0,0,typ,code,val))
fd=os.open('/dev/uinput', os.O_WRONLY|os.O_NONBLOCK)
fcntl.ioctl(fd, UI_SET_EVBIT, 1)
fcntl.ioctl(fd, UI_SET_KEYBIT, 116)
setup=struct.pack('<4H80sI', 3, 0x1234, 0x5678, 1, b'cezanne-wake', 0)
fcntl.ioctl(fd, UI_DEV_SETUP, setup)
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(0.8)
ev(fd,1,116,1); ev(fd,0,0,0); time.sleep(0.08)
ev(fd,1,116,0); ev(fd,0,0,0); time.sleep(1.2)
os.close(fd)
print('KEY_POWER sent')
'''


def wake():
    r = ssh(py_path() + " -", inp=WAKE_REMOTE, timeout=25)
    print(r.stdout.strip(), r.stderr.strip())


def type_password(text):
    keymap = {
        'a': 30, 'b': 48, 'c': 46, 'd': 32, 'e': 18, 'f': 33, 'g': 34, 'h': 35,
        'i': 23, 'j': 36, 'k': 37, 'l': 38, 'm': 50, 'n': 49, 'o': 24, 'p': 25,
        'q': 16, 'r': 19, 's': 31, 't': 20, 'u': 22, 'v': 47, 'w': 17, 'x': 45,
        'y': 21, 'z': 44, '0': 11, '1': 2, '2': 3, '3': 4, '4': 5, '5': 6,
        '6': 7, '7': 8, '8': 9, '9': 10, ' ': 57, '\n': 28,
    }
    keys = [keymap[c] for c in text if c in keymap] + [28]
    # Clear any stale password characters and make sure the field is ready.
    keys = [14] * 32 + keys
    remote = r'''
import os, fcntl, struct, time
keys = %r
UI_SET_EVBIT=0x40045564
UI_SET_KEYBIT=0x40045565
UI_DEV_SETUP=0x405c5503
UI_DEV_CREATE=0x5501
def ev(fd,typ,code,val):
    os.write(fd, struct.pack('<qqHHi',0,0,typ,code,val))
def key(fd,code):
    ev(fd,1,code,1); ev(fd,0,0,0); time.sleep(0.08)
    ev(fd,1,code,0); ev(fd,0,0,0); time.sleep(0.12)
fd=os.open('/dev/uinput', os.O_WRONLY|os.O_NONBLOCK)
fcntl.ioctl(fd, UI_SET_EVBIT, 1)
for k in range(1, 256):
    try: fcntl.ioctl(fd, UI_SET_KEYBIT, k)
    except OSError: pass
setup=struct.pack('<4H80sI', 3, 0x1234, 0x5678, 1, b'cezanne-type', 0)
fcntl.ioctl(fd, UI_DEV_SETUP, setup)
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(1.0)
for code in keys:
    key(fd, code)
time.sleep(1.0)
os.close(fd)
print('typed', len(keys), 'keys')
''' % (keys,)
    r = ssh(py_path() + " -", inp=remote, timeout=25)
    print(r.stdout.strip(), r.stderr.strip())


def main():
    password = sys.argv[1] if len(sys.argv) > 1 else "alarm"
    st = None
    for _ in range(15):
        st = status()
        if st:
            break
        time.sleep(2)
    if not st:
        print("WARN: denialctl status not reachable; leaving screen untouched")
    else:
        for attempt in range(4):
            out = st.get("outputs", {}).get("outputs", [])
            o = out[0] if out else {}
            powered = bool(o.get("powered"))
            locked = bool(st.get("ui", {}).get("session_activity", {}).get("locked"))
            print(f"attempt={attempt+1} powered={powered} locked={locked}", flush=True)
            if powered and not locked:
                print("Denial visible and unlocked")
                return 0
            if not powered:
                wake()
                time.sleep(2)
            elif locked:
                type_password(password)
                time.sleep(2)
            st = status() or st
    # Even if status is busy, only wake when the display is actually off.
    st = status() or st
    o = (st or {}).get("outputs", {}).get("outputs", [])
    if o and not o[0].get("powered"):
        wake()
    print("wake sent; password for alarm is 'alarm'")
    return 0


if __name__ == "__main__":
    sys.exit(main())
