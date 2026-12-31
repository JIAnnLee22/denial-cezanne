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
    (pkgs.writeShellScriptBin "cezanne-power" ''
      #!/bin/sh
      # Lightweight cezanne power monitor: battery power, capacity, CPU and temps.
      BAT=/sys/class/power_supply/battery
      INTERVAL="''${1:-1}"
      rd() { [ -r "$1" ] && cat "$1" 2>/dev/null || echo -; }
      zone_temp() {
        for z in /sys/class/thermal/thermal_zone*; do
          [ "$(cat "$z/type" 2>/dev/null)" = "$1" ] && { cat "$z/temp"; return; }
        done
        echo -
      }
      trap 'printf "\\033[?25h\\n"; exit 0' INT TERM
      printf '\033[?25l'
      while :; do
        status=$(rd "$BAT/status")
        cap=$(rd "$BAT/capacity")
        volt=$(rd "$BAT/voltage_now")
        cur=$(rd "$BAT/current_now")
        btemp=$(rd "$BAT/temp")
        f0=$(rd /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq)
        f4=$(rd /sys/devices/system/cpu/cpu4/cpufreq/scaling_cur_freq)
        tl=$(zone_temp cpu-little0-thermal)
        tb=$(zone_temp cpu-big1-thermal)
        printf '\033[H\033[2J'
        printf '\033[1mcezanne power\033[0m  %s\n\n' "$(date '+%H:%M:%S')"
        awk -v st="$status" -v cap="$cap" -v v="$volt" -v i="$cur" -v t="$btemp" 'BEGIN {
          if (v ~ /^[0-9]+$/ && i ~ /^-?[0-9]+$/) {
            p = (i < 0 ? -i : i) * v / 1000000000.0
            dir = (i < 0 ? "discharge" : "charge")
            printf "Battery: %s%%  %s  %.0f mV  %.1f mA  %.0f mW (%s)\n", cap, st, v/1000, i/1000, p, dir
          } else {
            printf "Battery: %s%%  %s  (power data unavailable)\n", cap, st
          }
          if (t ~ /^[0-9]+$/) printf "Battery temp: %.1f C\n", t/10
        }'
        printf 'CPU little: %s MHz   big: %s MHz\n' "$((f0/1000))" "$((f4/1000))"
        printf 'Temp: little=%s big=%s\n' "$tl" "$tb"
        printf '\nCtrl-C to quit   refresh: %ss\n' "$INTERVAL"
        sleep "$INTERVAL"
      done
    '')
  ];
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
