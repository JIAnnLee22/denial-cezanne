#!/bin/bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
ROOT=$W/build/arch/rootfs
PYENV=/nix/store/8rglssll98q0fbyxihvmx7f7p99kaabm-python3-3.14.7-env
export PATH="$PYENV/bin:$W/build/arch/cross-bin:$PATH"
export PKG_CONFIG_LIBDIR="$ROOT/usr/lib/pkgconfig:$ROOT/usr/share/pkgconfig"
export PKG_CONFIG_SYSROOT_DIR="$ROOT"
cd "$W/build/arch/mesa-build"
rm -rf builddir
meson setup builddir "$W/build/mesa-test/mesa-26.2.6" \
  --cross-file "$W/build/arch/mesa-cross.ini" \
  --prefix=/usr --libdir=lib --buildtype=release \
  -Dplatforms=wayland,x11 \
  -Dgallium-drivers=panfrost \
  -Dvulkan-drivers=panfrost \
  -Dvulkan-layers=device-select,overlay,screenshot,anti-lag,vram-report-limit \
  -Degl=enabled -Dgbm=enabled -Dglx=dri -Dglvnd=enabled \
  -Dllvm=enabled -Dshared-llvm=enabled \
  -Dgallium-va=disabled -Dgallium-rusticl=false -Dteflon=false \
  -Dintel-rt=disabled -Dhtml-docs=disabled -Dgallium-mediafoundation=disabled \
  -Dandroid-libbacktrace=disabled -Dmicrosoft-clc=disabled \
  -Dgallium-extra-hud=false -Dvalgrind=disabled -Dtools= \
  -Dinstall-mesa-clc=false -Dinstall-precomp-compiler=false
