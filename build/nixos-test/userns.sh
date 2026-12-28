#!/usr/bin/env bash
# Run a command in an unprivileged user+mount namespace with:
# - writable overlay-backed /nix/store and /nix/var/nix (host store as lowerdir)
# - qemu-user binfmt_misc for aarch64-linux binaries
# Usage: userns.sh <command> [args...]
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
BASE="$W/build/nixos-test/userns-root"
if [ "${NIXOS_USERNS_INNER:-0}" != 1 ]; then
  mkdir -p "$BASE"/{store-upper,store-work,store-merged,var-nix,var-log,binfmt,tmp}
  # Host Nix daemon may leave .lock files in /nix/store (lowerdir); shadow all
  # of them in the writable upperdir so local Nix can open its own locks.
  for f in /nix/store/*.lock; do
    [ -e "$f" ] || continue
    n=${f#/nix/store/}
    [ -e "$BASE/store-upper/$n" ] || : > "$BASE/store-upper/$n"
  done
  nix-store --dump-db > "$BASE/db.dump"
  exec env NIXOS_USERNS_INNER=1 unshare -Urm "$0" "$@"
fi
mount -t overlay overlay \
  -o "lowerdir=/nix/store,upperdir=$BASE/store-upper,workdir=$BASE/store-work" \
  "$BASE/store-merged"
mount --bind "$BASE/store-merged" /nix/store
mount --bind "$BASE/var-nix" /nix/var/nix
mount --bind "$BASE/var-log" /nix/var/log
mkdir -p /nix/var/nix/db /nix/var/nix/profiles /nix/var/nix/gcroots
mount -t binfmt_misc binfmt_misc "$BASE/binfmt"
QEMU=/nix/store/0d1ngdjs49cmdcw72z43qhq8cc39gsv9-qemu-user-11.1.2/bin/qemu-aarch64
printf '%s\n' ":qemu-aarch64:M::\x7f\x45\x4c\x46\x02\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\xb7\x00:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff:${QEMU}:F" > "$BASE/binfmt/register"
export NIX_REMOTE=local
export TMPDIR="$BASE/tmp"
export NIX_CONFIG="build-users-group =
auto-optimise-store = false
sandbox = false
filter-syscalls = false
require-sigs = false
extra-platforms = aarch64-linux
${NIX_CONFIG:-}"
if [ "${NIXOS_USERNS_SKIP_LOAD_DB:-0}" != 1 ]; then
  nix-store --option build-users-group root --load-db < "$BASE/db.dump" >/dev/null
fi
exec "$@"
