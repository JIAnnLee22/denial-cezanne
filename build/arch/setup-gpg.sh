#!/bin/bash
set -euo pipefail
ROOT=/home/jiannlee22/Project/linux/denial-cezanne/build/arch/rootfs
G=$ROOT/etc/pacman.d/gnupg
K=$ROOT/usr/share/pacman/keyrings

echo "import archlinuxarm keyring"
gpg --homedir "$G" --batch --quiet --import "$K/archlinuxarm.gpg"
printf 'y\ny\n' | gpg --homedir "$G" --command-fd 0 --quiet --batch --lsign-key 68B3537F39A313B3E574D06777193F152BDBE6A6
gpg --homedir "$G" --batch --quiet --import-ownertrust "$K/archlinuxarm-trusted"

echo "import + lsign denial key"
gpg --homedir "$G" --batch --quiet --import "$ROOT/etc/pacman.d/denial-repo-key.asc"
printf 'y\ny\n' | gpg --homedir "$G" --command-fd 0 --quiet --batch --lsign-key AE4108FA5E91E26BE0EE331E0F5B3AD16E023091

echo "key list summary"
gpg --homedir "$G" --batch --with-colons --list-keys | awk -F: '$1=="pub" {n++} END {print "pub keys:", n}'
gpg --homedir "$G" --batch --check-trustdb
