#!/usr/bin/env python3
"""Step-by-step WiFi bring-up diagnostic over SSH (does not call the unit).

Run while host serial capture is active:
  bash build/start-serial-capture.sh
  python3 build/a3-test-wifi-steps.py
If a step hangs the kernel/sshd, serial log logs/a3-serial-live.log keeps the
last kernel/systemd messages.
"""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"

STEPS = [
    ("start_kmsg_logger", "setsid sh -c 'exec cat /dev/kmsg > /dev/ttyGS0 2>/dev/null' >/dev/null 2>&1 < /dev/null & sleep 0.3; echo KMSG_LOGGER_STARTED"),
    ("precheck", "echo PRE; uname -a; ls -l /dev/disk/by-partlabel/nvdata 2>&1; ls -l /dev/wmtWifi 2>&1; lsmod | grep -E 'conninfra|wlan|wmt|scp|bt' 2>&1; dmesg | tail -20"),
    ("mount_nvdata", "D=$(mktemp -d); echo DIR=$D; mount -o ro /dev/disk/by-partlabel/nvdata $D 2>&1; echo mount_rc=$?; ls -l $D/APCFG/APRDEB/WIFI 2>&1; od -An -tx1 -N8 $D/APCFG/APRDEB/WIFI 2>&1; umount $D 2>&1; rmdir $D; echo MOUNT_DONE"),
    ("modprobe_conninfra", "modprobe conninfra 2>&1; echo rc=$?; lsmod | grep conninfra; sleep 1; dmesg | tail -30"),
    ("modprobe_wmt", "modprobe wmt_chrdev_wifi_connac2 2>&1; echo rc=$?; lsmod | grep -E 'wmt_chrdev|conninfra'; sleep 1; ls -l /dev/wmtWifi 2>&1; dmesg | tail -30"),
    ("modprobe_wlan", "modprobe wlan_drv_gen4m_6885 2>&1; echo rc=$?; lsmod | grep -E 'wlan|wmt|conninfra'; sleep 1; ls -l /dev/wmtWifi 2>&1; dmesg | tail -40"),
]


def ssh(cmd, timeout=20):
    try:
        r = subprocess.run(["bash", SSH, cmd], capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return 124, f"TIMEOUT after {timeout}s (SSH lost)"


def main():
    for name, cmd in STEPS:
        print(f"\n========== {name} ==========", flush=True)
        rc, out = ssh(cmd)
        print(out.strip()[-4000:])
        print(f"[{name}] rc={rc}", flush=True)
        if rc != 0 and rc != 124 and name != "mount_nvdata":
            print("stopping on step failure", flush=True)
            break
        if rc == 124:
            print("SSH lost at this step; inspect logs/a3-serial-live.log", flush=True)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
