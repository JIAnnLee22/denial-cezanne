{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.cezanne.audio;
  base = ../../linux/system/cezanne-base;
  ucmSource = base + "/usr/share/alsa/ucm2";
  cezanneAmpUsecase = pkgs.callPackage ../packages/cezanne-amp-usecase.nix { };

  # alsa-lib points its default UCM2 search path at the upstream
  # alsa-ucm-conf store tree, so merge the cezanne card configuration into a
  # copy of that tree and point ALSA_CONFIG_UCM2 at the merged directory.
  ucm2 = pkgs.runCommand "cezanne-alsa-ucm2" { } ''
    mkdir -p $out/share/alsa
    cp -r ${pkgs.alsa-ucm-conf}/share/alsa/ucm2 $out/share/alsa/ucm2
    chmod -R u+w $out/share/alsa/ucm2
    install -Dm644 ${ucmSource}/conf.d/mt8192_mt6359/cezanne.conf \
      $out/share/alsa/ucm2/conf.d/mt8192_mt6359/cezanne.conf
    install -Dm644 ${ucmSource}/conf.d/mt8192_mt6359/cezanne-HiFi.conf \
      $out/share/alsa/ucm2/conf.d/mt8192_mt6359/cezanne-HiFi.conf
  '';
in
{
  options.cezanne.audio = {
    enable = lib.mkEnableOption "cezanne audio userspace (UCM2 + PipeWire/WirePlumber)";
  };

  config = lib.mkIf cfg.enable {
    services.pipewire = {
      enable = lib.mkDefault true;
      alsa.enable = lib.mkDefault true;
      pulse.enable = lib.mkDefault true;
      wireplumber.enable = lib.mkDefault true;
    };

    environment.etc."alsa/ucm2".source = "${ucm2}/share/alsa/ucm2";
    environment.sessionVariables.ALSA_CONFIG_UCM2 = "/etc/alsa/ucm2";
    systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = "/etc/alsa/ucm2";

    # CS35L41 tuning helper; it expects the DSP firmware and delta files from
    # the local stock firmware package under /run/current-system/firmware/cirrus.
    # TODO: port cezanne-audio-init.service (DSP preload, persist-partition
    # factory calibration and speaker gain setup) once firmware handling is
    # validated on the device.
    environment.systemPackages = [ cezanneAmpUsecase ];
  };
}
