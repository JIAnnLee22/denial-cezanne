#!/bin/bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
ROOT=$W/build/arch/rootfs
PYENV=/nix/store/8rglssll98q0fbyxihvmx7f7p99kaabm-python3-3.14.7-env
export PATH="$PYENV/bin:$W/build/arch/cross-bin:$PATH"
export PKG_CONFIG_LIBDIR="$ROOT/usr/lib/pkgconfig:$ROOT/usr/share/pkgconfig"
export PKG_CONFIG_SYSROOT_DIR="$ROOT"
ninja -C "$W/build/arch/mesa-build/builddir" -j 12
