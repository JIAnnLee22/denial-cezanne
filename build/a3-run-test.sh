#!/usr/bin/env bash
# One-command launcher/controller for the A3 Arch rootfs + Denial device test.
# Usage: build/a3-run-test.sh start|stop|status|unlock|logs|help
set -euo pipefail
W=/home/jiannlee22/Project/linux/denial-cezanne
SERIAL=${SERIAL:-fuxwv4wgfuxojfnz}
IMG="$W/artifacts/recovery-arch-push.img"
STOCK_RECOVERY="$W/stock/recovery-stock.img"

say() { printf '[a3] %s\n' "$*"; }
die() { printf '[a3] ERROR: %s\n' "$*" >&2; exit 1; }

wait_adb_device() {
  local timeout=${1:-120} i=0
  while [ "$i" -lt "$timeout" ]; do
    if adb devices 2>/dev/null | awk -v s="$SERIAL" '$1==s && $2=="device" {found=1} END{exit !found}'; then
      return 0
    fi
    sleep 2
    i=$((i + 2))
  done
  return 1
}

wait_adb_boot() {
  local timeout=${1:-180} i=0 bc=""
  wait_adb_device "$timeout" || return 1
  while [ "$i" -lt "$timeout" ]; do
    bc=$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
    [ "$bc" = "1" ] && return 0
    sleep 2
    i=$((i + 2))
  done
  return 1
}

wait_fastboot() {
  local timeout=${1:-60} i=0
  while [ "$i" -lt "$timeout" ]; do
    if fastboot devices 2>/dev/null | awk -v s="$SERIAL" '$1==s {found=1} END{exit !found}'; then
      return 0
    fi
    sleep 1
    i=$((i + 1))
  done
  return 1
}

cmd_start() {
  [ -f "$IMG" ] || die "missing $IMG"
  [ -f "$STOCK_RECOVERY" ] || die "missing stock recovery backup"
  adb -s "$SERIAL" get-state >/dev/null 2>&1 || die "device $SERIAL not in adb (phone must be booted to stock MIUI)"
  if A3_IFACE_WAIT=1 A3_SSH_TIMEOUT=2 bash "$W/build/a3-ssh.sh" true >/dev/null 2>&1; then
    say "Denial test rootfs is already running; use 'status' / 'unlock' / 'stop'"
    exit 0
  fi
  say "1/7 reboot to bootloader and flash test recovery (stock recovery will be restored by 'stop')"
  adb -s "$SERIAL" reboot bootloader
  wait_fastboot 60 || die "fastboot device not found"
  fastboot -s "$SERIAL" flash recovery "$IMG"
  fastboot -s "$SERIAL" reboot
  say "2/7 wait for Android boot then reboot into recovery (one-shot)"
  wait_adb_boot 180 || die "Android did not boot after flashing test recovery"
  adb -s "$SERIAL" reboot recovery
  say "3/7 configure host RNDIS link"
  A3_IFACE_WAIT=90 bash "$W/build/a3-host-connect.sh" || die "host RNDIS setup failed"
  say "4/7 push Arch rootfs into tmpfs via TCP (about 65-90 s)"
  python3 "$W/build/a3-push-rootfs.py" --wait 90 --port 44322 || die "rootfs push failed"
  say "5/7 wait extraction, repair symlinks/hardlinks skipped by busybox tar, trigger switch_root"
  sleep 20
  python3 "$W/build/a3-repair-rootfs.py" || die "rootfs symlink/hardlink repair failed"
  python3 "$W/build/a3-trigger-switch.py" || die "switch_root trigger failed"
  say "6/7 wait for Arch systemd + sshd + Denial session"
  A3_WAIT_ATTEMPTS=90 bash "$W/build/a3-ssh-wait.sh" 'echo SSH_READY; uname -a' || die "Arch rootfs SSH did not start; run 'bash build/a3-run-test.sh stop' to restore stock recovery"
  for i in $(seq 1 60); do
    st=$(A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=4 bash "$W/build/a3-ssh.sh" 'systemctl is-active denial.service 2>/dev/null || true' 2>/dev/null | tr -d '\r')
    [ "$st" = "active" ] && break
    sleep 2
  done
  say "7/7 wake/unlock Denial so the Welcome screen is visible"
  python3 "$W/build/a3-ensure-visible.py" alarm || true
  A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=5 bash "$W/build/a3-ssh.sh" 'systemctl --failed --no-pager -q 2>&1 || true'
  E='runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1'
  bash "$W/build/a3-ssh.sh" "$E /usr/bin/denialctl outputs 2>&1" || true
  bash "$W/build/a3-ssh.sh" "$E /usr/bin/denialctl windows 2>&1" || true
  say "START_DONE: Denial test is running. Password for unlock: alarm"
  say "Stop and restore stock recovery: bash $W/build/a3-run-test.sh stop"
}

cmd_stop() {
  say "stopping test rootfs and restoring stock recovery"
  python3 "$W/build/a3-force-reboot.py" || true
  sleep 6
  wait_adb_boot 180 || {
    say "ADB did not return. If the phone is in fastboot, flashing stock recovery directly..."
    if wait_fastboot 30; then
      fastboot -s "$SERIAL" flash recovery "$STOCK_RECOVERY"
      fastboot -s "$SERIAL" reboot
      sleep 8
    else
      die "phone not reachable by adb or fastboot; hold Power+VolumeDown to enter fastboot, then rerun stop"
    fi
  }
  say "flashing stock recovery"
  adb -s "$SERIAL" reboot bootloader
  wait_fastboot 60 || die "fastboot device not found"
  fastboot -s "$SERIAL" flash recovery "$STOCK_RECOVERY"
  fastboot -s "$SERIAL" reboot
  wait_adb_boot 180 || die "Android did not boot after restoring stock recovery"
  say "verifying stock MIUI and partition hashes"
  adb -s "$SERIAL" shell getprop ro.build.version.incremental | tr -d '\r'
  adb -s "$SERIAL" shell uname -a | tr -d '\r'
  hashes=$(adb -s "$SERIAL" shell "su -c 'sha256sum /dev/block/by-name/boot /dev/block/by-name/recovery /dev/block/by-name/misc'" 2>/dev/null | tr -d '\r')
  echo "$hashes"
  echo "$hashes" | awk '
    $1=="1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054" && $2 ~ /boot$/ {b=1}
    $1=="1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940" && $2 ~ /recovery$/ {r=1}
    $1=="23e8bfe7145f7a9b5e02b65eb1a013978a43b2f160538b8f59155cc70c56676c" && $2 ~ /misc$/ {m=1}
    END{exit !(b&&r&&m)}' || die "partition hash mismatch after restore"
  say "RESTORE_DONE: stock MIUI and stock recovery verified"
}

cmd_status() {
  if A3_IFACE_WAIT=2 A3_SSH_TIMEOUT=3 bash "$W/build/a3-ssh.sh" true >/dev/null 2>&1; then
    say "Arch rootfs test is running"
    E='runuser -u alarm -- env HOME=/home/alarm XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus WAYLAND_DISPLAY=wayland-1'
    A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=4 bash "$W/build/a3-ssh.sh" 'uname -a; systemctl is-active denial.service; systemctl is-system-running || true'
    A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=5 bash "$W/build/a3-ssh.sh" "$E /usr/bin/denialctl outputs 2>&1" || true
    A3_IFACE_WAIT=5 A3_SSH_TIMEOUT=5 bash "$W/build/a3-ssh.sh" "$E /usr/bin/denialctl windows 2>&1" || true
  else
    say "Arch rootfs SSH not reachable; showing adb state"
    adb devices
    adb -s "$SERIAL" shell getprop ro.build.version.incremental 2>/dev/null | tr -d '\r' || true
    adb -s "$SERIAL" shell uname -a 2>/dev/null | tr -d '\r' || true
  fi
}

cmd_unlock() {
  python3 "$W/build/a3-ensure-visible.py" "${2:-alarm}"
}

cmd_logs() {
  python3 "$W/build/a3-collect.py"
  python3 "$W/build/a3-post-unlock.py"
}

case "${1:-help}" in
  start) cmd_start ;;
  stop|restore) cmd_stop ;;
  status) cmd_status ;;
  unlock) cmd_unlock "$@" ;;
  logs) cmd_logs ;;
  help|-h|--help)
    cat <<EOF
Usage: bash build/a3-run-test.sh COMMAND

Commands:
  start          Flash test recovery, boot Arch rootfs+Denial (RAM tmpfs), wake/unlock
  status         Show test session / Denial output and window state
  unlock [PASS]  Wake display and unlock Denial (default password: alarm)
  logs           Collect Denial/DRM/kernel diagnostic logs to logs/a3-*.txt
  stop           Reboot and restore stock recovery; verify MIUI and partition hashes

Notes:
  - Test image: artifacts/recovery-arch-push.img (recovery slot only).
  - stop restores stock recovery and checks boot/recovery/misc SHA-256.
  - Screen auto-locks after ~30 s inactivity; run unlock or press Power.
EOF
    ;;
  *) die "unknown command: $1 (try help)" ;;
esac
