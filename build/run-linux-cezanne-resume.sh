#!/usr/bin/env bash
# Resume linux-cezanne build in the existing prepared/extracted tree after
# fixing the ld.lld Cortex-A53 843419 veneer/kallsyms cascade. Uses the
# original PKGBUILD sourced from the pinned repo with prepare() overridden to
# a no-op (sources/patches/config already prepared in build/makepkg/.../src).
# Does not install the package or touch the phone.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
R=$W/build/resume
P=$R/linux/packaging/linux-cezanne
O=$W/src/cezanne-linux-port/linux
mkdir -p "$P" "$W/build/fakebin" "$W/artifacts/packages" "$W/logs/makepkg"
for x in PATCHES.md dts drivers boot patches; do ln -sfn "$O/$x" "$R/linux/$x"; done
for x in config modules.map stock-boot.img cezanne-flash-boot 90-cezanne-boot.hook linux-cezanne.install; do
  ln -sfn "$O/packaging/linux-cezanne/$x" "$P/$x"
done
cat > "$P/PKGBUILD" <<EOF
source "$O/packaging/linux-cezanne/PKGBUILD"
prepare() { :; }
EOF
ln -sfn /bin/sh "$W/build/fakebin/bash"
cd "$P"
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
    REAL_CLANG="$(command -v clang)"
    RESOURCE_DIR="$("$REAL_CLANG" -print-resource-dir)"
    REAL_LLD="$(command -v ld.lld)"
    export PATH="$W/build/fakebin:$PATH:/run/current-system/sw/bin"
    ln -sfn "$(command -v curl)" "$W/build/fakebin/curl"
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
    cp -f "$W/build/fakebin/ld.lld.tpl" "$W/build/fakebin/ld.lld.new"
    sed -i "s|@REAL_LLD@|$REAL_LLD|" "$W/build/fakebin/ld.lld.new"
    mv -f "$W/build/fakebin/ld.lld.new" "$W/build/fakebin/ld.lld"
    chmod +x "$W/build/fakebin/ld.lld"
    export PKG_CONFIG_PATH="$(nix eval --raw nixpkgs#openssl.dev.outPath)/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    export LD_LIBRARY_PATH="$(pkg-config --variable=libdir libcrypto)${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export KALLSYMS_EXTRA_PASS=1
    exec makepkg --config "$W/build/makepkg-host.conf" --nodeps --noextract --force -L "$@"
  ' bash "$@"
