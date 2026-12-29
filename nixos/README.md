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
  - `cezanne.modem.enable` (default true): cezanne-modemd, NVRAM import,
    udev rules and patched ModemManager with the mtk-ccmni plugin. The modem
    requires booting from the boot slot (lk loads md1img there).
  - `cezanne-bootok.service` resets the boot-slot shim failed-boot counter.
- `nixosModules.denial-phone` — Denial phone session service:
  - systemd service `denial.service` modeled on the Arch unit
    (`PAMName=login`, `/dev/tty1`, `DENIAL_DRM_DEVICE=/dev/dri/card0`,
    `DENIAL_RENDER_DEVICE=/dev/dri/renderD128`, mobile shell profile, GPU cache,
    RT/CPU settings);
  - writes `/etc/denial/session.conf`;
  - creates the session user (`alarm`, uid/gid 1000) and groups;
  - `services.denial-phone.apps` defaults to `denial-apps`: official Denial
    phone apps (Files, Gallery, Clock, Phone, Sensors) repackaged for NixOS
    with desktop entries, icons, user units and D-Bus services.
- `cezanne.camera.enable` (default true) adds the cezanne camera stack:
  patched libcamera v0.7.2 (simple pipeline + software ISP, libcamerasrc),
  cezanne-photo/cezanne-mono helpers, `/etc/libcamera` tuning files and the
  Snapshot 51.0 cezanne fork. Camera is provided by Snapshot instead of the
  braun-based Denial Camera app, which cezanne does not use.
- `nixosConfigurations.cezanne` — example aarch64 configuration using both
  modules plus `nixos/configuration.nix`.
- `packages.aarch64-linux.cezanne-kernel` — kernel derivation from the
  `cezanne-linux-port` flake input.

## Current limitations / next steps

- **Denial package for aarch64**: upstream `denialwm/denial`'s Nix flake is
  currently `x86_64-linux` only (`dart_shell` / Flutter engine lock).
  `nixos/packages/denial-aarch64.nix` therefore packages the official Denial
  `0.7.10-1` aarch64 Arch Linux ARM release (`denial` +
  `denial-flutter-engine`, fetched pinned from `packages.denialwm.org`), patches
  ELF paths/RPATH for NixOS and wraps `denial-session` with NixOS runtime tools.
  `services.denial-phone.package` defaults to it on `aarch64-linux`, so the
  example configuration now enables the Denial systemd session.
- **Denial source flake**: replace the prebuilt Arch package with a source
  derivation once upstream Denial's flake supports `aarch64-linux` (its
  `dart_shell` target platform and Flutter engine lock still need aarch64
  support).
- **Portal/Xwayland**: the NixOS module enables Xwayland, Polkit, RTKit,
  `hardware.graphics`, D-Bus/systemd user units from the Denial package and a
  basic `xdg-desktop-portal` mapping.
- **Kernel build**: `cezanne-kernel.nix` currently wires the in-tree patches
  and config. The out-of-tree drivers (`linux/drivers/`), MediaTek vendor
  connectivity modules (`drivers/connectivity/`) and the `mkboot-mainline.sh`
  boot image are still built by `cezanne-linux-port/linux/packaging/linux-cezanne`.
  Porting those to NixOS package derivations is the next kernel-side step.
- **Fingerprint**: device-facing Goodix TA/Gatekeeper/fprintd and Denial
  presentation integration live in `packages/cezanne-fp.nix` and
  `docs/fingerprint-bringup.md`; the kernel module and vendor blobs are local
  test inputs for now.
- **Firmware/calibration**: `cezanne.firmwarePackage` must be built locally
  from the phone's stock partitions (never commit vendor blobs); see
  `linux/firmware` in `cezanne-linux-port`.
- **Rootfs/boot image**: NixOS `fileSystems."/"` is set to
  `LABEL=cezanne-root` for a future ext4 rootfs image; the phone still needs
  the LK/shim boot image and partition deployment flow from `cezanne-linux-port`.
- Build on an aarch64 builder or cross builder; the scaffold targets
  `aarch64-linux` and does not use a standard NixOS bootloader for this phone.
