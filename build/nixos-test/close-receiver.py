#!/usr/bin/env python3
"""Close the phone's single-shot BusyBox nc listener on 44322 via the TCP
control shell on 44323, so the rootfs tar receives EOF and extraction finishes."""
import socket
import time


def ctl(cmd):
    s = socket.create_connection(("172.16.42.1", 44323), timeout=5)
    s.settimeout(2)
    s.sendall((cmd + "\n").encode())
    out = b""
    end = time.time() + 2
    while time.time() < end:
        try:
            d = s.recv(8192)
            if not d:
                break
            out += d
            if b"__END__" in out:
                break
        except socket.timeout:
            pass
    s.close()
    return out.decode("utf-8", "replace")


def main():
    txt = ctl('ps | grep "nc -l -p 44322" | grep -v grep; echo __END__')
    pids = []
    for line in txt.splitlines():
        parts = line.split()
        if parts and parts[0].isdigit() and "busybox nc -l -p 44322" in line:
            pids.append(parts[0])
    if pids:
        print("closing receiver nc:", " ".join(pids))
        ctl("kill " + " ".join(pids) + "; echo __END__")
    else:
        print("no 44322 nc listener found (already closed?)")


if __name__ == "__main__":
    main()
