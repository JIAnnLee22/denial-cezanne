#!/usr/bin/env bash
# Build the push-rootfs test image. Default output is the RAM-rootfs recovery
# image; --persistent (or PERSISTENT=1) adds the persistent-root cmdline and
# writes a separate image path unless --out/OUT_IMG is given.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
PERSISTENT=${PERSISTENT:-0}
OUT_IMG=${OUT_IMG:-}
while [ $# -gt 0 ]; do
  case "$1" in
    --persistent) PERSISTENT=1; shift ;;
    --ram) PERSISTENT=0; shift ;;
    --out) [ $# -ge 2 ] || { echo "--out requires a path" >&2; exit 2; }; OUT_IMG=$2; shift 2 ;;
    --out=*) OUT_IMG=${1#*=}; shift ;;
    -h|--help)
      echo "usage: $0 [--persistent|--ram] [--out PATH]"
      exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
if [ -z "$OUT_IMG" ]; then
  if [ "$PERSISTENT" = 1 ]; then
    OUT_IMG="$W/artifacts/recovery-nixos-push-persistent.img"
  else
    OUT_IMG="$W/artifacts/recovery-nixos-push.img"
  fi
fi
BOOTARGS_EXTRA="systemd.log_target=kmsg systemd.log_level=info"
if [ "$PERSISTENT" = 1 ]; then
  BOOTARGS_EXTRA="$BOOTARGS_EXTRA cezanne.rootfs=persistent"
fi
mkdir -p "$W/build/diag/nixos-push" "$W/logs"
rm -rf "$W/build/diag/nixos-push"
cp -a "$W/build/diag/rootfs-push" "$W/build/diag/nixos-push"
cp "$W/build/nixos-test/nixos-init" "$W/build/diag/nixos-push/init"
chmod +x "$W/build/diag/nixos-push/init"
mkdir -p "$W/build/diag/bootwork-nixos"
export PATH="$W/build/fakebin:/run/current-system/sw/bin:$PATH"
nix shell nixpkgs#llvm --command bash -c "
  export PATH='$W/build/fakebin:/run/current-system/sw/bin':\"\$PATH\"
  export KSRC='$W/build/makepkg/linux-cezanne/src/linux'
  export KOUT='$W/build/makepkg/linux-cezanne/src/build'
  export W='$W/build/diag/bootwork-nixos'
  export STOCK_BOOT='$W/stock/boot.img'
  export KEEP_WDT=1 VERBOSE=1
  export BOOTARGS_EXTRA=\"$BOOTARGS_EXTRA\"
  bash '$W/src/cezanne-linux-port/linux/boot/mkboot-mainline.sh' \
    '$W/build/diag/nixos-push' '$OUT_IMG'
" 2>&1 | tee "$W/logs/nixos-push-image-build.log"
