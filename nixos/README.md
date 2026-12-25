# NixOS + Denial scaffold for cezanne

This directory is the starting point for a NixOS-based Redmi K30 Ultra
(cezanne / MT6885) system with Denial. Kernel and boot-chain code stays in the
separate [`JIAnnLee22/cezanne-linux-port`](https://github.com/JIAnnLee22/cezanne-linux-port)
repository; this repository owns the NixOS hardware/userspace integration.

## Flake outputs

Run from the repository root (`denial-cezanne/`):

- `nixosModules.cezanne` — cezanne hardware module:
  - uses `cezanne-linux-port` kernel source (patches/config) via
    `cezanne.kernel.source`; the scaffold builds the in-tree patched kernel
    with `pkgs.linuxManualConfig` (`nixos/packages/cezanne-kernel.nix`);
  - optional `cezanne.firmwarePackage`
  - NetworkManager Wi-Fi/Bluetooth bring-up services (ported from
    `linux/system/cezanne-base`)
- `nixosModules.denial-phone` — Denial phone session service:
  - systemd service `denial.service` modeled on the Arch unit
    (`PAMName=login`, `/dev/tty1`, `DENIAL_DRM_DEVICE=/dev/dri/card0`,
    `DENIAL_RENDER_DEVICE=/dev/dri/renderD128`, mobile shell profile, GPU cache,
    RT/CPU settings);
  - writes `/etc/denial/session.conf`;
  - creates the session user (`alarm`, uid/gid 1000) and groups.
- `nixosConfigurations.cezanne` — example aarch64 configuration using both
  modules plus `nixos/configuration.nix`.
- `packages.aarch64-linux.cezanne-kernel` — kernel derivation from the
  `cezanne-linux-port` flake input.

## Current limitations / next steps

- **Denial package for aarch64**: upstream `denialwm/denial`'s Nix flake is
  currently `x86_64-linux` only (`dart_shell` / Flutter engine lock).
  `services.denial-phone.package` is therefore left `null` with a warning in
  the example configuration; supply an aarch64 Denial package (a patched
  Denial flake or cross-built package) to enable the systemd session.
- **Kernel build**: `cezanne-kernel.nix` currently wires the in-tree patches
  and config. The out-of-tree drivers (`linux/drivers/`), MediaTek vendor
  connectivity modules (`drivers/connectivity/`) and the `mkboot-mainline.sh`
  boot image are still built by `cezanne-linux-port/linux/packaging/linux-cezanne`.
  Porting those to NixOS package derivations is the next kernel-side step.
- **Firmware/calibration**: `cezanne.firmwarePackage` must be built locally
  from the phone's stock partitions (never commit vendor blobs); see
  `linux/firmware` in `cezanne-linux-port`.
- **Rootfs/boot image**: NixOS `fileSystems."/"` is set to
  `LABEL=cezanne-root` for a future ext4 rootfs image; the phone still needs
  the LK/shim boot image and partition deployment flow from `cezanne-linux-port`.
- Build on an aarch64 builder or cross builder; the scaffold targets
  `aarch64-linux` and does not use a standard NixOS bootloader for this phone.
