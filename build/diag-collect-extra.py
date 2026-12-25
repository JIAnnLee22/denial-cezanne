#!/usr/bin/env python3
"""Send a second read-only command batch to the diagnostic serial shell."""
import glob
import os
import select
import sys
import termios
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
CMDS = [
    "echo __EXTRA_BEGIN__",
    "cat /proc/cmdline",
    "for f in /sys/class/drm/*; do echo DRM:$f; done",
    "for f in /sys/class/power_supply/*; do echo PS:$f; done",
    "for f in /sys/fs/pstore/*; do echo PSTORE:$f; done",
    "cat /sys/class/udc/11201000.usb/state; echo UDC_STATE_END",
    "cat /sys/kernel/debug/devices_deferred 2>/dev/null; echo DEFERRED_END",
    "echo __EXTRA_END__",
]

dev = glob.glob("/dev/ttyACM*")[0]
fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
a = termios.tcgetattr(fd)
a[0] = a[1] = a[3] = 0
a[2] |= termios.CLOCAL | termios.CREAD
a[4] = a[5] = termios.B115200
termios.tcsetattr(fd, termios.TCSANOW, a)


def drain(sec):
    out = b""
    end = time.time() + sec
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if not r:
            continue
        try:
            d = os.read(fd, 65536)
        except BlockingIOError:
            continue
        if d:
            out += d
    return out


drain(0.5)
os.write(fd, ("\n".join(CMDS) + "\n").encode())
buf = b""
end = time.time() + 20
while time.time() < end:
    r, _, _ = select.select([fd], [], [], 0.2)
    if not r:
        continue
    try:
        d = os.read(fd, 65536)
    except BlockingIOError:
        continue
    if d:
        buf += d
        if b"\n__EXTRA_END__" in buf:
            buf += drain(0.3)
            break
txt = buf.decode("utf-8", "replace")
p = W + "/logs/a2-serial-extra-" + time.strftime("%Y%m%dT%H%M%S") + ".txt"
open(p, "w").write(txt)
print(txt)
print("saved", p)
os.close(fd)
