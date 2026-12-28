#!/usr/bin/env python3
"""Copy cached aarch64 store paths into the overlay upper store as user-owned
copies so emulated builders see mapped root ownership (allows cp -a)."""
import json
import os
import subprocess
import sys

W = "/home/jiannlee22/Project/linux/denial-cezanne"
BASE = W + "/build/nixos-test/userns-root"
UPPER = BASE + "/store-upper"


def main():
    dp = subprocess.check_output(
        ["nix", "eval", "--impure", "--raw", "--expr", "(import ./build/nixos-test/expr.nix).drvPath"],
        cwd=W,
        text=True,
    ).strip()
    print("toplevel drv:", dp)
    closure = subprocess.check_output(["nix-store", "-qR", dp], text=True).splitlines()
    drvs = [p for p in closure if p.endswith(".drv")]
    srcs = [p for p in closure if not p.endswith(".drv") and os.path.exists(p)]
    print(f"closure entries={len(closure)} drvs={len(drvs)} srcs={len(srcs)}")
    paths = set(srcs)
    # Resolve all output paths of every derivation in the closure in batches.
    for i in range(0, len(drvs), 100):
        batch = drvs[i : i + 100]
        j = json.loads(subprocess.check_output(["nix", "derivation", "show", *batch], text=True))
        for d in j["derivations"].values():
            for out in d.get("outputs", {}).values():
                p = out.get("path")
                if p:
                    paths.add("/nix/store/" + p)
    existing = [p for p in sorted(paths) if os.path.exists(p)]
    print(f"outputs/src paths={len(paths)} existing in host store={len(existing)}")
    copied = skipped = 0
    for p in existing:
        name = os.path.basename(p)
        if name.endswith(".lock"):
            continue
        dst = os.path.join(UPPER, name)
        if os.path.lexists(dst):
            skipped += 1
            continue
        if not os.path.exists(dst):
            r = subprocess.run(
                ["cp", "-a", "--reflink=auto", "--no-preserve=ownership", p, dst],
                capture_output=True,
                text=True,
            )
            if r.returncode != 0:
                print(f"COPY FAIL {name}: {r.stderr[:300]}", flush=True)
                continue
            # Host-created upper files are owned by the invoking user; inside the
            # userns they appear owned by root. Ensure store files are read-only.
            subprocess.run(["chmod", "-R", "a-w", dst], check=False, capture_output=True)
            copied += 1
            if copied % 50 == 0:
                print(f"copied {copied} paths...", flush=True)
    print(f"copied={copied} skipped={skipped}")


if __name__ == "__main__":
    sys.exit(main())
