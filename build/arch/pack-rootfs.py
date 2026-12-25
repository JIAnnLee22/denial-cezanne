#!/usr/bin/env python3
"""Pack a root filesystem tree into a tar.zst with deterministic numeric ownership.

Usage:
  pack-rootfs.py [--src DIR] [--out FILE] [--home-alarm] [--report FILE]
"""
import argparse
import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
import tarfile
import time

DEFAULT_W = "/home/jiannlee22/Project/linux/denial-cezanne"
SKIP_CONTENT = {"dev", "proc", "sys", "run", "tmp", "nix"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=os.path.join(DEFAULT_W, "build/arch/rootfs"))
    ap.add_argument("--out", default=os.path.join(DEFAULT_W, "artifacts/arch-rootfs-cezanne.tar.zst"))
    ap.add_argument("--home-alarm", action="store_true")
    ap.add_argument("--report", default=os.path.join(DEFAULT_W, "logs/arch-rootfs-pack.json"))
    ap.add_argument("--level", type=int, default=6)
    args = ap.parse_args()

    src = os.path.abspath(args.src)
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    if os.path.exists(out):
        os.remove(out)

    zstd = shutil.which("zstd") or "/run/current-system/sw/bin/zstd"
    if not os.path.exists(zstd):
        raise SystemExit("zstd not found")

    counts = {"dirs": 0, "files": 0, "symlinks": 0, "hardlinks": 0, "other": 0, "bytes": 0}
    seen_inodes = {}
    t0 = time.time()

    proc = subprocess.Popen([zstd, "-T0", f"-{args.level}", "-q", "-o", out], stdin=subprocess.PIPE)
    tf = tarfile.open(fileobj=proc.stdin, mode="w|", format=tarfile.PAX_FORMAT)

    def owner_for(rel):
        if args.home_alarm and (rel == "home/alarm" or rel.startswith("home/alarm/")):
            return 1000, 1000, "alarm", "alarm"
        return 0, 0, "root", "root"

    def add_dir_entry(rel, st):
        ti = tarfile.TarInfo(rel if rel else ".")
        ti.type = tarfile.DIRTYPE
        ti.mode = stat.S_IMODE(st.st_mode)
        ti.mtime = int(st.st_mtime)
        ti.uid, ti.gid, ti.uname, ti.gname = owner_for(rel)
        tf.addfile(ti)
        counts["dirs"] += 1

    root_st = os.stat(src)
    add_dir_entry("", root_st)

    def walk(rel_dir):
        full_dir = os.path.join(src, rel_dir) if rel_dir else src
        entries = sorted(os.listdir(full_dir))
        for name in entries:
            rel = f"{rel_dir}/{name}" if rel_dir else name
            full = os.path.join(src, rel)
            st = os.lstat(full)
            if stat.S_ISDIR(st.st_mode):
                add_dir_entry(rel, st)
                if rel in SKIP_CONTENT:
                    continue
                walk(rel)
            elif stat.S_ISLNK(st.st_mode):
                ti = tarfile.TarInfo(rel)
                ti.type = tarfile.SYMTYPE
                ti.linkname = os.readlink(full)
                ti.mode = 0o777
                ti.mtime = int(st.st_mtime)
                ti.uid, ti.gid, ti.uname, ti.gname = owner_for(rel)
                tf.addfile(ti)
                counts["symlinks"] += 1
            elif stat.S_ISREG(st.st_mode):
                ti = tarfile.TarInfo(rel)
                ti.mode = stat.S_IMODE(st.st_mode)
                ti.mtime = int(st.st_mtime)
                ti.uid, ti.gid, ti.uname, ti.gname = owner_for(rel)
                key = (st.st_dev, st.st_ino)
                if st.st_nlink > 1 and key in seen_inodes:
                    ti.type = tarfile.LNKTYPE
                    ti.linkname = seen_inodes[key]
                    tf.addfile(ti)
                    counts["hardlinks"] += 1
                    continue
                if st.st_nlink > 1:
                    seen_inodes[key] = rel
                ti.type = tarfile.REGTYPE
                ti.size = st.st_size
                orig_mode = stat.S_IMODE(st.st_mode)
                mode_touched = False
                try:
                    f = open(full, "rb")
                except PermissionError:
                    os.chmod(full, orig_mode | 0o400)
                    mode_touched = True
                    f = open(full, "rb")
                try:
                    with f:
                        tf.addfile(ti, f)
                finally:
                    if mode_touched:
                        os.chmod(full, orig_mode)
                counts["files"] += 1
                counts["bytes"] += st.st_size
                if counts["files"] % 10000 == 0:
                    print(f"packed {counts['files']} files ({counts['bytes']/1024/1024:.0f} MiB) in {time.time()-t0:.0f}s", flush=True)
            else:
                counts["other"] += 1
                print(f"skipping special file: {rel} mode={oct(st.st_mode)}", flush=True)

    walk("")
    tf.close()
    proc.stdin.close()
    rc = proc.wait()
    if rc != 0:
        raise SystemExit(f"zstd failed with {rc}")

    h = hashlib.sha256()
    with open(out, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    sha = h.hexdigest()
    size = os.path.getsize(out)
    report = {
        "src": src,
        "out": out,
        "bytes": size,
        "sha256": sha,
        "counts": counts,
        "elapsed_s": round(time.time() - t0, 1),
        "uid_map": {"home/alarm": "1000:1000"} if args.home_alarm else {},
        "all_other_owners": "0:0",
    }
    os.makedirs(os.path.dirname(args.report), exist_ok=True)
    with open(args.report, "w") as f:
        json.dump(report, f, indent=2)
    print(json.dumps(report, indent=2))
    print(f"RESULT {out} {size} bytes sha256={sha}")


if __name__ == "__main__":
    main()
