#!/usr/bin/env python3
"""Offline verification of built artifacts (no phone access, no package install)."""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
import tempfile

W = "/home/jiannlee22/Project/linux/denial-cezanne"
PKGS = os.path.join(W, "artifacts/packages")
OUT = os.path.join(W, "logs/a1-verify.json")
VERIFY_DIR = os.path.join(W, "build/verify")

def sha256_file(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()

result = {"packages": {}, "kernel": {}, "firmware": {}, "checks": []}
os.makedirs(VERIFY_DIR, exist_ok=True)

for name in sorted(os.listdir(PKGS)):
    p = os.path.join(PKGS, name)
    if not name.endswith(".pkg.tar.xz"):
        continue
    result["packages"][name] = {
        "bytes": os.path.getsize(p),
        "sha256": sha256_file(p),
    }

fw = next((n for n in result["packages"] if n.startswith("cezanne-firmware-")), None)
ker = next((n for n in result["packages"] if n.startswith("linux-cezanne-")), None)

if fw:
    fp = os.path.join(PKGS, fw)
    with tarfile.open(fp, "r:xz") as t:
        names = [(m.name[2:] if m.name.startswith("./") else m.name) for m in t.getmembers() if m.isfile()]
    fwfiles = [n for n in names if n.startswith("usr/lib/firmware/")]
    result["firmware"] = {
        "file_count": len(fwfiles),
        "has_install_script": any(n == ".INSTALL" for n in names),
        "required_present": all(
            f"usr/lib/firmware/{x}" in fwfiles
            for x in [
                "WIFI_RAM_CODE_soc3_0_1_1.bin",
                "cirrus/cs35l41-dsp1-spk-prot-cezanne-bottom.bin",
                "cirrus/cs35l41-dsp1-spk-prot-cezanne-top.bin",
                "mediatek/mt6885/scp.img",
                "mediatek/cezanne/gnss-l1.bin",
                "mediatek/cezanne/gnss-l5.bin",
                "mediatek/cezanne/mdota/MTK_MD_OTA_CONFIG.ini",
            ]
        ),
    }
    result["checks"].append(("firmware_package", bool(fwfiles) and not result["firmware"]["has_install_script"] and result["firmware"]["required_present"]))

if ker:
    kp = os.path.join(PKGS, ker)
    rel = "7.3.1-cezanne33"
    modprefix = f"usr/lib/modules/{rel}/"
    with tarfile.open(kp, "r:xz") as t:
        members = {(m.name[2:] if m.name.startswith("./") else m.name): m for m in t.getmembers() if m.isfile()}
        names = sorted(members)
        result["kernel"]["file_count"] = len(names)
        result["kernel"]["has_install_script"] = ".INSTALL" in names
        result["kernel"]["has_flash_hook"] = "usr/share/libalpm/hooks/90-cezanne-boot.hook" in names
        result["kernel"]["has_flash_tool"] = "usr/lib/cezanne/cezanne-flash-boot" in names
        mods = [n for n in names if n.endswith(".ko")]
        result["kernel"]["module_count"] = len(mods)
        # key files
        for want in [
            "usr/lib/cezanne/boot.img",
            f"{modprefix}Image",
            f"{modprefix}cezanne.dtb",
            f"{modprefix}extra/apu/cezanne-apu.ko",
        ]:
            result["kernel"][f"has_{want.replace('/', '_')}"] = want in names
        # extract boot + Image + dtb for inspection
        ex = os.path.join(VERIFY_DIR, "pkg")
        if os.path.isdir(ex):
            shutil.rmtree(ex)
        os.makedirs(ex)
        for want, dest in [
            ("usr/lib/cezanne/boot.img", "boot.img"),
            (f"{modprefix}Image", "Image"),
            (f"{modprefix}cezanne.dtb", "cezanne.dtb"),
        ]:
            if want in members:
                data = t.extractfile(members[want]).read()
                open(os.path.join(ex, dest), "wb").write(data)
        # search kernel version string
        img = open(os.path.join(ex, "Image"), "rb").read() if os.path.exists(os.path.join(ex, "Image")) else b""
        result["kernel"]["image_bytes"] = len(img)
        result["kernel"]["image_has_version"] = b"7.3.1-cezanne33" in img
        # pick a module and check vermagic
        modpath = None
        for n in mods:
            if "extra/" in n:
                modpath = n
                break
        if modpath is None and mods:
            modpath = mods[0]
        if modpath:
            mdata = t.extractfile(members[modpath]).read()
            result["kernel"]["sample_module"] = modpath
            result["kernel"]["sample_module_has_vermagic"] = b"vermagic=7.3.1-cezanne33" in mdata
        # check module path samples from modules.map
        mmap = os.path.join(W, "src/cezanne-linux-port/linux/packaging/linux-cezanne/modules.map")
        missing = []
        with open(mmap) as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                dst, src = line.split(None, 1)
                if src.startswith("src/out-mainline/"):
                    base = os.path.basename(src)
                    if not any(n.startswith(modprefix + "kernel/") and n.endswith("/" + base) for n in names):
                        missing.append(dst + " (in-tree)")
                elif modprefix + dst not in names:
                    missing.append(dst)
        result["kernel"]["modules_map_missing"] = missing[:20]
        result["kernel"]["modules_map_missing_count"] = len(missing)
        # boot.img inspection
        boot = os.path.join(ex, "boot.img")
        if os.path.exists(boot):
            result["kernel"]["boot_img_bytes"] = os.path.getsize(boot)
            result["kernel"]["boot_img_sha256"] = sha256_file(boot)
            ub = os.path.join(VERIFY_DIR, "boot-unpacked")
            if os.path.isdir(ub):
                shutil.rmtree(ub)
            os.makedirs(ub)
            r = subprocess.run(
                ["unpack_bootimg", "--boot_img", boot, "--out", ub],
                capture_output=True, text=True,
            )
            open(os.path.join(VERIFY_DIR, "boot-unpack.txt"), "w").write(r.stdout + r.stderr)
            result["kernel"]["boot_unpack_rc"] = r.returncode
            avb = subprocess.run(
                ["avbtool", "info_image", "--image", boot],
                capture_output=True, text=True,
            )
            open(os.path.join(VERIFY_DIR, "boot-avb.txt"), "w").write(avb.stdout + avb.stderr)
            result["kernel"]["boot_avb_rc"] = avb.returncode
            result["kernel"]["boot_avb_algorithm_none"] = "Algorithm:                NONE" in avb.stdout
            # stock dtb section must be preserved unchanged
            stock_dtb = os.path.join(W, "build/stock-unpacked/dtb")
            new_dtb = os.path.join(ub, "dtb")
            if os.path.exists(stock_dtb) and os.path.exists(new_dtb):
                result["kernel"]["stock_dtb_preserved"] = sha256_file(stock_dtb) == sha256_file(new_dtb)
            # arm64 Linux Image header: magic "ARM\x64" at offset 0x38 (raw Image, not ELF)
            if img:
                result["kernel"]["image_is_aarch64_elf"] = img[56:60] == b"ARM\x64"
        # dtb magic
        dtbp = os.path.join(ex, "cezanne.dtb")
        if os.path.exists(dtbp):
            d = open(dtbp, "rb").read(8)
            result["kernel"]["dtb_magic_ok"] = d[:4] == bytes.fromhex("d00dfeed")
            result["kernel"]["dtb_bytes"] = os.path.getsize(dtbp)

    k = result["kernel"]
    checks = [
        ("kernel_package_has_content", k.get("file_count", 0) > 100),
        ("kernel_has_image_dtb", os.path.exists(os.path.join(VERIFY_DIR, "pkg/Image")) and os.path.exists(os.path.join(VERIFY_DIR, "pkg/cezanne.dtb"))),
        ("kernel_version_in_image", bool(k.get("image_has_version"))),
        ("kernel_module_vermagic", bool(k.get("sample_module_has_vermagic"))),
        ("kernel_modules_map_complete", k.get("modules_map_missing_count", 1) == 0),
        ("boot_img_size_64MiB", k.get("boot_img_bytes") == 67108864),
        ("boot_unpack_ok", k.get("boot_unpack_rc") == 0),
        ("boot_avb_ok", k.get("boot_avb_rc") == 0 and bool(k.get("boot_avb_algorithm_none"))),
        ("boot_stock_dtb_preserved", bool(k.get("stock_dtb_preserved"))),
        ("image_is_aarch64_elf", bool(k.get("image_is_aarch64_elf"))),
        ("dtb_magic", bool(k.get("dtb_magic_ok"))),
        ("hook_present_but_not_run", bool(k.get("has_flash_hook")) and bool(k.get("has_flash_tool"))),
    ]
    result["checks"].extend(checks)

result["ok"] = all(ok for _, ok in result["checks"])
with open(OUT, "w") as f:
    json.dump(result, f, indent=2)
print(json.dumps(result, indent=2))
sys.exit(0 if result["ok"] else 1)
