#!/usr/bin/env python3
"""Type text + Enter into the running Denial lock screen via /dev/uinput."""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
TEXT = sys.argv[1] if len(sys.argv) > 1 else "alarm"

KEYMAP = {
    'a': 30, 'b': 48, 'c': 46, 'd': 32, 'e': 18, 'f': 33, 'g': 34, 'h': 35,
    'i': 23, 'j': 36, 'k': 37, 'l': 38, 'm': 50, 'n': 49, 'o': 24, 'p': 25,
    'q': 16, 'r': 19, 's': 31, 't': 20, 'u': 22, 'v': 47, 'w': 17, 'x': 45,
    'y': 21, 'z': 44, '0': 11, '1': 2, '2': 3, '3': 4, '4': 5, '5': 6,
    '6': 7, '7': 8, '8': 9, '9': 10, ' ': 57, '\n': 28,
}

keys = [KEYMAP[c] for c in TEXT if c in KEYMAP] + [28]

REMOTE = r'''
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


def main():
    r = subprocess.run(["bash", SSH, "python3 -"], input=REMOTE, text=True, capture_output=True, timeout=30)
    print("rc", r.returncode, r.stdout.strip(), r.stderr.strip())
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
