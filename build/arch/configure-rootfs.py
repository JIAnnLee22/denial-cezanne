#!/usr/bin/env python3
import os

ROOT = "/home/jiannlee22/Project/linux/denial-cezanne/build/arch/rootfs"


def edit_group():
    p = os.path.join(ROOT, "etc/group")
    lines = open(p).read().splitlines()
    want = {"wheel", "audio", "input", "render", "video"}
    out = []
    for l in lines:
        parts = l.split(":")
        if len(parts) >= 4 and parts[0] in want:
            members = [m for m in parts[3].split(",") if m]
            if "alarm" not in members:
                members.append("alarm")
            parts[3] = ",".join(members)
            l = ":".join(parts)
        out.append(l)
    open(p, "w").write("\n".join(out) + "\n")
    print("groups updated")


def append_session_conf():
    p = os.path.join(ROOT, "etc/denial/session.conf")
    t = open(p).read()
    add = []
    for line in [
        "DENIAL_DRM_DEVICE=/dev/dri/card0",
        "DENIAL_RENDER_DEVICE=/dev/dri/renderD128",
        "DENIAL_SHELL_PROFILE=mobile",
        "DENIAL_DISPLAY_WAIT=30",
    ]:
        if line not in t:
            add.append(line)
    if add:
        t = t.rstrip("\n") + "\n\n# cezanne (MT6885) display=mediatek-drm, render=panfrost\n" + "\n".join(add) + "\n"
        open(p, "w").write(t)
        print("session.conf appended:", add)
    else:
        print("session.conf already configured")


def enable_systemd_units():
    wants = os.path.join(ROOT, "etc/systemd/system/multi-user.target.wants")
    os.makedirs(wants, exist_ok=True)
    units = [
        "denial.service",
        "sshd.service",
        "NetworkManager.service",
        "systemd-resolved.service",
        "systemd-timesyncd.service",
        "upower.service",
        "bluetooth.service",
        "polkit.service",
        "seatd.service",
    ]
    for u in units:
        if u == "denial.service":
            target = "/etc/systemd/system/denial.service"
            if not os.path.exists(os.path.join(ROOT, "etc/systemd/system/denial.service")):
                continue
        else:
            if not os.path.exists(os.path.join(ROOT, "usr/lib/systemd/system", u)):
                print("skip missing unit", u)
                continue
            target = "/usr/lib/systemd/system/" + u
        link = os.path.join(wants, u)
        if not os.path.islink(link):
            os.symlink(target, link)
            print("enabled", u)


def enable_user_units():
    for tdir, unit, target in [
        ("sockets.target.wants", "pipewire.socket", "/usr/lib/systemd/user/pipewire.socket"),
        ("sockets.target.wants", "pipewire-pulse.socket", "/usr/lib/systemd/user/pipewire-pulse.socket"),
        ("default.target.wants", "wireplumber.service", "/usr/lib/systemd/user/wireplumber.service"),
    ]:
        if not os.path.exists(os.path.join(ROOT, target.lstrip("/"))):
            print("skip missing user unit", unit)
            continue
        d = os.path.join(ROOT, "etc/systemd/user", tdir)
        os.makedirs(d, exist_ok=True)
        link = os.path.join(d, unit)
        if not os.path.islink(link):
            os.symlink(target, link)
            print("enabled user unit", unit)


def hostname():
    open(os.path.join(ROOT, "etc/hostname"), "w").write("cezanne\n")
    print("hostname set")


if __name__ == "__main__":
    edit_group()
    append_session_conf()
    enable_systemd_units()
    enable_user_units()
    hostname()
