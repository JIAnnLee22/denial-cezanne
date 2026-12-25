{
  config,
  lib,
  pkgs,
  ...
}:
{
  system.stateVersion = "26.05";
  networking.hostName = "cezanne";
  networking.networkmanager.enable = true;
  services.openssh.enable = true;

  fileSystems."/" = {
    device = "/dev/disk/by-label/cezanne-root";
    fsType = "ext4";
    options = [
      "defaults"
      "noatime"
    ];
  };
  fileSystems."/tmp" = {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "defaults"
      "nosuid"
      "nodev"
      "size=1G"
    ];
  };
  swapDevices = [ ];

  # The phone kernel/boot image is packed for LK/shim by cezanne-linux-port;
  # NixOS's generic boot loaders are not used on this target.
  boot.loader.grub.enable = lib.mkForce false;
  boot.loader.systemd-boot.enable = lib.mkForce false;

  cezanne.enable = true;
  # Firmware/calibration is extracted from the phone's own stock partitions;
  # supply a local package here when available, never commit vendor blobs.
  cezanne.firmwarePackage = null;

  services.denial-phone = {
    enable = true;
    # package = <aarch64 Denial package>;  # upstream Denial flake is x86_64-only
    authorizedKeys = [ ];
  };

  environment.systemPackages = with pkgs; [
    vim
    kitty
  ];
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
