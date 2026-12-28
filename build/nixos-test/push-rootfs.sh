#!/usr/bin/env bash
# Push the NixOS test rootfs over USB RNDIS and close the single-shot receiver
# so the phone switches root to NixOS.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
cd "$W"
bash build/a3-host-connect.sh
python3 build/a3-push-rootfs.py --wait 90 --port 44322 \
  --archive artifacts/nixos-rootfs-cezanne.tar.zst
sleep 2
python3 build/nixos-test/close-receiver.py || true
echo "rootfs pushed; waiting for NixOS stage 2 and sshd..."
for i in $(seq 1 90); do
  if python3 - <<'PY'
import socket, sys
try:
    s = socket.create_connection(("172.16.42.1", 22), timeout=1)
    s.close()
    sys.exit(0)
except OSError:
    sys.exit(1)
PY
  then
    echo "sshd is listening on 172.16.42.1:22"
    exit 0
  fi
  sleep 2
done
echo "sshd not reachable yet; check serial / screen (ttyACM0)" >&2
exit 1
