#!/usr/bin/env bash
# SSH into the Arch rootfs test boot over USB RNDIS IPv6 link-local.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
IFACE=$(python3 "$W/build/a3-push-rootfs.py" --wait "${A3_IFACE_WAIT:-30}" --print-iface 2>/dev/null | tail -1)
if [ -z "${IFACE:-}" ]; then
  echo "a3-ssh: no USB RNDIS host interface" >&2
  exit 1
fi
TARGET="$(
  python3 - "$IFACE" <<'PY'
import subprocess,sys
iface=sys.argv[1]
r=subprocess.run(['ip','-4','-o','addr','show','dev',iface],capture_output=True,text=True)
if '172.16.42.2' in r.stdout:
    print('172.16.42.1')
else:
    print(f'fe80::1%{iface}')
PY
)"
exec ssh -i "$W/build/diag/ssh/id_ed25519" \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout="${A3_SSH_TIMEOUT:-5}" -o LogLevel=ERROR \
  -o BatchMode=yes "root@$TARGET" "$@"
