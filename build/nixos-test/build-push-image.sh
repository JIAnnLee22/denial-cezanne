#!/usr/bin/env bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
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
  export BOOTARGS_EXTRA=\"systemd.log_target=kmsg systemd.log_level=info\"
  bash '$W/src/cezanne-linux-port/linux/boot/mkboot-mainline.sh' \
    '$W/build/diag/nixos-push' '$W/artifacts/recovery-nixos-push.img'
" 2>&1 | tee "$W/logs/nixos-push-image-build.log"
