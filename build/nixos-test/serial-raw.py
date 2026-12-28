#!/usr/bin/env python3
"""Send bytes/commands to /dev/ttyACM0 and read response without failing on EAGAIN."""
import os, select, sys, termios, time

dev = '/dev/ttyACM0'
fd = os.open(dev, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
attrs = termios.tcgetattr(fd)
attrs[0] = 0; attrs[1] = 0; attrs[2] |= termios.CLOCAL | termios.CREAD; attrs[3] = 0
attrs[4] = termios.B115200; attrs[5] = termios.B115200
termios.tcsetattr(fd, termios.TCSANOW, attrs)
# try to resume stopped input/output queues
for action in (termios.TCION, termios.TCOON):
    try: termios.tcflow(fd, action)
    except Exception as e: print('tcflow', action, e)
# drain what is available
def drain(t):
    out = b''
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.1)
        if not r: continue
        try:
            d = os.read(fd, 65536)
        except BlockingIOError:
            continue
        if d: out += d
    return out
pre = drain(0.5)
print('PRE', repr(pre[-1000:]))
cmd = sys.argv[1] if len(sys.argv) > 1 else '\n'
payload = (cmd + '\n').encode()
sent = 0
end = time.time() + 3
while sent < len(payload) and time.time() < end:
    _, w, _ = select.select([], [fd], [], 0.2)
    if not w: continue
    try:
        n = os.write(fd, payload[sent:])
        print('wrote', n)
        sent += n
    except BlockingIOError:
        time.sleep(0.1)
if sent < len(payload):
    print('SEND_FAILED', sent, len(payload))
out = drain(3)
print('OUT', out.decode('utf-8', 'replace')[-4000:])
os.close(fd)
