#!/usr/bin/env bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
mkdir -p "$W/build/diag/bootwork-push" "$W/logs"
export PATH="$W/build/fakebin:/run/current-system/sw/bin:$PATH"
nix shell nixpkgs#llvm --command bash -c "
  export PATH='$W/build/fakebin:/run/current-system/sw/bin':\"\$PATH\"
  export KSRC='$W/build/makepkg/linux-cezanne/src/linux'
  export KOUT='$W/build/makepkg/linux-cezanne/src/build'
  export W='$W/build/diag/bootwork-push'
  export STOCK_BOOT='$W/stock/boot.img'
  export KEEP_WDT=1 VERBOSE=1
  bash '$W/src/cezanne-linux-port/linux/boot/mkboot-mainline.sh' \
    '$W/build/diag/rootfs-push' '$W/artifacts/recovery-arch-push.img'
" 2>&1 | tee "$W/logs/a3-push-image-build.log"
