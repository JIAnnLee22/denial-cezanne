#!/usr/bin/env python3
"""Reboot the diagnostic initramfs back to MIUI via the serial shell."""
import glob
import os
import time

dev = glob.glob("/dev/ttyACM*")[0]
fd = os.open(dev, os.O_RDWR | os.O_NOCTTY)
time.sleep(0.5)
os.write(fd, b"\necho b > /proc/sysrq-trigger\n")
time.sleep(2)
os.close(fd)
print("reboot sent")
