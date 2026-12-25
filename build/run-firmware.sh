#!/usr/bin/env bash
# Offline build of cezanne-firmware from locally collected stock-firmware.tar.zst
# (no phone access, no package installation, no install hook).
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
mkdir -p "$W/build/fakebin" "$W/artifacts/packages" "$W/build/srcdest" "$W/build/makepkg" "$W/logs/makepkg"
ln -sfn /bin/sh "$W/build/fakebin/bash"
cd "$W/src/cezanne-linux-port/linux/firmware"
exec nix shell nixpkgs#bash nixpkgs#python3 nixpkgs#pacman nixpkgs#fakeroot nixpkgs#libarchive \
  nixpkgs#xz nixpkgs#zstd nixpkgs#gzip nixpkgs#gnutar nixpkgs#coreutils nixpkgs#curl \
  --command bash -c '
    set -euo pipefail
    W=/home/jiannlee22/Project/linux/denial-cezanne
    export PATH="$W/build/fakebin:$PATH:/run/current-system/sw/bin"
    ln -sfn "$(command -v curl)" "$W/build/fakebin/curl"
    ln -sfn "$(command -v python3)" "$W/build/fakebin/python"
    exec makepkg --config "$W/build/makepkg-host.conf" --nodeps --force --cleanbuild -L "$@"
  ' bash "$@"
