#!/usr/bin/env python3
"""Run a command in the initramfs TCP shell (172.16.42.1:44323)."""
import socket
import sys
import time

CMD = " ".join(sys.argv[1:]) if len(sys.argv) > 1 else "id"

s = socket.create_connection(("172.16.42.1", 44323), 5)
s.settimeout(1.0)
# Drain prompt/banner briefly
s.sendall((f"echo __BEGIN__; {CMD}; echo __END__\n").encode())
buf = b""
end = time.time() + 30
while time.time() < end:
    try:
        d = s.recv(65536)
        if not d:
            break
        buf += d
        if b"__END__" in buf:
            break
    except socket.timeout:
        if b"__END__" in buf:
            break
        continue
try:
    s.close()
except OSError:
    pass
txt = buf.decode("utf-8", "replace")
if "__BEGIN__" in txt:
    txt = txt.split("__BEGIN__", 1)[1]
if "__END__" in txt:
    txt = txt.rsplit("__END__", 1)[0]
print(txt.strip())
