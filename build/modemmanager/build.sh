#!/usr/bin/env bash
set -uo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
B="$W/build/modemmanager/builddir"
GLIBDEV=/nix/store/jipb8y1xzhxjga5iccw8jmas0bc0px47-glib-2.88.3-dev/bin
LOG="$W/logs/modemmanager-build.log"
mkdir -p "$W/logs"
nix shell nixpkgs#ninja --command bash -c "
  export PATH='$GLIBDEV':\"\$PATH\"
  ninja -C '$B' -j 12
" > "$LOG" 2>&1
rc=$?
echo "ninja_rc=$rc log=$LOG"
if [ "$rc" != 0 ]; then
  grep -n -E "error:|fatal error:|FAILED:" "$LOG" | tail -20 || true
fi
tail -5 "$LOG"
exit "$rc"
