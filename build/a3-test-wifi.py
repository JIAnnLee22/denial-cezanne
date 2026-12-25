#!/usr/bin/env python3
"""Start cezanne-wifi.service in the running A3 RAM test rootfs and collect logs.

Use after `bash build/a3-run-test.sh start` succeeds. If the vendor WiFi driver
hangs/panics the kernel, the SSH connection will drop; report the last output.
"""
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"


def ssh(cmd, timeout=70):
    try:
        r = subprocess.run(["bash", SSH, cmd], capture_output=True, text=True, timeout=timeout)
        return r.returncode, r.stdout + r.stderr
    except subprocess.TimeoutExpired:
        return 124, f"TIMEOUT after {timeout}s (phone/SSH stopped responding)"


def main():
    print("== starting cezanne-wifi.service (may take up to 45s) ==", flush=True)
    rc, out = ssh("systemctl start cezanne-wifi.service 2>&1", timeout=70)
    print(out.strip()[-2500:])
    print("systemctl_start_rc=", rc, flush=True)

    for title, cmd in [
        ("service status", "systemctl status cezanne-wifi.service --no-pager -l -n 60 2>&1"),
        ("links/rfkill", "ip -br link 2>&1; echo ---; rfkill list 2>&1"),
        ("journal", "journalctl -u cezanne-wifi.service -b --no-pager -o short-precise -n 120 2>&1"),
        ("dmesg", "dmesg | tail -120 2>&1"),
    ]:
        print(f"\n== {title} ==")
        rc, out = ssh(cmd, timeout=30)
        print(out.strip()[-3500:])
    return 0 if rc == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
