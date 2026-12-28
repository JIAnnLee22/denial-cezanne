#!/usr/bin/env python3
"""Pack the NixOS test rootfs for the busbox-tar push receiver.

Avoids hardlink entries and rewrites relative symlinks containing '..' to the
equivalent absolute root path (the phone's busybox tar skips those entries).
"""
import argparse
import hashlib
import json
import os
import posixpath
import shutil
import stat
import subprocess
import tarfile
import time

W = "/home/jiannlee22/Project/linux/denial-cezanne"
SKIP_CONTENT = {"dev", "proc", "sys", "run", "tmp"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=W + "/build/nixos-test/rootfs")
    ap.add_argument("--out", default=W + "/artifacts/nixos-rootfs-cezanne.tar.zst")
    ap.add_argument("--report", default=W + "/logs/nixos-rootfs-pack.json")
    ap.add_argument("--level", type=int, default=3)
    args = ap.parse_args()
    src = os.path.abspath(args.src)
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if os.path.exists(out):
        os.remove(out)
    zstd = shutil.which("zstd") or "/run/current-system/sw/bin/zstd"
    counts = {"dirs": 0, "files": 0, "symlinks": 0, "rewritten_symlinks": 0, "bytes": 0}
    t0 = time.time()
    proc = subprocess.Popen([zstd, "-T0", f"-{args.level}", "-q", "-o", out], stdin=subprocess.PIPE)
    tf = tarfile.open(fileobj=proc.stdin, mode="w|", format=tarfile.PAX_FORMAT)

    def add_dir(rel, st):
        ti = tarfile.TarInfo(rel if rel else ".")
        ti.type = tarfile.DIRTYPE
        ti.mode = stat.S_IMODE(st.st_mode)
        ti.mtime = int(st.st_mtime)
        ti.uid = ti.gid = 0
        ti.uname = ti.gname = "root"
        tf.addfile(ti)
        counts["dirs"] += 1

    def walk(rel_dir):
        full_dir = os.path.join(src, rel_dir) if rel_dir else src
        for name in sorted(os.listdir(full_dir)):
            rel = f"{rel_dir}/{name}" if rel_dir else name
            full = os.path.join(src, rel)
            st = os.lstat(full)
            if stat.S_ISDIR(st.st_mode):
                add_dir(rel, st)
                if rel in SKIP_CONTENT:
                    continue
                walk(rel)
            elif stat.S_ISLNK(st.st_mode):
                target = os.readlink(full)
                if not target.startswith("/") and ".." in target.split("/"):
                    base = posixpath.dirname("/" + rel)
                    target = posixpath.normpath(posixpath.join(base, target))
                    counts["rewritten_symlinks"] += 1
                ti = tarfile.TarInfo(rel)
                ti.type = tarfile.SYMTYPE
                ti.linkname = target
                ti.mode = 0o777
                ti.mtime = int(st.st_mtime)
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = "root"
                tf.addfile(ti)
                counts["symlinks"] += 1
            elif stat.S_ISREG(st.st_mode):
                ti = tarfile.TarInfo(rel)
                ti.type = tarfile.REGTYPE
                ti.mode = stat.S_IMODE(st.st_mode)
                ti.mtime = int(st.st_mtime)
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = "root"
                ti.size = st.st_size
                orig_mode = stat.S_IMODE(st.st_mode)
                touched = False
                try:
                    f = open(full, "rb")
                except PermissionError:
                    os.chmod(full, orig_mode | 0o400)
                    touched = True
                    f = open(full, "rb")
                try:
                    with f:
                        tf.addfile(ti, f)
                finally:
                    if touched:
                        os.chmod(full, orig_mode)
                counts["files"] += 1
                counts["bytes"] += st.st_size
                if counts["files"] % 10000 == 0:
                    print(f"packed {counts['files']} files ({counts['bytes']/1024/1024:.0f} MiB) {time.time()-t0:.0f}s", flush=True)
            else:
                print(f"skipping special file {rel}", flush=True)

    add_dir("", os.stat(src))
    walk("")
    tf.close()
    proc.stdin.close()
    rc = proc.wait()
    if rc != 0:
        raise SystemExit(f"zstd failed {rc}")
    h = hashlib.sha256()
    with open(out, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    report = {
        "src": src,
        "out": out,
        "bytes": os.path.getsize(out),
        "sha256": h.hexdigest(),
        "counts": counts,
        "elapsed_s": round(time.time() - t0, 1),
    }
    os.makedirs(os.path.dirname(args.report), exist_ok=True)
    with open(args.report, "w") as f:
        json.dump(report, f, indent=2)
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
