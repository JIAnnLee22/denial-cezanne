#!/usr/bin/env python3
"""Host-side helper for A3 push-rootfs recovery boot over USB RNDIS IPv6.

Discovers the USB RNDIS interface, waits for the phone's fe80::1 listener on
port 44322, then streams an uncompressed tar tar (decompressed from the
arch-rootfs-cezanne.tar.zst artifact) outbound to the phone. No host root or
inbound firewall rules are needed.
"""
import argparse
import os
import socket
import subprocess
import sys
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
KNOWN = {"lo", "eno1", "dlh1000", "Meta", "eth0", "wlan0"}


def is_usb_iface(name):
    dev = f"/sys/class/net/{name}/device"
    if not os.path.exists(dev):
        return False
    real = os.path.realpath(dev)
    if "/usb" in real:
        return True
    uevent = os.path.join(dev, "uevent")
    try:
        txt = open(uevent).read()
    except OSError:
        return False
    return ("rndis_host" in txt) or ("cdc_ether" in txt) or ("usb" in txt.lower())


def find_iface_once():
    try:
        names = sorted(os.listdir("/sys/class/net"))
    except OSError:
        return None
    cands = [n for n in names if n not in KNOWN]
    usb = [n for n in cands if is_usb_iface(n)]
    if usb:
        return usb[0]
    return None


def find_iface(wait):
    """Wait until one USB net interface keeps the same name across several
    samples (avoids catching the transient usb0 before udev renames it)."""
    end = time.time() + wait
    last = None
    stable = 0
    while time.time() < end:
        iface = find_iface_once()
        if iface and iface == last:
            stable += 1
        else:
            last = iface
            stable = 1 if iface else 0
        if iface and stable >= 3:
            return iface
        time.sleep(0.4)
    return last


def if_info(iface):
    try:
        index = socket.if_nametoindex(iface)
    except OSError:
        return None, "", ""
    oper = carrier = ""
    for key, path in (("oper", f"/sys/class/net/{iface}/operstate"),
                      ("carrier", f"/sys/class/net/{iface}/carrier")):
        try:
            val = open(path).read().strip()
        except OSError:
            val = "?"
        if key == "oper":
            oper = val
        else:
            carrier = val
    ll = []
    try:
        for line in open("/proc/net/if_inet6"):
            fields = line.split()
            if len(fields) >= 6 and fields[-1] == iface:
                addr = fields[0]
                if addr.startswith("fe80"):
                    ll.append(":".join(addr[i:i + 4] for i in range(0, 32, 4)))
    except OSError:
        pass
    return index, oper, carrier, ll


def host_ipv4(iface):
    out = subprocess.run(["ip", "-4", "-o", "addr", "show", "dev", iface], capture_output=True, text=True)
    for line in out.stdout.splitlines():
        parts = line.split()
        if "inet" in parts:
            i = parts.index("inet")
            if i + 1 < len(parts):
                return parts[i + 1].split("/")[0]
    return None


def connect_target(iface, port, timeout=2.0):
    """Try IPv4 172.16.42.1 first (if host has 172.16.42.2), then IPv6 fe80::1."""
    errors = []
    if host_ipv4(iface):
        s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        s.settimeout(timeout)
        try:
            s.connect(("172.16.42.1", port))
            return s, "", f"172.16.42.1:{port}"
        except OSError as exc:
            s.close()
            errors.append(f"v4:{exc}")
    try:
        index = socket.if_nametoindex(iface)
        s = socket.socket(socket.AF_INET6, socket.SOCK_STREAM)
        s.settimeout(timeout)
        try:
            s.connect(("fe80::1", port, 0, index))
            return s, "", f"[fe80::1%{iface}]:{port}"
        except OSError as exc:
            s.close()
            errors.append(f"v6:{exc}")
    except OSError as exc:
        errors.append(f"v6if:{exc}")
    return None, "; ".join(errors), ""


def connect_once(iface, port, timeout=2.0):
    s, err, target = connect_target(iface, port, timeout)
    return s, err



def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--wait", type=int, default=180)
    ap.add_argument("--port", type=int, default=44322)
    ap.add_argument("--archive", default=os.path.join(W, "artifacts/arch-rootfs-cezanne.tar.zst"))
    ap.add_argument("--zstd", default=None)
    ap.add_argument("--print-iface", action="store_true")
    ap.add_argument("--probe-only", action="store_true")
    args = ap.parse_args()

    iface = find_iface(args.wait)
    if not iface:
        print("ERROR: no USB/RNDIS host interface appeared", file=sys.stderr)
        return 2
    print(f"host interface: {iface}", flush=True)
    if args.print_iface:
        print(iface)
        return 0

    index, oper, carrier, ll = if_info(iface)
    print(f"iface={iface} ifindex={index} oper={oper} carrier={carrier} link_local={ll} ipv4={host_ipv4(iface)}")

    zstd = args.zstd or "/run/current-system/sw/bin/zstd"
    if not os.path.exists(zstd):
        import shutil
        zstd = shutil.which("zstd")
    if not args.probe_only and not os.path.exists(args.archive):
        print(f"ERROR: archive not found: {args.archive}", file=sys.stderr)
        return 2

    sock = None
    end = time.time() + args.wait
    last_err = ""
    target = "?"
    while time.time() < end:
        sock, err, target = connect_target(iface, args.port)
        if sock:
            print(f"connected to {target}", flush=True)
            break
        last_err = err
        time.sleep(0.5)
    if not sock:
        print(f"ERROR: connect target on {iface}:{args.port} failed: {last_err}", file=sys.stderr)
        return 3
    if args.probe_only:
        sock.close()
        print("probe-only: connection OK")
        return 0

    proc = subprocess.Popen([zstd, "-dc", args.archive], stdout=subprocess.PIPE)
    total = 0
    t0 = time.time()
    try:
        while True:
            chunk = proc.stdout.read(1024 * 1024)
            if not chunk:
                break
            sock.sendall(chunk)
            total += len(chunk)
            if total % (128 * 1024 * 1024) < len(chunk):
                dt = max(time.time() - t0, 0.001)
                print(f"sent {total/1024/1024:.0f} MiB ({total/dt/1024/1024:.1f} MiB/s)", flush=True)
        try:
            sock.shutdown(socket.SHUT_WR)
        except OSError:
            pass
        # Drain any error text from receiver until it closes.
        sock.settimeout(5)
        try:
            while sock.recv(4096):
                pass
        except OSError:
            pass
    finally:
        try:
            sock.close()
        except OSError:
            pass
        proc.stdout.close()
        rc = proc.wait()
    dt = max(time.time() - t0, 0.001)
    print(f"sent total {total} bytes in {dt:.1f}s ({total/dt/1024/1024:.1f} MiB/s), zstd_rc={rc}")
    return 0 if rc == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
