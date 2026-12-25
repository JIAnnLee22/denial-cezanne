#!/usr/bin/env bash
# Offline cross-build of linux-cezanne (7.3.1-cezanne33) on NixOS x86_64.
# Does NOT install the package or touch the phone; runs makepkg only.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
mkdir -p "$W/build/fakebin" "$W/artifacts/packages" "$W/build/srcdest" "$W/build/makepkg" "$W/logs/makepkg"
ln -sfn /bin/sh "$W/build/fakebin/bash"
cd "$W/src/cezanne-linux-port/linux/packaging/linux-cezanne"
exec nix shell \
  nixpkgs#bash nixpkgs#clang nixpkgs#lld nixpkgs#llvm nixpkgs#llvmPackages_21.clang-unwrapped \
  nixpkgs#gnumake nixpkgs#bc nixpkgs#cpio nixpkgs#perl nixpkgs#python3 nixpkgs#dtc \
  nixpkgs#git nixpkgs#rsync nixpkgs#patch nixpkgs#fakeroot nixpkgs#pacman \
  nixpkgs#libarchive nixpkgs#zstd nixpkgs#xz nixpkgs#kmod nixpkgs#gcc nixpkgs#bison \
  nixpkgs#flex nixpkgs#openssl nixpkgs#openssl.dev nixpkgs#pkg-config nixpkgs#curl \
  nixpkgs#gnutar nixpkgs#gzip nixpkgs#gnused nixpkgs#gawk nixpkgs#coreutils \
  nixpkgs#findutils nixpkgs#diffutils nixpkgs#binutils nixpkgs#elfutils nixpkgs#file \
  nixpkgs#gnugrep \
  --command bash -c '
    set -euo pipefail
    W=/home/jiannlee22/Project/linux/denial-cezanne
    # Resolve the wrapped clang BEFORE putting fakebin on PATH (fakebin/clang
    # would otherwise resolve to itself and recurse).
    REAL_CLANG="$(command -v clang)"
    RESOURCE_DIR="$("$REAL_CLANG" -print-resource-dir)"
    REAL_LLD="$(command -v ld.lld)"
    export PATH="$W/build/fakebin:$PATH:/run/current-system/sw/bin"
    ln -sfn "$(command -v curl)" "$W/build/fakebin/curl"
    # Nix clang wrapper breaks kernel target builds (injects -nostdlibinc, warns
    # on --target). Dispatch target builds to unwrapped clang (with the wrapped
    # clang resource dir for builtin headers like arm_neon.h), and host builds
    # to the wrapped clang (needs Nix glibc headers for host tools).
    UNWRAPPED_CLANG=/nix/store/jmgw1yz3xm3bpgrk9r84jkcynskdbd40-clang-21.1.8/bin/clang
    printf "%s\n" \
      "#!/bin/sh" \
      "prev=" \
      "for a in \"\$@\"; do" \
      "  case \"\$a\" in --target=aarch64*) exec \"$UNWRAPPED_CLANG\" -resource-dir=\"$RESOURCE_DIR\" -isystem \"$RESOURCE_DIR/include\" \"\$@\";; esac" \
      "  if [ \"\$prev\" = \"--target\" ]; then case \"\$a\" in aarch64*) exec \"$UNWRAPPED_CLANG\" -resource-dir=\"$RESOURCE_DIR\" -isystem \"$RESOURCE_DIR/include\" \"\$@\";; esac; fi" \
      "  prev=\"\$a\"" \
      "done" \
      "exec \"$REAL_CLANG\" \"\$@\"" > "$W/build/fakebin/clang.new"
    mv -f "$W/build/fakebin/clang.new" "$W/build/fakebin/clang"
    chmod +x "$W/build/fakebin/clang"
    # ld.lld wrapper drops --fix-cortex-a53-843419 to avoid lld synthetic
    # __CortexA53843419_* veneer symbols breaking kallsyms convergence.
    cp -f "$W/build/fakebin/ld.lld.tpl" "$W/build/fakebin/ld.lld.new"
    sed -i "s|@REAL_LLD@|$REAL_LLD|" "$W/build/fakebin/ld.lld.new"
    mv -f "$W/build/fakebin/ld.lld.new" "$W/build/fakebin/ld.lld"
    chmod +x "$W/build/fakebin/ld.lld"
    # Host tool certs/extract-cert needs openssl headers/libs from openssl.dev
    export PKG_CONFIG_PATH="$(nix eval --raw nixpkgs#openssl.dev.outPath)/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    export LD_LIBRARY_PATH="$(pkg-config --variable=libdir libcrypto)${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    # Known kallsyms nondeterminism with this config/linker: extra pass
    export KALLSYMS_EXTRA_PASS=1
    exec makepkg --config "$W/build/makepkg-host.conf" --nodeps --force --cleanbuild -L "$@"
  ' bash "$@"
