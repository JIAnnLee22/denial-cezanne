#!/usr/bin/env bash
# Build a boot-slot push-rootfs test image with MIUI fallback (CHOOSER=1).
# The shim boots MIUI when the one-shot flag is armed or after three failed
# boots, so a broken NixOS image still falls back to Android.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
mkdir -p "$W/build/diag/bootwork-nixos-boot" "$W/logs"
export PATH="$W/build/fakebin:/run/current-system/sw/bin:$PATH"
nix shell nixpkgs#llvm --command bash -c "
  export PATH='$W/build/fakebin:/run/current-system/sw/bin':\"\$PATH\"
  export KSRC='$W/build/makepkg/linux-cezanne/src/linux'
  export KOUT='$W/build/makepkg/linux-cezanne/src/build'
  export W='$W/build/diag/bootwork-nixos-boot'
  export STOCK_BOOT='$W/stock/boot.img'
  export CHOOSER=1 KEEP_WDT=1 VERBOSE=1
  export BOOTARGS_EXTRA=\"systemd.log_target=kmsg systemd.log_level=info\"
  bash '$W/src/cezanne-linux-port/linux/boot/mkboot-mainline.sh' \
    '$W/build/diag/nixos-push' '$W/artifacts/boot-nixos-push.img'
" 2>&1 | tee "$W/logs/nixos-boot-image-build.log"
