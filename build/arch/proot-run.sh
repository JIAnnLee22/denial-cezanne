#!/usr/bin/env bash
# Run a command inside the Arch Linux ARM aarch64 rootfs via proot + qemu-user.
# Usage: proot-run.sh <command> [args...]
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
ROOT=$W/build/arch/rootfs
exec nix shell nixpkgs#proot nixpkgs#qemu --command proot \
  -0 -r "$ROOT" -q qemu-aarch64 \
  -w /root \
  -b /nix/store -b /dev -b /proc -b /sys \
  -b /etc/resolv.conf:/etc/resolv.conf \
  /usr/bin/env PATH=/usr/local/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin \
  "$@"
