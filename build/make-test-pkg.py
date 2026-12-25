#!/usr/bin/env python3
"""Build a tiny unsigned aarch64 Arch package for package-install smoke tests."""
import io
import os
import subprocess
import tarfile
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
OUT_DIR = W + "/artifacts/test"
OUT = OUT_DIR + "/a3-test-pkg-1.0-1-aarch64.pkg.tar.zst"
os.makedirs(OUT_DIR, exist_ok=True)
script = b"""#!/bin/sh
echo "a3-test-pkg installed and executed OK: arch=$(uname -m) kernel=$(uname -r) time=$(date -u +%FT%TZ)"
"""
pkginfo = f"""pkgname = a3-test-pkg
pkgbase = a3-test-pkg
pkgver = 1.0-1
pkgdesc = A3 Arch rootfs package installation smoke test
url = https://example.invalid/
builddate = {int(time.time())}
packager = a3-test
size = {len(script)}
arch = aarch64
license = MIT
""".encode()

with open(OUT, "wb") as f:
    z = subprocess.Popen(["zstd", "-T0", "-6", "-q", "-c"], stdin=subprocess.PIPE, stdout=f)
    tf = tarfile.open(fileobj=z.stdin, mode="w|", format=tarfile.GNU_FORMAT)
    for name, data, mode in [
        (".PKGINFO", pkginfo, 0o644),
        ("usr/bin/a3-test-install-ok", script, 0o755),
    ]:
        ti = tarfile.TarInfo(name)
        ti.size = len(data)
        ti.mode = mode
        ti.uid = ti.gid = 0
        ti.uname = ti.gname = "root"
        ti.mtime = int(time.time())
        tf.addfile(ti, io.BytesIO(data))
    tf.close()
    z.stdin.close()
    rc = z.wait()
    if rc != 0:
        raise SystemExit(f"zstd failed {rc}")
print(OUT, os.path.getsize(OUT))
