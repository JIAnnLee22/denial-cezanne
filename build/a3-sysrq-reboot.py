#!/usr/bin/env python3
"""Force kernel reboot on the test device via sysrq over SSH."""
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
REMOTE = "python3 -c \"open('/proc/sys/kernel/sysrq','w').write('1'); open('/proc/sysrq-trigger','w').write('b')\""

try:
    r = subprocess.run(["bash", SSH, REMOTE], input="", text=True, capture_output=True, timeout=10)
    print("rc", r.returncode, r.stdout, r.stderr)
except subprocess.TimeoutExpired:
    print("ssh command timed out (expected during reboot)")
sys.exit(0)
