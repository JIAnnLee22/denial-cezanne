# cezanne fingerprint bring-up (NixOS)

Device-specific Goodix GF3658 under-display fingerprint stack for the Redmi
K30 Ultra (cezanne), with the Microtrust TEE (`cezanne-teei` driver,
`teei_daemon`) and Denial's existing optical presentation protocol.

## Components

- `gnome-apps/cezanne-fp/teei_daemon.c` — TEE file/RPMB service; loads the
  Goodix TA and the Gatekeeper/Keymaster TAs (`c1882f2d...`, `c09c9c5d...`).
- `gnome-apps/cezanne-fp/gatekeeper.c` — minimal Gatekeeper TA client
  (`/dev/isee_tee0`): enrolls a credential and signs a Goodix challenge into a
  69-byte HAT.
- `gnome-apps/cezanne-fp/cezanne-fpd.c` — fprintd D-Bus service
  (`net.reactivated.Fprint`): verification, Gatekeeper-HAT enrollment,
  `EnrollStatus` progress, `prints.json` mapping and helper lifecycle.
- `gnome-apps/cezanne-fp/fod-present.c` — privileged Wayland client for
  Denial's `denial_fingerprint_v1` protocol: presents a 202×202 transparent
  DMA-BUF with a white circular illumination spot, passes
  `/dev/fp_illumination` to Denial and waits for `ready` before capture.
- `build/nixos-test/fp-illumination/fp_illumination.c` — `/dev/fp_illumination`
  character device (0600) toggling the j10 panel's sysfs `hbm` 2/0.
- `nixos/modules/cezanne.nix` — installs `/etc/denial/fingerprint.json` as a
  root-owned regular file (Denial rejects symlinks): DSI-1, 1080×2400,
  sensor rect `(439,1732,202,202)`, `panel_fd` backend, opaque black
  `dim_layer`, `settle_ms=100`.

## Enrollment protocol

1. `1000/2` Goodix preEnroll returns an 8-byte challenge.
2. Gatekeeper TA `gk_enroll` + `gk_verify(challenge)` returns the 69-byte HAT.
3. `1000/3` enrollStart receives the HAT at payload `+0x21`; the TA accepts it.
4. Per touch: Helper presents the white circle; Denial dims the screen and
   enables `/dev/fp_illumination`; after `ready`, `1002/9`, `1002/3`,
   `1002/101`, `1001/1` enroll a captured image; `1001/27` commits/removes
   partial images; `1001/22`/`1000/9`/`1001/27`/`1000/5` finish enrollment.
5. Templates are written through `teei_daemon`'s TEE VFS into
   `/var/lib/cezanne-tee/data/vendor/thh/8888c03f.../finger_*.so`.

## Known limitations

- The test rootfs is RAM-backed: newly enrolled templates, `prints.json` and
  the Denial lock PIN are lost on reboot until persistent storage is implemented.
- `fp_illumination.ko` is currently built out-of-tree against the prebuilt
  kernel and loaded by `cezanne-fp-illumination.service`; upstreaming the
  `/dev/fp_illumination` support into the panel driver is future work.
