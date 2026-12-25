#!/usr/bin/env python3
"""Test installing a small package in the running A3 test rootfs over SSH.

Usage: python3 build/a3-test-install.py [--online]
  --online  also test installing a real package from Arch Linux ARM repo
            (requires internet on the phone, e.g. working WiFi)
"""
import argparse
import os
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SSH = W + "/build/a3-ssh.sh"
PKG = W + "/artifacts/test/a3-test-pkg-1.0-1-aarch64.pkg.tar.zst"


def ssh(cmd, input_data=None, timeout=60):
    r = subprocess.run(["bash", SSH, cmd], input=input_data, text=input_data is None,
                       capture_output=True, timeout=timeout)
    return r.returncode, r.stdout + r.stderr


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--online", action="store_true")
    args = ap.parse_args()
    if not os.path.exists(PKG):
        subprocess.run(["python3", W + "/build/make-test-pkg.py"], check=True)
    data = open(PKG, "rb").read()
    print(f"package: {PKG} ({len(data)} bytes)")

    print("\n== 1. pacman database dependency check ==")
    rc, out = ssh("pacman -Dk 2>&1")
    print(out.strip())
    if rc != 0:
        print("pacman -Dk failed", file=sys.stderr)
        return 1

    print("\n== 2. upload test package to /tmp ==")
    rc, out = ssh("cat > /tmp/a3-test-pkg.pkg.tar.zst", input_data=data)
    if rc != 0:
        print("upload failed:", out, file=sys.stderr)
        return 1
    print("uploaded")

    print("\n== 3. pacman -U install ==")
    rc, out = ssh("pacman -U --noconfirm /tmp/a3-test-pkg.pkg.tar.zst 2>&1", timeout=120)
    print(out.strip()[-2000:])
    if rc != 0:
        return 1

    print("\n== 4. run installed binary / check package db ==")
    rc, out = ssh("/usr/bin/a3-test-install-ok; echo; pacman -Q a3-test-pkg 2>&1")
    print(out.strip())
    if rc != 0:
        return 1

    print("\n== 5. remove package and temp file ==")
    rc, out = ssh("pacman -R --noconfirm a3-test-pkg 2>&1; rm -f /tmp/a3-test-pkg.pkg.tar.zst")
    print(out.strip())
    if rc != 0:
        return 1
    print("\nOFFLINE_PACKAGE_INSTALL_OK")

    if args.online:
        print("\n== 6. online repo install test (tree) ==")
        rc, out = ssh("pacman -Sy --noconfirm tree 2>&1; tree --version 2>&1", timeout=180)
        print(out.strip()[-3000:])
        if rc != 0:
            print("ONLINE_PACKAGE_INSTALL_FAILED")
            return 1
        print("ONLINE_PACKAGE_INSTALL_OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
