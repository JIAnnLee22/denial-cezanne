#!/usr/bin/env python3
"""Read/write the phone's USB ACM serial console (/dev/ttyACM0)."""
import os
import select
import sys
import termios
import time

DEV = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else "/dev/ttyACM0"
ARGS = sys.argv[2:] if len(sys.argv) > 1 and not sys.argv[1].startswith("-") else sys.argv[1:]
CMD = " ".join(ARGS) if ARGS else "id; uptime"

fd = os.open(DEV, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
attrs = termios.tcgetattr(fd)
attrs[0] = 0
attrs[1] = 0
attrs[2] |= termios.CLOCAL | termios.CREAD
attrs[3] = 0
attrs[4] = termios.B115200
attrs[5] = termios.B115200
termios.tcsetattr(fd, termios.TCSANOW, attrs)


def drain(seconds):
    out = b""
    end = time.time() + seconds
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if not r:
            continue
        try:
            data = os.read(fd, 65536)
        except BlockingIOError:
            continue
        if data:
            out += data
    return out


initial = drain(1.0)
print("=== INITIAL SERIAL BUFFER ===")
print(initial.decode("utf-8", "replace")[-4000:])
# Interrupt any currently stuck foreground command first.
os.write(fd, b"\x03")
time.sleep(0.3)
_ = drain(0.3)
marker = f"__SER_{int(time.time())}__"
script = f"echo {marker}_BEGIN; {CMD}; echo {marker}_END\n"
os.write(fd, script.encode())
buf = b""
end = time.time() + 20
while time.time() < end:
    r, _, _ = select.select([fd], [], [], 0.2)
    if r:
        try:
            data = os.read(fd, 65536)
        except BlockingIOError:
            continue
        if data:
            buf += data
            if f"{marker}_END".encode() in buf:
                break
print("=== COMMAND OUTPUT ===")
txt = buf.decode("utf-8", "replace")
print(txt[-12000:])
os.close(fd)
