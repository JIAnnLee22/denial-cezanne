#!/usr/bin/env python3
"""Assemble a NixOS test root filesystem tree from the local userns store."""
import os
import shutil
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
BASE = W + "/build/nixos-test/userns-root"
UPPER = BASE + "/store-upper"
ROOT = W + "/build/nixos-test/rootfs"
TOP = open(BASE + "/toplevel.txt").read().strip()

PATCH_MODULES = [
    "extra/wlan_drv_gen4m_6885.ko",
    "extra/mtk_btif.ko",
    "kernel/drivers/media/v4l2-core/videodev.ko",
]


def patch_modules(rootfs):
    import importlib.util
    fix_path = os.path.join(W, "build/nixos-test/fix-connectivity-module.py")
    spec = importlib.util.spec_from_file_location("fix_connectivity_module", fix_path)
    fix = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(fix)
    store = os.path.join(rootfs, "nix", "store")
    done = 0
    for entry in sorted(os.listdir(store)):
        if "linux-cezanne-7.3.1" not in entry:
            continue
        modroot = os.path.join(store, entry, "lib", "modules", "7.3.1-cezanne33")
        if not os.path.isdir(modroot):
            continue
        for rel in PATCH_MODULES:
            path = os.path.join(modroot, rel)
            if not os.path.isfile(path):
                continue
            elf = fix.ELF(path)
            try:
                nblank = fix.fix_blank_section_symbols(elf)
                converted, unknown = fix.fix_none_relocations(elf)
            except Exception as e:
                print(f"module patch skipped {rel}: {e}", flush=True)
                continue
            if unknown:
                print(f"module patch skipped {rel}: {unknown} unknown NONE relocs", flush=True)
                continue
            if not nblank and not converted:
                continue
            mode = os.stat(path).st_mode
            os.chmod(path, mode | 0o200)
            try:
                elf.write(path)
            finally:
                os.chmod(path, mode)
            done += 1
            print(f"patched module {rel}: blank_sections={nblank} none_relocs={converted}", flush=True)
    if done != len(PATCH_MODULES):
        print(f"warning: patched {done}/{len(PATCH_MODULES)} modules", flush=True)


def resolve(store_path):
    name = store_path.split("/nix/store/")[-1]
    for cand in (os.path.join(UPPER, name), store_path):
        if os.path.exists(cand):
            return cand
    raise FileNotFoundError(store_path)


def main():
    paths = [l.strip() for l in open(BASE + "/rootfs-paths.txt") if l.strip()]
    if TOP not in paths:
        paths.append(TOP)
    resolution = {p: resolve(p) for p in paths}
    if os.path.exists(ROOT):
        subprocess.run(["chmod", "-R", "u+w", ROOT], check=False, capture_output=True)
        shutil.rmtree(ROOT)
    os.makedirs(ROOT + "/nix/store", exist_ok=True)
    for i, p in enumerate(paths, 1):
        name = p.split("/nix/store/")[-1]
        dst = ROOT + "/nix/store/" + name
        if os.path.lexists(dst):
            continue
        r = subprocess.run(
            ["cp", "-a", "--reflink=auto", "--no-preserve=ownership", resolution[p], dst],
            capture_output=True,
            text=True,
        )
        if r.returncode != 0:
            raise SystemExit(f"copy failed {p}: {r.stderr[:500]}")
        if i % 100 == 0:
            print(f"copied {i}/{len(paths)} store paths", flush=True)

    for d in [
        "bin", "sbin", "etc", "home", "root", "run", "tmp", "var", "dev", "proc", "sys", "usr",
        "var/tmp", "var/log", "var/lib", "var/cache", "var/empty",
        "nix/var/nix/profiles", "nix/var/nix/gcroots", "lib/modules",
    ]:
        os.makedirs(ROOT + "/" + d, exist_ok=True)
    os.chmod(ROOT + "/root", 0o700)
    os.chmod(ROOT + "/tmp", 0o1777)
    os.chmod(ROOT + "/var/tmp", 0o1777)
    os.chmod(ROOT + "/home", 0o755)
    os.makedirs(ROOT + "/home/alarm", exist_ok=True)
    os.chmod(ROOT + "/home/alarm", 0o700)

    # Minimal rootfs metadata and boot entry.
    os.symlink(TOP + "/prepare-root", ROOT + "/sbin/init")
    os.symlink(TOP, ROOT + "/nix/var/nix/profiles/system")
    os.symlink("system", ROOT + "/nix/var/nix/profiles/default")
    top_dev = os.path.realpath(resolution[TOP])
    # Resolve symlinks inside store tree via the rootfs view (upper/lower mix):
    kernel_modules = os.readlink(resolution[TOP] + "/kernel-modules")
    firmware = os.readlink(resolution[TOP] + "/firmware")
    os.symlink(kernel_modules + "/lib/modules/7.3.1-cezanne33", ROOT + "/lib/modules/7.3.1-cezanne33")
    os.symlink(firmware, ROOT + "/lib/firmware")
    with open(ROOT + "/nixos-rootfs.marker", "w") as f:
        f.write("nixos cezanne test rootfs\n")
    patch_modules(ROOT)
    print(f"rootfs assembled at {ROOT}")


if __name__ == "__main__":
    sys.exit(main())
