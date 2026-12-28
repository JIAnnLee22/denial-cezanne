#!/usr/bin/env bash
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
BASE=$W/build/nixos-test/userns-root
TOPPATH=$(nix --store local eval --impure --raw --expr '(import ./build/nixos-test/expr.nix).outPath')
echo "$TOPPATH" > "$BASE/toplevel.txt"
nix --store local path-info -r "$TOPPATH" > "$BASE/rootfs-paths.txt"
nix --store local path-info "$TOPPATH"
wc -l "$BASE/rootfs-paths.txt"
