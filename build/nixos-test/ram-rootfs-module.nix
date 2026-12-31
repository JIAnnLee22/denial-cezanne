{ lib, ... }:
{
  # RAM tmpfs rootfs for the push-rootfs test flow: do not ask systemd/fsck
  # to mount an ext4 root by label.
  fileSystems."/" = lib.mkForce {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "rw"
      "size=5G"
    ];
  };
}
