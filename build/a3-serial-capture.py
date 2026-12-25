#!/usr/bin/env python3
"""Continuously capture /dev/ttyACM* (reopen on disconnect) to logs/a3-serial-live.log."""
import glob
import os
import select
import termios
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
LOG = W + "/logs/a3-serial-live.log"


def open_dev():
    cands = sorted(glob.glob("/dev/ttyACM*"))
    for p in cands:
        try:
            fd = os.open(p, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
            attrs = termios.tcgetattr(fd)
            attrs[0] = 0
            attrs[1] = 0
            attrs[2] |= termios.CLOCAL | termios.CREAD
            attrs[3] = 0
            attrs[4] = termios.B115200
            attrs[5] = termios.B115200
            termios.tcsetattr(fd, termios.TCSANOW, attrs)
            st = os.stat(p)
            return fd, p, (st.st_dev, st.st_ino, st.st_rdev)
        except OSError:
            continue
    return None, None, None


def main():
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    with open(LOG, "a", buffering=1) as out:
        out.write(f"\n===== capture start {time.strftime('%FT%TZ', time.gmtime())} =====\n")
        fd, dev, dev_id = None, None, None
        last_err_log = 0
        while True:
            if fd is None:
                fd, dev, dev_id = open_dev()
                if fd is None:
                    if time.time() - last_err_log > 10:
                        out.write(f"===== waiting for readable /dev/ttyACM* {time.strftime('%FT%TZ', time.gmtime())} =====\n")
                        last_err_log = time.time()
                    time.sleep(0.5)
                    continue
                out.write(f"\n===== opened {dev} {time.strftime('%FT%TZ', time.gmtime())} =====\n")
            # Reopen if the device node was re-created after reboot.
            try:
                st = os.stat(dev)
                cur_id = (st.st_dev, st.st_ino, st.st_rdev)
            except OSError:
                cur_id = None
            if cur_id != dev_id:
                try:
                    os.close(fd)
                except OSError:
                    pass
                fd, dev, dev_id = None, None, None
                out.write("\n===== device changed, reopening =====\n")
                continue
            r, _, _ = select.select([fd], [], [], 0.5)
            if not r:
                continue
            try:
                data = os.read(fd, 65536)
            except BlockingIOError:
                continue
            except OSError:
                try:
                    os.close(fd)
                except OSError:
                    pass
                fd = None
                continue
            if not data:
                os.close(fd)
                fd = None
                continue
            text = data.decode("utf-8", "replace")
            out.write(text)


if __name__ == "__main__":
    main()
