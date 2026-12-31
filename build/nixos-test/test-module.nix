{ config, lib, pkgs, ... }:
let
  diagKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPmEQbDdmhsScqfkGKVMFc0AE5sIZAPsBNA2tgXtYURf cezanne-diag";
  alarmHash = "$y$j9T$4VlRbyGksAjxC3yXMCFNG0$uSUh6frFEXxdopzdk9jR/eR5dvw4XNYY33Gy/U0tR45"; # alarm
  prebuiltKernel = pkgs.callPackage ./prebuilt-kernel.nix {
    modulesDir = /home/jiannlee22/Project/linux/denial-cezanne/build/arch/rootfs/usr/lib/modules/7.3.1-cezanne33;
  };
  cezanneFirmware = pkgs.callPackage ./firmware.nix {
    firmwareSrc = /home/jiannlee22/Project/linux/denial-cezanne/build/arch/rootfs/usr/lib/firmware;
  };
  cezanneMesa = pkgs.callPackage ./mesa-cezanne.nix { };
  cezanneFp = pkgs.callPackage ../../nixos/packages/cezanne-fp.nix { };
  base = ../../linux/system/cezanne-base;
  sensorCalScript = pkgs.writeScriptBin "cezanne-sensor-cal" ''
    #!${pkgs.python3}/bin/python3
    ${builtins.concatStringsSep "\n" (builtins.tail (lib.splitString "\n" (builtins.readFile (base + "/usr/local/bin/cezanne-sensor-cal"))))}
  '';
  fprintDbusPolicy = pkgs.writeTextDir "share/dbus-1/system.d/net.reactivated.Fprint.conf" ''
    <!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN"
     "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
    <busconfig>
      <policy user="root">
        <allow own="net.reactivated.Fprint"/>
      </policy>
      <policy context="default">
        <allow send_destination="net.reactivated.Fprint"/>
        <allow receive_sender="net.reactivated.Fprint"/>
      </policy>
    </busconfig>
  '';
in
{
  # Test-only overrides for a first NixOS + Denial boot in RAM.
  cezanne.kernel.package = lib.mkForce prebuiltKernel;
  cezanne.firmwarePackage = lib.mkForce cezanneFirmware;
  cezanne.wifi.enable = lib.mkForce true;
  cezanne.bluetooth.enable = lib.mkForce true;
  cezanne.audio.enable = lib.mkForce true;
  networking.networkmanager.enable = lib.mkForce true;
  networking.useDHCP = lib.mkForce false;
  networking.dhcpcd.enable = lib.mkForce false;
  networking.firewall.enable = lib.mkForce false;
  hardware.firmwareCompression = lib.mkForce "none";
  hardware.sensor.iio.enable = lib.mkDefault true;
  # PipeWire + WirePlumber: Denial native audio and Bluetooth A2DP endpoints.
  services.pipewire = {
    enable = lib.mkForce true;
    alsa.enable = lib.mkForce true;
    pulse.enable = lib.mkForce true;
    wireplumber.enable = lib.mkForce true;
  };
  environment.systemPackages = [ pkgs.wireplumber cezanneFp ];
  environment.etc."NetworkManager/conf.d/99-usb-diag-unmanaged.conf".text = ''
    [keyfile]
    unmanaged-devices=interface-name:usb0
  '';

  # Use the patched Mesa 26.2.6 with Valhall v9 / G77 PanVK support.
  hardware.graphics.package = lib.mkForce cezanneMesa;

  # Physical power key should be handled by Denial, not systemd-logind poweroff.
  services.logind.settings.Login = {
    HandlePowerKey = lib.mkForce "ignore";
    HandlePowerKeyLongPress = lib.mkForce "ignore";
    HandleSuspendKey = lib.mkForce "ignore";
    HandleHibernateKey = lib.mkForce "ignore";
  };

  services.openssh.enable = true;
  services.openssh.settings.PermitRootLogin = "yes";
  services.openssh.settings.PasswordAuthentication = true;
  users.users.root.hashedPassword = lib.mkForce alarmHash;
  users.users.root.openssh.authorizedKeys.keys = lib.mkForce [ diagKey ];
  users.users.alarm.hashedPassword = lib.mkForce alarmHash;
  services.denial-phone.authorizedKeys = lib.mkForce [ diagKey ];
  # Denial Settings runs `sudo -n -- deniald --fingerprint-settings` for
  # fingerprint management (the helper reads the lock PIN over stdin).
  security.sudo.extraRules = [
    {
      users = [ config.services.denial-phone.user ];
      commands = [
        {
          command = "${config.services.denial-phone.package}/bin/deniald --fingerprint-settings";
          options = [ "NOPASSWD" ];
        }
      ];
    }
  ];

  # The RAM boot uses the existing cezanne initramfs (push/switch_root), not the
  # NixOS initrd; avoid requiring generic PC root modules missing from cezanne.
  boot.initrd.includeDefaultModules = lib.mkForce false;
  boot.initrd.availableKernelModules = lib.mkForce [ ];
  boot.initrd.kernelModules = lib.mkForce [ ];
  boot.kernelModules = lib.mkForce [ ];

  # Root filesystem is selected by the thin test module layered on top:
  # ram-rootfs-module.nix for the RAM push flow, persistent-test-module.nix for
  # the ext4 rootfs labeled cezanne-root.

  # USB ACM console for logs/debugging (existing recovery init creates ttyGS0).
  systemd.services.serial-getty-ttyGS0 = {
    wantedBy = [ "getty.target" ];
    after = [
      "dev-ttyGS0.device"
      "systemd-user-sessions.service"
    ];
    bindsTo = [ "dev-ttyGS0.device" ];
    serviceConfig = {
      ExecStart = "-${pkgs.util-linux}/bin/agetty --autologin root --noreset --noclear --keep-baud 115200,38400,9600 - vt100";
      Type = "idle";
      Restart = "always";
      RestartSec = 0;
      UtmpIdentifier = "ttyGS0";
      StandardInput = "tty";
      StandardOutput = "tty";
      TTYPath = "/dev/ttyGS0";
      TTYReset = true;
      TTYVHangup = true;
      SendSIGHUP = true;
    };
  };

  # Restore the diagnostic IPv4/IPv6 address on the USB RNDIS interface.
  systemd.services.usb-diag-ip = {
    description = "Static USB RNDIS diagnostic network";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-udev-trigger.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${pkgs.writeShellScript "usb-diag-ip" ''
        set -e
        ${pkgs.iproute2}/bin/ip link set lo up || true
        IF=
        for d in /sys/class/net/*; do
          n=''${d##*/}
          [ "$n" = lo ] && continue
          case "$n" in usb*|rndis*|enp*|eth*) IF=$n ;; esac
          [ -n "$IF" ] && break
        done
        if [ -z "$IF" ]; then
          for d in /sys/class/net/*; do
            n=''${d##*/}
            [ "$n" = lo ] && continue
            IF=$n
            break
          done
        fi
        if [ -n "$IF" ]; then
          ${pkgs.iproute2}/bin/ip link set "$IF" up || true
          ${pkgs.iproute2}/bin/ip addr replace 172.16.42.1/24 dev "$IF" || true
          ${pkgs.iproute2}/bin/ip -6 addr replace fe80::1/64 dev "$IF" || true
        fi
      ''}";
    };
  };

  environment.etc."machine-id".text = "eed0e3fd7c1f4e67a8e7d6d2c1b0a9f8\n";

  # SCP sensor hub: module load + factory calibration + proximity udev property.
  environment.etc."modules-load.d/cezanne-sensors.conf".text =
    builtins.readFile (base + "/usr/lib/modules-load.d/cezanne-sensors.conf");
  services.udev.extraRules = ''
    SUBSYSTEM=="iio", ATTR{name}=="proximity", ENV{PROXIMITY_NEAR_LEVEL}="1"
  '';
  systemd.services.cezanne-sensor-cal = {
    description = "Load factory sensor calibration into the SCP sensor hub";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-modules-load.service" ];
    before = [ "iio-sensor-proxy.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${sensorCalScript}/bin/cezanne-sensor-cal";
    };
    path = [ pkgs.util-linux pkgs.coreutils ];
  };

  # Fingerprint: Microtrust TEE + Goodix TA + fprintd-compatible daemon.
  boot.kernel.sysctl."kernel.panic_on_rcu_stall" = 1;
  services.dbus.packages = [ fprintDbusPolicy ];
  systemd.services.cezanne-fp-illumination = {
    description = "Load cezanne /dev/fp_illumination support";
    wantedBy = [ "multi-user.target" ];
    before = [ "cezanne-fpd.service" "denial.service" ];
    after = [ "systemd-modules-load.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStartPre = "${pkgs.kmod}/bin/modprobe system_heap";
      ExecStart = "${pkgs.kmod}/bin/insmod ${./fp-illumination/fp_illumination.ko}";
    };
  };
  systemd.services.cezanne-tee-data = {
    description = "Prepare cezanne TEE / Goodix TA storage";
    wantedBy = [ "multi-user.target" ];
    before = [ "cezanne-tee.service" ];
    path = [ pkgs.util-linux pkgs.coreutils ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "cezanne-tee-data" ''
        set -euo pipefail
        ROOT=/var/lib/cezanne-tee
        mkdir -p "$ROOT/vendor/thh/ta" "$ROOT/data/vendor/thh" "$ROOT/data/vendor/goodix/fpdata" "$ROOT/persist"
        cp -a ${./tee-vendor}/thh/. "$ROOT/vendor/thh/"
        cp -a ${./tee-data}/thh/. "$ROOT/data/vendor/thh/"
        chmod -R u+rwX "$ROOT/data/vendor/thh" "$ROOT/data/vendor/goodix/fpdata"
        if [ ! -e "$ROOT/persist/goodix/gf_persist.so" ]; then
          tmp=$(mktemp -d)
          mount -o ro /dev/disk/by-partlabel/persist "$tmp"
          cp -a "$tmp/." "$ROOT/persist/"
          umount "$tmp"
          rmdir "$tmp"
        fi
        chmod 700 "$ROOT"
      '';
    };
  };
  systemd.services.cezanne-tee = {
    description = "Microtrust TEE (cezanne): driver, file and RPMB service";
    wantedBy = [ "multi-user.target" ];
    requires = [ "cezanne-tee-data.service" ];
    after = [ "cezanne-tee-data.service" "systemd-modules-load.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStartPre = pkgs.writeShellScript "load-tee-modules" ''
        set -e
        ${pkgs.kmod}/bin/modprobe goodix_fp
        ${pkgs.kmod}/bin/modprobe cezanne_teei
      '';
      ExecStart = "${cezanneFp}/bin/teei_daemon";
      Restart = "no";
    };
  };
  systemd.services.cezanne-fpd = {
    description = "Fingerprint service (cezanne, fprintd D-Bus API)";
    wantedBy = [ "multi-user.target" ];
    requires = [ "cezanne-tee.service" "cezanne-fp-illumination.service" ];
    after = [ "cezanne-tee.service" "cezanne-fp-illumination.service" ];
    serviceConfig = {
      Type = "dbus";
      BusName = "net.reactivated.Fprint";
      ExecStart = "${cezanneFp}/bin/cezanne-fpd";
      StateDirectory = "cezanne-fpd";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };
}
