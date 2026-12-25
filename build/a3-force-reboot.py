#!/usr/bin/env python3
"""Force reboot the phone from either the Arch rootfs (SSH) or initramfs shell."""
import socket
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
REMOTE = "python3 -c \"open('/proc/sys/kernel/sysrq','w').write('1'); open('/proc/sysrq-trigger','w').write('b')\""


def try_ssh():
    try:
        r = subprocess.run(["bash", SSH, REMOTE], input="", text=True, capture_output=True, timeout=10)
        return r.returncode == 0
    except subprocess.TimeoutExpired:
        return True  # reboot usually drops the SSH connection
    except Exception:
        return False


def try_initramfs_shell():
    try:
        s = socket.create_connection(("172.16.42.1", 44323), 3)
        s.settimeout(2)
        s.sendall(b"echo 1 > /proc/sys/kernel/sysrq; echo b > /proc/sysrq-trigger\n")
        time.sleep(0.5)
        s.close()
        return True
    except OSError:
        return False


def main():
    if try_ssh():
        print("sysrq reboot sent via Arch SSH")
        return 0
    if try_initramfs_shell():
        print("sysrq reboot sent via initramfs shell")
        return 0
    print("ERROR: neither Arch SSH nor initramfs shell reachable", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
