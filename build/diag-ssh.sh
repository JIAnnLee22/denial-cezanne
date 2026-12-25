#!/usr/bin/env bash
# SSH into the diagnostic initramfs (phone 172.16.42.1, host 172.16.42.2).
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
exec ssh \
  -i "$W/build/diag/ssh/id_ed25519" \
  -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR \
  -o ConnectTimeout=5 \
  root@172.16.42.1 "$@"
