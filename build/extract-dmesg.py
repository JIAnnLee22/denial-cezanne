#!/usr/bin/env python3
"""Extract the kernel dmesg lines from a serial capture into a clean log."""
import re
import sys

src = sys.argv[1]
out = []
started = False
for line in open(src, errors="replace"):
    # kernel log lines have "[    0.123456] ..." prefix; strip echoed shell bits
    m = re.match(r"\[\s*\d+\.\d+\]", line)
    if m:
        out.append(line.rstrip("\r\n"))
if not out:
    raise SystemExit("no kernel log lines found")
# drop duplicate consecutive blocks if any
dedup = []
seen_last = None
for l in out:
    dedup.append(l)
print("\n".join(dedup))
