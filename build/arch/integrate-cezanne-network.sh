#!/usr/bin/env bash
# Integrate cezanne-base WiFi/BT bring-up + cezanne-modem userspace into rootfs.
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
R="$W/build/arch/rootfs"
S="$W/src/cezanne-linux-port"
# cezanne-base and cezanne-modem live in this project now (split out of the kernel fork).
S="$W"
mkdir -p "$R/usr/local/bin" "$R/etc/systemd/system/multi-user.target.wants" \
  "$R/etc/systemd/system/bluetooth.target.wants" "$R/etc/modprobe.d" \
  "$R/etc/NetworkManager/conf.d" "$R/usr/lib/udev/rules.d" \
  "$R/usr/lib/systemd/system" "$R/usr/bin" "$R/var/lib"

# --- cezanne-base WiFi/BT pieces needed for networking ---
install -Dm755 "$S/linux/system/cezanne-base/usr/local/bin/cezanne-wifi-up" "$R/usr/local/bin/cezanne-wifi-up"
install -Dm755 "$S/linux/system/cezanne-base/usr/local/bin/cezanne-bt-up" "$R/usr/local/bin/cezanne-bt-up"
install -Dm644 "$S/linux/system/cezanne-base/etc/systemd/system/cezanne-wifi.service" "$R/etc/systemd/system/cezanne-wifi.service"
install -Dm644 "$S/linux/system/cezanne-base/etc/systemd/system/cezanne-bt.service" "$R/etc/systemd/system/cezanne-bt.service"
install -Dm644 "$S/linux/system/cezanne-base/etc/modprobe.d/cezanne-gps.conf" "$R/etc/modprobe.d/cezanne-gps.conf"
install -Dm644 "$S/linux/system/cezanne-base/etc/NetworkManager/conf.d/50-wake-on-wlan.conf" "$R/etc/NetworkManager/conf.d/50-wake-on-wlan.conf"
install -Dm644 "$S/linux/system/cezanne-base/etc/NetworkManager/conf.d/50-wifi-powersave.conf" "$R/etc/NetworkManager/conf.d/50-wifi-powersave.conf"
ln -sfn /etc/systemd/system/cezanne-wifi.service "$R/etc/systemd/system/multi-user.target.wants/cezanne-wifi.service"
ln -sfn /etc/systemd/system/cezanne-bt.service "$R/etc/systemd/system/multi-user.target.wants/cezanne-bt.service"
ln -sfn /etc/systemd/system/cezanne-bt.service "$R/etc/systemd/system/bluetooth.target.wants/cezanne-bt.service"
if [ -f "$R/usr/lib/systemd/system/bluetooth.service" ]; then
  ln -sfn /usr/lib/systemd/system/bluetooth.service "$R/etc/systemd/system/multi-user.target.wants/bluetooth.service"
fi

# --- cezanne-modem userspace and services (binaries installed separately) ---
install -Dm755 "$S/gnome-apps/cezanne-modem/cezanne-modem-nvram-import" "$R/usr/bin/cezanne-modem-nvram-import"
install -Dm644 "$S/gnome-apps/cezanne-modem/cezanne-modem.service" "$R/usr/lib/systemd/system/cezanne-modem.service"
install -Dm644 "$S/gnome-apps/cezanne-modem/cezanne-speechd.service" "$R/usr/lib/systemd/system/cezanne-speechd.service"
install -Dm644 "$S/gnome-apps/cezanne-modem/78-cezanne-modem.rules" "$R/usr/lib/udev/rules.d/78-cezanne-modem.rules"
install -Dm644 "$S/gnome-apps/cezanne-modem/cezanne-sim-watch.service" "$R/usr/lib/systemd/system/cezanne-sim-watch.service"
install -Dm755 "$S/gnome-apps/cezanne-modem/cezanne-sim-watch" "$R/usr/local/lib/cezanne-modem/cezanne-sim-watch"

# NVRAM import oneshot (does not overwrite existing NVRAM); run before modemd
cat > "$R/usr/lib/systemd/system/cezanne-modem-nvram.service" <<'EOF'
[Unit]
Description=Import cezanne modem NVRAM from stock partitions
Before=cezanne-modem.service
ConditionPathExists=!/var/lib/cezanne-modem/mnt/vendor/nvdata/md
After=local-fs.target systemd-udev-trigger.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/cezanne-modem-nvram-import
TimeoutStartSec=60

[Install]
WantedBy=multi-user.target
EOF
ln -sfn /usr/lib/systemd/system/cezanne-modem.service "$R/etc/systemd/system/multi-user.target.wants/cezanne-modem.service"
ln -sfn /usr/lib/systemd/system/cezanne-modem-nvram.service "$R/etc/systemd/system/multi-user.target.wants/cezanne-modem-nvram.service"
ln -sfn /usr/lib/systemd/system/cezanne-speechd.service "$R/etc/systemd/system/multi-user.target.wants/cezanne-speechd.service"
# ModemManager is installed from Arch package then overseen by patched binary
if [ -f "$R/usr/lib/systemd/system/ModemManager.service" ]; then
  ln -sfn /usr/lib/systemd/system/ModemManager.service "$R/etc/systemd/system/multi-user.target.wants/ModemManager.service"
fi
echo "integrated cezanne network scripts/services"
