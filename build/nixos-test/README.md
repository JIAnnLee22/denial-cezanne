# NixOS test pipeline for cezanne

This directory holds the local real-device NixOS + Denial test image pipeline.
Some inputs are intentionally not tracked in git:

- `rootfs/`, `userns-root/` — assembled rootfs and local Nix store overlay
- `tee-vendor/`, `tee-data/` — Goodix/Gatekeeper TA blobs and TEE storage
  extracted from the phone's own partitions (never publish vendor blobs)
- `../arch/rootfs/` — prebuilt Arch kernel modules/firmware reference tree
- `build/diag/ssh/` — device SSH key
- `artifacts/` — generated push images and rootfs tarballs

## Build pipeline

From the repository root:

```sh
bash build/nixos-test/userns.sh nix --store local build --no-link \
  --print-out-paths -f build/nixos-test/expr.nix
bash build/nixos-test/userns.sh bash build/nixos-test/collect-closure.sh
python3 build/nixos-test/build-rootfs.py
bash build/nixos-test/userns.sh bash build/nixos-test/run-activation.sh
python3 build/nixos-test/pack-rootfs.py
bash build/nixos-test/build-push-image.sh
bash build/nixos-test/build-boot-image.sh  # boot-slot image with MIUI fallback
bash build/nixos-test/run.sh start   # or push-rootfs.sh from recovery
```

The `fp_illumination.ko` module is an out-of-tree module built against the
`cezanne-linux-port` 7.3.1-cezanne33 build tree; see
`build/nixos-test/fp-illumination/build.sh`.

`test-module.nix` is the test-only NixOS configuration layered over the flake's
cezanne configuration (RAM rootfs, prebuilt kernel/firmware/Mesa, Wi-Fi,
Bluetooth/PipeWire, sensors, TEE and fingerprint services).
