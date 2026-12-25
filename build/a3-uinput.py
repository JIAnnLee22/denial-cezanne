#!/usr/bin/env python3
"""Send wake + keyboard events to Denial via /dev/uinput on the device."""
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"

REMOTE = r'''
import os, fcntl, struct, time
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
setup=struct.pack('<4H80sI', 3, 0x1234, 0x5678, 1, b'cezanne-wake', 0)
fcntl.ioctl(fd, UI_DEV_SETUP, setup)
fcntl.ioctl(fd, UI_DEV_CREATE)
time.sleep(0.8)
key(fd, 116)  # KEY_POWER: wake / DPMS toggle
time.sleep(1.2)
# Type password candidate (alarm) + Enter to unlock if lock screen accepts it.
for code in [30, 38, 30, 19, 50]:
    key(fd, code)
key(fd, 28)
time.sleep(1.0)
os.close(fd)
print('uinput events sent')
'''


def main():
    r = subprocess.run(["bash", SSH, "python3 -"], input=REMOTE, text=True, capture_output=True, timeout=30)
    print("rc", r.returncode)
    print(r.stdout)
    print(r.stderr)
    return r.returncode


if __name__ == "__main__":
    sys.exit(main())
