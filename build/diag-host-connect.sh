#!/usr/bin/env bash
# Host-side helper: after `fastboot boot boot-diag-cezanne.img`, detect the USB
# RNDIS/CDC interface and give the host 172.16.42.2/24 (phone is 172.16.42.1).
# May need root/polkit for NetworkManager or raw ip; read-only w.r.t. phone.
set -euo pipefail

IF=
KNOWN="lo eno1 dlh1000 Meta eth0 wlan0"
for d in /sys/class/net/*; do
  [ -e "$d" ] || continue
  n=${d##*/}
  case " $KNOWN " in *" $n "*) continue ;; esac
  IF=$n
done

if [ -z "${IF:-}" ]; then
  echo "no candidate USB network interface found (interfaces: $(printf '%s ' /sys/class/net/*))" >&2
  echo "check 'dmesg' on host and use build/diag-serial.py with /dev/ttyACM* as fallback" >&2
  exit 1
fi

echo "detected USB network interface: $IF"
if command -v nmcli >/dev/null 2>&1 && nmcli -t -f RUNNING general >/dev/null 2>&1; then
  nmcli connection delete cezanne-diag >/dev/null 2>&1 || true
  nmcli connection add type ethernet ifname "$IF" con-name cezanne-diag \
    ipv4.method manual ipv4.addresses 172.16.42.2/24 ipv6.method disabled connection.autoconnect no >/dev/null
  nmcli connection up cezanne-diag >/dev/null
else
  if command -v sudo >/dev/null 2>&1; then SUDO=sudo; else SUDO=; fi
  $SUDO ip link set "$IF" up
  $SUDO ip addr replace 172.16.42.2/24 dev "$IF"
fi
ip -4 addr show dev "$IF" | sed -n '1,6p'
echo "now run: build/diag-ssh.sh up"