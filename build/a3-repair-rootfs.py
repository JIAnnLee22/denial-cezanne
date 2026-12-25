#!/usr/bin/env python3
"""Repair files skipped by Alpine busybox tar extraction (symlinks with '..'
and hardlinks) in /newroot via the initramfs TCP shell, then audit counts."""
import socket
import subprocess
import sys
import threading
import time
import tarfile

W = "/home/jiannlee22/Project/linux/denial-cezanne"
ARCHIVE = W + "/artifacts/arch-rootfs-cezanne.tar.zst"
HOST, PORT = "172.16.42.1", 44323


def shq(s):
    return "'" + s.replace("'", "'\"'\"'") + "'"


def collect_archive():
    z = subprocess.Popen(["zstd", "-dc", ARCHIVE], stdout=subprocess.PIPE)
    tf = tarfile.open(fileobj=z.stdout, mode="r|")
    symlinks = []
    hardlinks = []
    for m in tf:
        if m.issym():
            symlinks.append((m.linkname, m.name))
        elif m.islnk():
            hardlinks.append((m.linkname, m.name))
    z.stdout.close()
    z.wait()
    return symlinks, hardlinks


def main():
    t0 = time.time()
    symlinks, hardlinks = collect_archive()
    print(f"archive: {len(symlinks)} symlinks, {len(hardlinks)} hardlinks (scan {time.time()-t0:.1f}s)", flush=True)
    dotdot = [s for s in symlinks if ".." in s[0].split("/")]
    print(f"symlinks with '..' component: {len(dotdot)}", flush=True)

    s = socket.create_connection((HOST, PORT), 5)
    s.settimeout(1.0)
    out = []
    stop = False

    def reader():
        while not stop:
            try:
                d = s.recv(65536)
                if not d:
                    break
                out.append(d)
            except socket.timeout:
                continue
            except OSError:
                break

    th = threading.Thread(target=reader, daemon=True)
    th.start()

    lines = []
    for target, name in symlinks:
        lines.append(f"ln -sfn {shq(target)} {shq('/newroot/' + name)}")
    for target, name in hardlinks:
        # Target is the first archived path; it resolves inside /newroot.
        lines.append(f"ln -f {shq('/newroot/' + target)} {shq('/newroot/' + name)}")
    lines.append("echo __REPAIR_DONE__")
    lines.append("echo -n COUNT_ALL=; busybox find /newroot | wc -l")
    lines.append("echo -n COUNT_LINKS=; busybox find /newroot -type l | wc -l")
    lines.append("echo -n COUNT_FILES=; busybox find /newroot -type f | wc -l")
    lines.append("test -x /newroot/sbin/init && echo INIT_OK || echo INIT_BAD")
    lines.append("test -x /newroot/usr/bin/denial-session && echo DENIAL_OK || echo DENIAL_BAD")
    lines.append("du -sm /newroot")
    lines.append("echo __AUDIT_DONE__")
    payload = ("\n".join(lines) + "\n").encode()
    print(f"sending {len(lines)} repair commands ({len(payload)} bytes)", flush=True)
    # Send in small chunks to avoid overflowing the remote line discipline.
    for i in range(0, len(payload), 32768):
        s.sendall(payload[i:i + 32768])
    # Wait for audit marker (repair may take tens of seconds).
    end = time.time() + 180
    while time.time() < end:
        txt = b"".join(out)
        if b"__AUDIT_DONE__" in txt:
            break
        time.sleep(0.5)
    stop = True
    try:
        s.close()
    except OSError:
        pass
    txt = b"".join(out).decode("utf-8", "replace")
    if "__REPAIR_DONE__" in txt:
        txt = txt.split("__REPAIR_DONE__", 1)[1]
    if "__AUDIT_DONE__" in txt:
        txt = txt.rsplit("__AUDIT_DONE__", 1)[0]
    print("=== remote ===")
    print(txt.strip()[-3000:])
    return 0


if __name__ == "__main__":
    sys.exit(main())
