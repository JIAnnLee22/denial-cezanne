#!/usr/bin/env python3
"""Fallback host helper for the diagnostic initramfs USB ACM serial shell.

Opens /dev/ttyACM* (CDС ACM gadget from the phone), runs a read-only
diagnostic command list, saves output under logs/a2-serial-*.txt.
Usage: diag-serial.py [device] [--wait SECONDS] [--no-cmds]
"""
import glob
import os
import select
import sys
import termios
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
CMDS = [
    "echo __DIAG_BEGIN__",
    "id",
    "uname -a",
    "cat /proc/version",
    "cat /proc/device-tree/model; echo",
    "cat /tmp/dropbearkey.log 2>/dev/null; echo DROPBEARKEY_LOG_END",
    "ps 2>/dev/null || true",
    "dmesg",
    "echo __DIAG_END__",
]


def find_dev():
    cands = glob.glob("/dev/ttyACM*")
    if not cands:
        raise SystemExit("no /dev/ttyACM* device found")
    return cands[0]


def main():
    args = sys.argv[1:]
    wait = 60
    send_cmds = True
    dev = None
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--wait":
            wait = int(args[i + 1]); i += 2; continue
        if a == "--no-cmds":
            send_cmds = False; i += 1; continue
        dev = a; i += 1
    if dev is None:
        dev = find_dev()
    fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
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

    pre = drain(1.5)  # flush leftovers / pending output

    if not send_cmds:
        buf = pre + drain(wait)
    else:
        script = "\n".join(CMDS) + "\n"
        os.write(fd, script.encode())
        buf = b""
        end = time.time() + max(20, wait)
        while time.time() < end:
            r, _, _ = select.select([fd], [], [], 0.2)
            if not r:
                continue
            try:
                data = os.read(fd, 65536)
            except BlockingIOError:
                continue
            if not data:
                continue
            buf += data
            if b"\n__DIAG_END__" in buf:
                buf += drain(0.3)
                break

    txt = pre.decode("utf-8", "replace") + "\n---DUMP---\n" + buf.decode("utf-8", "replace")
    os.makedirs(W + "/logs", exist_ok=True)
    p = W + "/logs/a2-serial-" + time.strftime("%Y%m%dT%H%M%S") + ".txt"
    open(p, "w").write(txt)
    print(txt)
    print("saved", p)
    os.close(fd)


if __name__ == "__main__":
    main()
