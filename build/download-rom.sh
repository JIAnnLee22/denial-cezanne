#!/usr/bin/env bash
# Optional recovery ROM download (official Xiaomi CDN, multi-connection).
# Does not flash or modify the phone.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
F=cezanne_images_V14.0.5.0.SJNCNXM_20230705.0000.00_12.0_cn_1342c50d37.tgz
mkdir -p "$W/stock/rom"
cd "$W/stock/rom"
exec nix shell nixpkgs#aria2 --command aria2c \
  -x16 -s16 -k 1M --file-allocation=none --summary-interval=15 \
  -c -d "$W/stock/rom" -o "$F" \
  "https://cdnorg.d.miui.com/V14.0.5.0.SJNCNXM/$F"
