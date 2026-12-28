#!/usr/bin/env bash
# Build the cezanne fp_illumination out-of-tree kernel module against the
# locally built cezanne-linux-port 7.3.1-cezanne33 tree.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
SRC=$W/build/makepkg/linux-cezanne/src/linux
OUT=$W/build/makepkg/linux-cezanne/src/build
MOD=$W/build/nixos-test/fp-illumination
exec nix shell nixpkgs#gnumake nixpkgs#clang nixpkgs#lld nixpkgs#llvm \
  nixpkgs#bash nixpkgs#coreutils nixpkgs#gnused nixpkgs#gcc --command bash -c "
  set -e
  export PATH=\"$W/build/fakebin:\$PATH\"
  make -C \"$SRC\" O=\"$OUT\" ARCH=arm64 LLVM=1 LOCALVERSION=\"-cezanne33\" \
    M=\"$MOD\" modules
"
