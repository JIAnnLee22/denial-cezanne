#!/usr/bin/env bash
# One-command NixOS + Denial real-device test launcher.
# Usage: bash build/nixos-test/run.sh start|stop|status|ssh|unlock
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
SERIAL=${SERIAL:-fuxwv4wgfuxojfnz}
IMG="$W/artifacts/recovery-nixos-push.img"
ROOTFS="$W/artifacts/nixos-rootfs-cezanne.tar.zst"
STOCK_RECOVERY="$W/stock/recovery-stock.img"
KEY="$W/build/diag/ssh/id_ed25519"
cd "$W"

say() { printf '[nixos-test] %s\n' "$*"; }
die() { printf '[nixos-test] ERROR: %s\n' "$*" >&2; exit 1; }

ssh_run() {
  ssh -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=5 -o LogLevel=ERROR -o BatchMode=yes root@172.16.42.1 "$@"
}

wait_fastboot() {
  local t=${1:-60} i=0
  while [ "$i" -lt "$t" ]; do
    if fastboot devices 2>/dev/null | awk -v s="$SERIAL" '$1==s {found=1} END{exit !found}'; then
      return 0
    fi
    sleep 1
    i=$((i + 1))
  done
  return 1
}

wait_adb_boot() {
  local t=${1:-180} i=0
  while [ "$i" -lt "$t" ]; do
    if adb devices 2>/dev/null | awk -v s="$SERIAL" '$1==s && $2=="device" {found=1} END{exit !found}'; then
      bc=$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
      [ "$bc" = "1" ] && return 0
    fi
    sleep 2
    i=$((i + 2))
  done
  return 1
}

wait_nixos() {
  local t=${1:-120} i=0
  while [ "$i" -lt "$t" ]; do
    if ssh_run true >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
    i=$((i + 2))
  done
  return 1
}

wait_denial() {
  local t=${1:-120} i=0 st=""
  while [ "$i" -lt "$t" ]; do
    st=$(ssh_run 'systemctl is-active denial.service 2>/dev/null || true' | tr -d '\r' || true)
    [ "$st" = "active" ] && return 0
    sleep 2
    i=$((i + 2))
  done
  return 1
}

cmd_start() {
  [ -f "$IMG" ] || die "missing $IMG"
  [ -f "$ROOTFS" ] || die "missing $ROOTFS"
  [ -f "$KEY" ] || die "missing diag SSH key"
  if ssh_run true >/dev/null 2>&1; then
    say "NixOS is already running; ensuring Denial is visible"
  else
    say "device is not in NixOS; flashing test recovery and booting recovery"
    if fastboot devices 2>/dev/null | awk -v s="$SERIAL" '$1==s {found=1} END{exit !found}'; then
      say "already in fastboot"
    else
      if ! adb devices 2>/dev/null | awk -v s="$SERIAL" '$1==s && $2=="device" {found=1} END{exit !found}'; then
        adb -s "$SERIAL" wait-for-device || die "phone not reachable via adb/fastboot"
      fi
      adb -s "$SERIAL" reboot bootloader
      wait_fastboot 60 || die "fastboot device not found"
    fi
    fastboot -s "$SERIAL" flash recovery "$IMG" || die "fastboot flash recovery failed"
    fastboot -s "$SERIAL" reboot
    say "waiting MIUI boot to enter recovery one-shot"
    wait_adb_boot 180 || die "Android did not boot after flashing test recovery"
    adb -s "$SERIAL" reboot recovery
    sleep 8
    say "pushing NixOS rootfs (about 2 min)"
    bash "$W/build/nixos-test/push-rootfs.sh"
    wait_nixos 30 || die "NixOS SSH did not become reachable"
  fi
  say "waiting for Denial session"
  wait_denial 120 || say "warning: denial.service not active yet"
  say "waking / unlocking Denial"
  python3 "$W/build/nixos-test/ensure-visible.py" alarm || true
  echo "===== NixOS status ====="
  ssh_run 'uname -a; systemctl is-system-running 2>/dev/null || true; systemctl --failed --no-pager || true' || true
  echo "===== Denial outputs ====="
  ssh_run 'runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1 PATH=/run/current-system/sw/bin /run/current-system/sw/bin/denialctl outputs 2>&1 || true'
  say "READY: inspect the phone screen. Unlock password (user alarm): alarm"
  say "Restore stock recovery: bash $W/build/nixos-test/run.sh stop"
}

cmd_stop() {
  say "rebooting phone out of NixOS and restoring stock recovery"
  if ssh_run true >/dev/null 2>&1; then
    ssh_run 'sync; echo b > /proc/sysrq-trigger' >/dev/null 2>&1 || true
  fi
  if ! wait_adb_boot 180; then
    say "ADB did not return; checking fastboot"
    if ! wait_fastboot 30; then
      die "phone is neither in Android nor fastboot; force it to fastboot (Power+VolumeDown) and rerun stop"
    fi
  fi
  if ! fastboot devices 2>/dev/null | awk -v s="$SERIAL" '$1==s {found=1} END{exit !found}'; then
    adb -s "$SERIAL" reboot bootloader
    wait_fastboot 60 || die "fastboot device not found"
  fi
  fastboot -s "$SERIAL" flash recovery "$STOCK_RECOVERY" || die "restore flash failed"
  fastboot -s "$SERIAL" reboot
  wait_adb_boot 180 || die "Android did not boot after restoring stock recovery"
  adb -s "$SERIAL" shell getprop ro.build.version.incremental | tr -d '\r'
  hashes=$(adb -s "$SERIAL" shell "su -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/recovery /dev/block/by-name/misc'" 2>/dev/null | tr -d '\r')
  echo "$hashes"
  echo "$hashes" | awk '
    $1=="1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054" && $2 ~ /boot$/ {b=1}
    $1=="1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940" && $2 ~ /recovery$/ {r=1}
    END{exit !(b&&r)}' || die "boot/recovery hash mismatch after restore"
  say "RESTORE_DONE: stock recovery restored, Android booted"
}

cmd_status() {
  if ssh_run true >/dev/null 2>&1; then
    say "NixOS SSH reachable"
    ssh_run 'uname -a; systemctl is-system-running 2>/dev/null || true; systemctl --failed --no-pager || true'
    ssh_run 'runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1 PATH=/run/current-system/sw/bin /run/current-system/sw/bin/denialctl outputs 2>&1 || true'
    ssh_run 'runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1 PATH=/run/current-system/sw/bin /run/current-system/sw/bin/denialctl --no-wait windows 2>&1 || true'
  else
    say "NixOS SSH not reachable; adb/fastboot state:"
    adb devices
    fastboot devices
  fi
}

case "${1:-start}" in
  start) cmd_start ;;
  stop|restore) cmd_stop ;;
  status) cmd_status ;;
  ssh) exec ssh -i "$KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR root@172.16.42.1 ;;
  unlock) python3 "$W/build/nixos-test/ensure-visible.py" "${2:-alarm}" ;;
  logs)
    ssh_run 'journalctl -b -u denial.service --no-pager -n 120 2>&1; echo ===; journalctl -b -p err --no-pager -n 80 2>&1'
    ;;
  *) die "usage: $0 start|stop|status|ssh|unlock|logs" ;;
esac
