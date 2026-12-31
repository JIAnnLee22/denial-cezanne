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
  cezanneWifiBind = pkgs.writeShellScriptBin "cezanne-wifi-bind" ''
    #!/bin/sh
    if [ ! -e /sys/bus/platform/devices/18000000.wifi/driver ]; then
      echo 18000000.wifi > /sys/bus/platform/drivers/mt7921-soc/bind || true
    fi
  '';
  cezanneBtBind = pkgs.writeShellScriptBin "cezanne-bt-bind" ''
    #!/bin/sh
    B=/sys/bus/platform/devices/18800000.bluetooth
    if [ -e "$B/driver" ]; then
      echo 18800000.bluetooth > /sys/bus/platform/drivers/btmtksoc/unbind || true
      sleep 0.2
    fi
    echo 18800000.bluetooth > /sys/bus/platform/drivers/btmtksoc/bind || true
    for i in $(seq 100); do
      S=$(btmgmt --index 0 info 2>/dev/null || true)
      case "$S" in *"current settings:"*powered*) break;; esac
      sleep 0.1
    done
    P=$(mktemp -d)
    ADDR=
    if mount -o ro /dev/disk/by-partlabel/nvdata "$P" 2>/dev/null; then
      ADDR=$(od -An -tx1 -N6 "$P/APCFG/APRDEB/BT_Addr" | tr -s ' ' | sed 's/^ //; s/ /:/g' | tr a-f A-F)
      umount "$P"
    fi
    rmdir "$P" 2>/dev/null || true
    if [ -n "$ADDR" ]; then
      btmgmt --index 0 power off >/dev/null 2>&1 || true
      sleep 0.2
      btmgmt --index 0 public-addr "$ADDR" >/dev/null 2>&1 || true
      sleep 0.2
      btmgmt --index 0 power on >/dev/null 2>&1 || true
    fi
  '';
  cezanneModem = pkgs.callPackage ../packages/cezanne-modem.nix { };
  modemmanagerCezanne = pkgs.callPackage ../packages/modemmanager-cezanne.nix { };
  libcameraCezanne = pkgs.callPackage ../packages/libcamera-cezanne.nix { };
  cezannePhoto = pkgs.callPackage ../packages/cezanne-photo.nix { };
  snapshotCezanne = pkgs.callPackage ../packages/snapshot-cezanne.nix {
    snapshot = pkgs.snapshot;
    libcamera-cezanne = libcameraCezanne;
    cezanne-photo = cezannePhoto;
  };

  servicePath = [
    pkgs.coreutils
    pkgs.util-linux
    pkgs.kmod
    pkgs.gnused
    pkgs.bluez
  ];

  modemStopScript = pkgs.writeShellScript "cezanne-modem-stop" ''
    if [ "$(${pkgs.systemd}/bin/systemctl is-system-running 2>/dev/null || true)" = "stopping" ]; then
      echo 0 > /sys/devices/platform/soc/10209000.modem/boot || true
    fi
  '';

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
  imports = [ ./cezanne-audio.nix ];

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

    modem.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable cezanne modem userspace, NVRAM import and patched ModemManager.";
    };

    camera.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the cezanne camera stack (patched libcamera + Snapshot fork).";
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

      systemd.services.cezanne-bootok = {
        description = "Reset cezanne boot-slot shim failed-boot counter";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-modules-load.service" ];
        path = [ pkgs.kmod pkgs.coreutils ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "10s";
          ExecStart = "${pkgs.writeShellScript "cezanne-bootok" ''
            modprobe cezanne-bootsel 2>/dev/null || true
            echo 1 > /sys/module/cezanne_bootsel/parameters/boot_ok 2>/dev/null || true
          ''}";
        };
      };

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
          ExecStart = "${cezanneWifiBind}/bin/cezanne-wifi-bind";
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
          ExecStart = "${cezanneBtBind}/bin/cezanne-bt-bind";
        };
      };
    })

    (lib.mkIf cfg.camera.enable {
      environment.systemPackages = [ snapshotCezanne ];

      environment.etc = {
        "libcamera/configuration.yaml".text = builtins.readFile (base + "/etc/libcamera/configuration.yaml");
        "libcamera/ipa/simple/hi1337.yaml".text = builtins.readFile (base + "/etc/libcamera/ipa/simple/hi1337.yaml");
        "libcamera/ipa/simple/imx682.yaml".text = builtins.readFile (base + "/etc/libcamera/ipa/simple/imx682.yaml");
        "libcamera/ipa/simple/s5k3t2.yaml".text = builtins.readFile (base + "/etc/libcamera/ipa/simple/s5k3t2.yaml");
        "libcamera/ipa/simple/s5k5e9.yaml".text = builtins.readFile (base + "/etc/libcamera/ipa/simple/s5k5e9.yaml");
        "modules-load.d/cezanne-camera.conf".text = builtins.readFile (base + "/usr/lib/modules-load.d/cezanne-camera.conf");
      };

      services.udev.extraRules = builtins.readFile (base + "/etc/udev/rules.d/62-cezanne-dma-heap.rules");
    })

    (lib.mkIf cfg.modem.enable {
      networking.modemmanager.enable = true;
      networking.modemmanager.package = modemmanagerCezanne;
      services.udev.packages = [ cezanneModem ];

      systemd.services.ModemManager = {
        wantedBy = [ "multi-user.target" ];
        wants = [ "cezanne-modem.service" ];
        after = [ "cezanne-modem.service" ];
      };

      systemd.services.cezanne-modem-nvram = {
        description = "Import modem NVRAM from stock partitions (cezanne)";
        wantedBy = [ "multi-user.target" ];
        before = [ "cezanne-modem.service" ];
        after = [
          "local-fs.target"
          "systemd-udev-trigger.service"
        ];
        path = [
          pkgs.coreutils
          pkgs.util-linux
          pkgs.e2fsprogs
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          TimeoutStartSec = "60s";
          ExecStart = "${cezanneModem}/bin/cezanne-modem-nvram-import";
          StateDirectory = "cezanne-modem";
          StateDirectoryMode = "0700";
        };
      };

      systemd.services.cezanne-modem = {
        description = "Modem services (cezanne: NVRAM file service, RPC, MD boot)";
        wantedBy = [ "multi-user.target" ];
        requires = [ "cezanne-modem-nvram.service" ];
        after = [
          "cezanne-modem-nvram.service"
          "systemd-modules-load.service"
          "systemd-udev-trigger.service"
        ];
        before = [ "ModemManager.service" ];
        path = [
          pkgs.kmod
          pkgs.coreutils
          pkgs.systemd
        ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${cezanneModem}/bin/cezanne-modemd";
          ExecStopPost = "${modemStopScript}";
          Restart = "on-failure";
          RestartSec = "5s";
          RestartPreventExitStatus = 3;
          StateDirectory = "cezanne-modem";
          StateDirectoryMode = "0700";
          RuntimeDirectory = "cezanne-modem";
          RuntimeDirectoryPreserve = "yes";
          ProtectHome = "yes";
          PrivateTmp = "yes";
          NoNewPrivileges = "yes";
          TimeoutStartSec = "30s";
        };
      };
    })
  ]);
}
