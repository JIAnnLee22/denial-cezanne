{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.cezanne;
  base = ../../linux/system/cezanne-base;

  # Reuse cezanne-base userspace bring-up scripts, with NixOS service PATHs.
  cezanneWifiUp = pkgs.writeShellScriptBin "cezanne-wifi-up"
    (builtins.readFile (base + "/usr/local/bin/cezanne-wifi-up"));
  cezanneBtUp = pkgs.writeShellScriptBin "cezanne-bt-up"
    (builtins.readFile (base + "/usr/local/bin/cezanne-bt-up"));

  servicePath = [
    pkgs.coreutils
    pkgs.util-linux
    pkgs.kmod
    pkgs.gnused
    pkgs.bluez
  ];

  # Denial's optical fingerprint presentation profile for the cezanne panel.
  # The profile must be a root-owned regular file (Denial rejects symlinks),
  # so the activation script installs it instead of environment.etc.
  fingerprintProfile = pkgs.writeText "cezanne-fingerprint.json" (builtins.toJSON {
    sensor = "goodix-gf3658";
    output = "DSI-1";
    panel_name = "xiaomi,j10-38-08-0a";
    panel_width = 1080;
    panel_height = 2400;
    x = 439;
    y = 1732;
    width = 202;
    height = 202;
    max_duration_ms = 3000;
    settle_ms = 100;
    illumination_backend = "panel_fd";
    dim_layer = [
      [ 0 255 ]
      [ 2047 255 ]
    ];
  });
in
{
  options.cezanne = {
    enable = lib.mkEnableOption "Redmi K30 Ultra (cezanne, MT6885) hardware support";

    kernel = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Use the cezanne mainline kernel package instead of the stock Nixpkgs kernel.";
      };
      source = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Path to the cezanne-linux-port kernel source (linux/patches, linux/dts, ...). The flake configuration sets this to its cezanne-linux-port input.";
      };
      package = lib.mkOption {
        type = lib.types.package;
        default = pkgs.callPackage ../packages/cezanne-kernel.nix { kernelSource = cfg.kernel.source; };
        defaultText = lib.literalExpression "pkgs.callPackage ./packages/cezanne-kernel.nix { ... }";
        description = "Kernel package for cezanne. Currently builds the in-tree patches/config; out-of-tree modules and boot image come from cezanne-linux-port packaging.";
      };
    };

    firmwarePackage = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      description = "Local cezanne firmware package (extracted from stock partitions; never commit vendor blobs).";
    };

    wifi.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable MediaTek CONNSYS Wi-Fi bring-up service.";
    };

    bluetooth.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable MediaTek CONNSYS Bluetooth bring-up and BlueZ.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      warnings = lib.optional (cfg.kernel.enable && cfg.kernel.source == null) ''
        cezanne.kernel.source is null: pass the cezanne-linux-port flake input via
        specialArgs or set cezanne.kernel.source manually to use the cezanne kernel.
      '';

      boot.kernelParams = lib.mkDefault [
        "console=tty0"
        "loglevel=8"
        "ignore_loglevel"
        "panic=5"
        "fw_devlink.sync_state=timeout"
        "cma=512M"
        "swiotlb=2048,track_hiwater"
        "dhash_entries=262144"
        "ihash_entries=131072"
      ];

      hardware.enableAllFirmware = lib.mkDefault false;
      networking.networkmanager.enable = lib.mkDefault true;

      environment.etc."NetworkManager/conf.d/50-wake-on-wlan.conf".text =
        builtins.readFile (base + "/etc/NetworkManager/conf.d/50-wake-on-wlan.conf");
      environment.etc."NetworkManager/conf.d/50-wifi-powersave.conf".text =
        builtins.readFile (base + "/etc/NetworkManager/conf.d/50-wifi-powersave.conf");

      environment.systemPackages = [ pkgs.kmod ];

      system.activationScripts.cezanneFingerprint = {
        deps = [ "etc" ];
        text = ''
          install -D -m 0644 -o root -g root ${fingerprintProfile} /etc/denial/fingerprint.json
        '';
      };
    }

    (lib.mkIf (cfg.kernel.enable && cfg.kernel.source != null) {
      boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor cfg.kernel.package);
    })

    (lib.mkIf (cfg.firmwarePackage != null) {
      hardware.firmware = [ cfg.firmwarePackage ];
    })

    (lib.mkIf cfg.wifi.enable {
      systemd.services.cezanne-wifi = {
        description = "Wi-Fi bring-up (MediaTek CONNSYS, cezanne)";
        wantedBy = [ "multi-user.target" ];
        after = [
          "systemd-modules-load.service"
          "systemd-udev-trigger.service"
        ];
        before = [
          "network-pre.target"
          "NetworkManager.service"
          "wpa_supplicant.service"
        ];
        path = servicePath;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "45s";
          ExecStart = "${cezanneWifiUp}/bin/cezanne-wifi-up";
        };
      };
    })

    (lib.mkIf cfg.bluetooth.enable {
      hardware.bluetooth.enable = true;
      systemd.services.cezanne-bt = {
        description = "Bluetooth bring-up (cezanne, MediaTek CONNSYS BT)";
        wantedBy = [
          "multi-user.target"
          "bluetooth.target"
        ];
        after = [
          "cezanne-wifi.service"
          "systemd-modules-load.service"
        ];
        requires = [ "cezanne-wifi.service" ];
        before = [ "bluetooth.service" ];
        path = servicePath;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "30s";
          ExecStart = "${cezanneBtUp}/bin/cezanne-bt-up";
        };
      };
    })
  ]);
}
