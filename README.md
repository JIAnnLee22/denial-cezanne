# denial-cezanne

Denial + Arch Linux ARM userspace work for the Redmi K30 Ultra (cezanne, MT6885),
plus the desktop/userspace parts split out from the original
`DrShadow34/cezanne-linux-port` repository.

Kernel and boot-chain code lives in the separate repository
[`JIAnnLee22/cezanne-linux-port`](https://github.com/JIAnnLee22/cezanne-linux-port).

## Repository layout

- `docs/` — device baseline, build/deployment notes, test plans and results
- `build/` (selected scripts tracked) — Arch rootfs build, Denial test and device helpers
- `manifest.lock` — locked sources and build artifacts
- `DENIAL-CEZANNE-REQUIREMENTS.md` — port requirements/plan
- Split from the original cezanne-linux-port userspace work:
  - `gnome-apps/`, `gnome-extensions/`, `shell/`
  - `software-patches/`
  - `linux/system/cezanne-base/`
  - `linux/boot/installer/`
  - `SHELL.md`, `GAMES.md`, images and logos
- Upstream original port README: `docs/upstream-cezanne-linux-port-README.md`

## NixOS + Denial

`flake.nix` + `nixos/` contain the starting NixOS integration scaffold:
- `nixosModules.cezanne` (cezanne hardware, custom kernel from `cezanne-linux-port`, Wi-Fi/BT services, Denial fingerprint profile)
- `nixos/packages/cezanne-fp.nix` (TEE/Goodix/Gatekeeper fingerprint daemon and Denial optical presentation helper; see `docs/fingerprint-bringup.md`)
- `nixosModules.denial-phone` (Denial phone systemd session service)
- `nixosConfigurations.cezanne`, `packages.aarch64-linux.cezanne-kernel` and
  `packages.aarch64-linux.denial` (official Denial aarch64 release packaged
  for NixOS; used by default by `denial-phone` on aarch64)

See `nixos/README.md` for current limitations (upstream Denial's source flake is
still x86_64-only; we currently consume the official aarch64 Arch Linux ARM
release) and build notes.

Stock firmware/calibration backups, build caches, logs and artifacts are ignored
and remain local only.

## Kernel/boot repository

The kernel patches, DTS, out-of-tree drivers, boot shim/mkboot scripts,
kernel packaging and firmware extraction scripts are kept in:
<https://github.com/JIAnnLee22/cezanne-linux-port>
