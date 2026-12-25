#!/usr/bin/env python3
"""After repairing /newroot via the initramfs TCP shell, stop the stuck tar
receiver and let PID1 switch_root into the Arch rootfs."""
import socket
import sys
import time

HOST, PORT = "172.16.42.1", 44323
CMD = r'''
for p in /proc/[0-9]*; do
  [ -d "$p" ] || continue
  pid=${p#/proc/}
  [ "$pid" = "1" ] && continue
  cmd=$(busybox tr '\0' ' ' < "$p/cmdline" 2>/dev/null)
  case "$cmd" in
    *"busybox nc -l -p 44322"*|*"busybox tar -xf - -C /newroot"*|*"/bin/sh /init"*) kill -9 "$pid" 2>/dev/null ;;
  esac
done
touch /run/rootfs.valid
echo TRIGGERED
'''


def main():
    for attempt in range(20):
        try:
            s = socket.create_connection((HOST, PORT), 3)
        except OSError as exc:
            print(f"waiting initramfs shell ({attempt+1}): {exc}", flush=True)
            time.sleep(1)
            continue
        s.settimeout(1.0)
        s.sendall(CMD.encode())
        buf = b""
        end = time.time() + 8
        while time.time() < end:
            try:
                d = s.recv(4096)
                if not d:
                    break
                buf += d
                if b"TRIGGERED" in buf:
                    break
            except socket.timeout:
                continue
        try:
            s.close()
        except OSError:
            pass
        print(buf.decode("utf-8", "replace").strip()[-200:])
        print("switch_root triggered")
        return 0
    print("ERROR: initramfs shell not reachable", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
