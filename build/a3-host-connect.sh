#!/usr/bin/env bash
# Configure the host side of the cezanne USB RNDIS link without sudo when the
# active NetworkManager session allows it. Existing profile: cezanne-diag.
set -u
W=/home/jiannlee22/Project/linux/denial-cezanne

get_iface() {
  local wait="${1:-15}"
  python3 "$W/build/a3-push-rootfs.py" --wait "$wait" --print-iface 2>/dev/null | tail -1
}

has_v4() {
  local iface="$1"
  [ -n "$iface" ] && ip -4 -o addr show dev "$iface" 2>/dev/null | grep -q '172\.16\.42\.2/'
}

IF=$(get_iface "${A3_IFACE_WAIT:-90}")
if [ -z "${IF:-}" ]; then
  echo "ERROR: no stable USB RNDIS host interface appeared" >&2
  exit 1
fi
echo "detected USB interface: $IF"

for attempt in $(seq 1 30); do
  IF=$(get_iface 10)
  if [ -z "${IF:-}" ]; then
    echo "waiting for USB interface (attempt $attempt)..."
    sleep 1
    continue
  fi
  if has_v4 "$IF"; then
    echo "host RNDIS ready: $IF 172.16.42.2/24"
    exit 0
  fi
  if command -v nmcli >/dev/null 2>&1 && nmcli -t -f RUNNING general >/dev/null 2>&1; then
    # Existing profile may be bound to the predictable interface name.
    nmcli connection up cezanne-diag >/dev/null 2>&1 || true
    sleep 1
    IF2=$(get_iface 8)
    if has_v4 "$IF2"; then
      echo "host RNDIS ready: $IF2 172.16.42.2/24"
      exit 0
    fi
    if [ -n "${IF2:-}" ]; then
      nmcli connection modify cezanne-diag connection.interface-name "$IF2" \
        ipv4.method manual ipv4.addresses 172.16.42.2/24 ipv6.method disabled \
        connection.autoconnect no >/dev/null 2>&1 || true
      nmcli connection up cezanne-diag >/dev/null 2>&1 || nmcli device connect "$IF2" >/dev/null 2>&1 || true
      sleep 1
      if has_v4 "$IF2"; then
        echo "host RNDIS ready: $IF2 172.16.42.2/24"
        exit 0
      fi
    fi
  fi
  sleep 1
done

echo "ERROR: USB RNDIS host interface has no 172.16.42.2/24; configure it with:" >&2
echo "  sudo bash $W/build/diag-host-connect.sh" >&2
exit 1
