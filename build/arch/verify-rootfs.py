#!/usr/bin/env python3
"""Offline verification of the cezanne Arch Linux ARM + Denial rootfs."""
import hashlib
import json
import os
import struct
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
ROOT = os.path.join(W, "build/arch/rootfs")
REPORT = os.path.join(W, "logs/arch-rootfs-verify.json")

checks = []


def check(name, ok, detail=""):
    checks.append({"name": name, "ok": bool(ok), "detail": str(detail)})
    print(("PASS " if ok else "FAIL ") + name + (" :: " + str(detail) if detail else ""))


def path(rel):
    return os.path.join(ROOT, rel)


def exists(rel):
    return os.path.lexists(path(rel))


def read_text(rel):
    with open(path(rel), "r", encoding="utf-8", errors="replace") as f:
        return f.read()


def is_aarch64_elf(rel):
    p = path(rel)
    if not os.path.isfile(p):
        return False, "missing"
    with open(p, "rb") as f:
        head = f.read(20)
    if len(head) < 20 or head[:4] != b"\x7fELF":
        return False, "not ELF"
    e_machine = struct.unpack_from("<H", head, 18)[0]
    return e_machine == 183, f"e_machine={e_machine}"


def needed_libs(rel):
    p = path(rel)
    if not os.path.isfile(p):
        return []
    try:
        out = subprocess.check_output(["readelf", "-d", p], text=True, stderr=subprocess.DEVNULL)
    except Exception:
        return []
    libs = []
    for line in out.splitlines():
        if "(NEEDED)" in line and "[" in line and "]" in line:
            libs.append(line.split("[", 1)[1].split("]", 1)[0])
    return libs


# --- Denial installation ---
for rel in [
    "usr/bin/denial-session",
    "usr/bin/deniald",
    "usr/bin/denialctl",
    "usr/bin/denial-portal",
    "usr/bin/denial-settings",
    "usr/bin/denial-polkit-agent",
    "usr/lib/denial/flutter/lib/libflutter_engine.so",
    "usr/lib/denial/flutter/lib/libapp.so",
    "usr/lib/denial/flutter/data/icudtl.dat",
    "usr/share/denial/flutter-engine/ENGINE_REVISION",
]:
    check("file:" + rel, os.path.isfile(path(rel)))

for rel in ["usr/bin/deniald", "usr/lib/denial/flutter/lib/libflutter_engine.so"]:
    ok, det = is_aarch64_elf(rel)
    check("aarch64-elf:" + rel, ok, det)
check("script:usr/bin/denial-session", read_text("usr/bin/denial-session").startswith("#!/usr/bin/env bash")
      and os.access(path("usr/bin/denial-session"), os.X_OK))
check("user-unit:denial-session.target", os.path.isfile(path("usr/lib/systemd/user/denial-session.target")))
check("dbus-service:denial-portal", os.path.isfile(path("usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service")))

# --- patched Mesa 26.2.6 for Mali-G77 ---
mesa_files = [
    "usr/lib/libgallium-26.2.6.so",
    "usr/lib/libEGL_mesa.so.0.0.0",
    "usr/lib/libGLX_mesa.so.0.0.0",
    "usr/lib/libgbm.so.1.0.0",
    "usr/lib/libvulkan_panfrost.so",
    "usr/lib/gbm/dri_gbm.so",
    "usr/lib/dri/libdril_dri.so",
]
for rel in mesa_files:
    ok, det = is_aarch64_elf(rel)
    check("aarch64-elf:" + rel, ok, det)

check("symlink:usr/lib/dri/panfrost_dri.so", os.path.islink(path("usr/lib/dri/panfrost_dri.so"))
      and os.readlink(path("usr/lib/dri/panfrost_dri.so")) == "libdril_dri.so")
libgallium = open(path("usr/lib/libgallium-26.2.6.so"), "rb").read()
check("mesa:panfrost-g77-model-in-libgallium", b'G77' in libgallium and b'panfrost' in libgallium)
for rel in mesa_files:
    libs = needed_libs(rel)
    missing = [l for l in libs if not os.path.exists(path("usr/lib") + "/" + l)]
    check("needed-libs:" + rel, not missing, "missing=" + ",".join(missing) if missing else str(len(libs)) + " libs")
    raw = open(path(rel), "rb").read()
    check("no-nix-path:" + rel, b"/nix/store" not in raw)

egl_json_path = "usr/share/glvnd/egl_vendor.d/50_mesa.json"
egl_json = json.loads(read_text(egl_json_path)) if exists(egl_json_path) else {}
egl_lib = egl_json.get("ICD", {}).get("library_path", "")
check("egl-vendor-json", bool(egl_lib) and
      os.path.exists(path("usr/lib") + "/" + os.path.basename(egl_lib) if not egl_lib.startswith("/") else path(egl_lib.lstrip("/"))),
      egl_lib)
vulkan_json_path = "usr/share/vulkan/icd.d/panfrost_icd.aarch64.json"
vk_json = json.loads(read_text(vulkan_json_path)) if exists(vulkan_json_path) else {}
vk_lib = vk_json.get("ICD", {}).get("library_path", "")
check("vulkan-panfrost-json", vk_lib == "/usr/lib/libvulkan_panfrost.so" and os.path.isfile(path("usr/lib/libvulkan_panfrost.so")), vk_lib)

# --- cezanne kernel + firmware ---
for rel in [
    "usr/lib/modules/7.3.1-cezanne33/Image",
    "usr/lib/modules/7.3.1-cezanne33/modules.dep",
    "usr/lib/firmware/WIFI_RAM_CODE_soc3_0_1_1.bin",
    "usr/lib/firmware/mediatek/mt6885/scp.img",
    "usr/lib/firmware/cirrus/cs35l41-dsp1-spk-prot-cezanne-top.wmfw",
    "usr/lib/firmware/cirrus/cs35l41-dsp1-spk-prot-cezanne-bottom.wmfw",
    "usr/lib/firmware/mediatek/cezanne/gnss-l1.bin",
]:
    check("file:" + rel, os.path.isfile(path(rel)))

img = path("usr/lib/modules/7.3.1-cezanne33/Image")
check("kernel-image-size", os.path.isfile(img) and os.path.getsize(img) == 32438784,
      os.path.getsize(img) if os.path.isfile(img) else "missing")
fw_count = sum(len(fn) for _, _, fn in os.walk(path("usr/lib/firmware")))
check("firmware-file-count", fw_count >= 175, fw_count)

# --- session / systemd / user config ---
sess = read_text("etc/denial/session.conf")
for line in [
    "DENIAL_DRM_DEVICE=/dev/dri/card0",
    "DENIAL_RENDER_DEVICE=/dev/dri/renderD128",
    "DENIAL_SHELL_PROFILE=mobile",
    "DENIAL_DISPLAY_WAIT=30",
]:
    check("session.conf:" + line, any(l.strip() == line for l in sess.splitlines()))

user_unit = read_text("etc/systemd/system/denial.service.d/user.conf")
for line in ["User=alarm", "Group=alarm", "SupplementaryGroups=video render input audio wheel"]:
    check("denial-user.conf:" + line, line in user_unit)

for rel in [
    "etc/systemd/system/denial.service",
    "etc/systemd/system/multi-user.target.wants/denial.service",
    "etc/systemd/system/multi-user.target.wants/cezanne-usb-diag.service",
    "etc/systemd/system/multi-user.target.wants/sshd.service",
    "etc/systemd/system/multi-user.target.wants/NetworkManager.service",
    "etc/systemd/system/denial.service.d/user.conf",
    "etc/pam.d/login",
]:
    check("exists:" + rel, exists(rel))

check("networkd-masked", os.path.islink(path("etc/systemd/system/systemd-networkd.service"))
      and os.readlink(path("etc/systemd/system/systemd-networkd.service")) == "/dev/null")
group = read_text("etc/group")
for grp in ["wheel", "audio", "input", "render", "video"]:
    found = False
    for line in group.splitlines():
        parts = line.split(":")
        if len(parts) >= 4 and parts[0] == grp and "alarm" in parts[3].split(","):
            found = True
    check("alarm-group:" + grp, found)

check("fstab-root", "LABEL=cezanne-root / ext4" in read_text("etc/fstab"))
mid = read_text("etc/machine-id").strip()
check("machine-id", len(mid) == 32 and all(c in "0123456789abcdef" for c in mid), mid)
check("hostname", read_text("etc/hostname").strip() == "cezanne")
check("sshd-host-keys", len([f for f in os.listdir(path("etc/ssh")) if f.startswith("ssh_host_") and f.endswith("_key")]) >= 4)

# --- WiFi/BT and cellular userspace ---
for rel in [
    "usr/local/bin/cezanne-wifi-up",
    "usr/local/bin/cezanne-bt-up",
    "etc/systemd/system/cezanne-wifi.service",
    "etc/systemd/system/cezanne-bt.service",
    "etc/systemd/system/multi-user.target.wants/cezanne-wifi.service",
    "etc/systemd/system/multi-user.target.wants/cezanne-bt.service",
    "etc/systemd/system/multi-user.target.wants/bluetooth.service",
    "usr/lib/systemd/system/bluetooth.service",
    "usr/lib/bluetooth/bluetoothd",
    "etc/modprobe.d/cezanne-gps.conf",
    "etc/NetworkManager/conf.d/50-wake-on-wlan.conf",
    "etc/NetworkManager/conf.d/50-wifi-powersave.conf",
    "usr/bin/cezanne-modemd",
    "usr/bin/cezanne-speechd",
    "usr/bin/cezanne-modem-nvram-import",
    "usr/bin/ModemManager",
    "usr/bin/mmcli",
    "usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so",
    "usr/lib/udev/rules.d/77-mm-mtk-ccmni.rules",
    "usr/lib/udev/rules.d/78-cezanne-modem.rules",
    "usr/lib/systemd/system/cezanne-modem.service",
    "usr/lib/systemd/system/cezanne-modem-nvram.service",
    "usr/lib/systemd/system/ModemManager.service",
    "etc/systemd/system/multi-user.target.wants/cezanne-modem.service",
    "etc/systemd/system/multi-user.target.wants/cezanne-modem-nvram.service",
    "etc/systemd/system/multi-user.target.wants/ModemManager.service",
    "usr/lib/modules/7.3.1-cezanne33/extra/conninfra.ko",
    "usr/lib/modules/7.3.1-cezanne33/extra/wmt_chrdev_wifi_connac2.ko",
    "usr/lib/modules/7.3.1-cezanne33/extra/wlan_drv_gen4m_6885.ko",
    "usr/lib/modules/7.3.1-cezanne33/extra/bt_drv_6885.ko",
    "usr/lib/modules/7.3.1-cezanne33/extra/modem/cezanne_ccci.ko",
]:
    check("net-file:" + rel, os.path.lexists(path(rel)))

for rel in ["usr/bin/cezanne-modemd", "usr/bin/cezanne-speechd", "usr/bin/ModemManager", "usr/bin/mmcli",
            "usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so"]:
    ok, det = is_aarch64_elf(rel)
    check("aarch64-elf:" + rel, ok, det)

for rel in ["usr/local/bin/cezanne-wifi-up", "usr/local/bin/cezanne-bt-up", "usr/bin/cezanne-modem-nvram-import"]:
    r = subprocess.run(["bash", "-n", path(rel)], capture_output=True, text=True)
    check("shell-syntax:" + rel, r.returncode == 0, r.stderr.strip()[:120])
    check("executable:" + rel, os.access(path(rel), os.X_OK))

plugin = open(path("usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so"), "rb").read() if exists("usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so") else b""
check("modemmanager:mtk-ccmni-plugin", b"mtk-ccmni" in plugin)
for rel in ["usr/bin/cezanne-modemd", "usr/bin/cezanne-speechd", "usr/bin/ModemManager", "usr/bin/mmcli",
            "usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so", "usr/lib/libmm-glib.so.0.11.0"]:
    libs = needed_libs(rel)
    missing = [l for l in libs if not os.path.exists(path("usr/lib") + "/" + l)]
    check("needed-libs:" + rel, not missing, "missing=" + ",".join(missing) if missing else str(len(libs)) + " libs")

# --- package metadata ---
local = path("var/lib/pacman/local")
installed = {d.rsplit("-", 2)[0]: d for d in os.listdir(local) if os.path.isdir(os.path.join(local, d))}
for pkg in ["denial", "denial-flutter-engine", "llvm-libs", "spirv-tools", "spirv-llvm-translator", "systemd", "glibc", "mesa", "vulkan-panfrost", "pipewire", "wireplumber", "networkmanager", "openssh", "sudo", "bluez", "bluez-utils", "modemmanager", "libmbim", "libqmi", "libqrtr-glib", "ppp"]:
    check("pkg:" + pkg, pkg in installed, installed.get(pkg, "missing"))
check("pkg-not-installed:linux-aarch64", "linux-aarch64" not in installed)
check("pkg-not-installed:clang", "clang" not in installed)
check("pkg-not-installed:default-usb-only", "cezanne-base" not in installed)
check("no-nix-dir", not os.path.exists(path("nix")))

passed = sum(1 for c in checks if c["ok"])
total = len(checks)
result = {"ok": passed == total, "passed": passed, "total": total, "checks": checks}
os.makedirs(os.path.dirname(REPORT), exist_ok=True)
with open(REPORT, "w") as f:
    json.dump(result, f, indent=2)
print(f"RESULT ok={result['ok']} {passed}/{total}")
sys.exit(0 if result["ok"] else 1)
