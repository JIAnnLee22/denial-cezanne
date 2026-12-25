#!/usr/bin/env bash
# Retry SSH over RNDIS until the Arch rootfs sshd is reachable, then run args.
set -u
W=/home/jiannlee22/Project/linux/denial-cezanne
N=${A3_WAIT_ATTEMPTS:-40}
for i in $(seq 1 "$N"); do
  out=$(A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=4 bash "$W/build/a3-ssh.sh" "$@" 2>&1)
  rc=$?
  if [ "$rc" = 0 ]; then
    echo "SSH_OK attempt=$i"
    echo "$out"
    exit 0
  fi
  if [ $((i % 5)) -eq 0 ]; then
    echo "waiting attempt=$i: $(echo "$out" | head -1)"
  fi
  sleep 2
done
echo "SSH_FAILED after $N attempts: $out" >&2
exit 1
