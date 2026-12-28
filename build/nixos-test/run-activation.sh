#!/usr/bin/env bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
ROOT=$W/build/nixos-test/rootfs
TOP=$(tr -d '\n' < "$W/build/nixos-test/userns-root/toplevel.txt")
mkdir -p "$ROOT"/{dev,proc,sys,run,tmp,etc,bin,usr,sbin}
# Use the combined local-store overlay as /nix/store inside the chroot.
mount --bind /nix/store "$ROOT/nix/store"
mount --bind /proc "$ROOT/proc" || true
mount --bind /dev "$ROOT/dev" || true
set +e
chroot "$ROOT" "$TOP/activate" > /tmp/nixos-activation.log 2>&1
rc=$?
set -e
echo "activation rc=$rc"
# Remove pre-populated runtime dirs/mounts? Bind mounts vanish with namespace exit.
exit 0
