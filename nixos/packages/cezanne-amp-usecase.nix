{
  lib,
  stdenv,
  pkg-config,
  alsa-lib,
}:

# CS35L41 fast use-case tuning helper for cezanne (MT6885). The DSP
# firmware/calibration files remain part of the local firmware package
# (extracted from stock partitions); none are embedded in this derivation.
stdenv.mkDerivation {
  pname = "cezanne-amp-usecase";
  version = "1.0";
  src = ../../linux/system/cezanne-base/c;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ alsa-lib ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    # NixOS exposes firmware under /run/current-system/firmware, not /usr/lib.
    # Keep hw:cezanne as the default card, but allow an override for bring-up.
    substituteInPlace cezanne-amp-usecase.c \
      --replace-fail '"/usr/lib/firmware/cirrus"' \
        '"/run/current-system/firmware/cirrus"' \
      --replace-fail 'snd_ctl_open(&ctl, CARD, 0)' \
        'snd_ctl_open(&ctl, (getenv("CEZANNE_AUDIO_CARD") ? getenv("CEZANNE_AUDIO_CARD") : CARD), 0)' \
      --replace-fail 'die("cannot open", CARD, err)' \
        'die("cannot open", (getenv("CEZANNE_AUDIO_CARD") ? getenv("CEZANNE_AUDIO_CARD") : CARD), err)'
    $CC -O2 -Wall -o cezanne-amp-usecase cezanne-amp-usecase.c \
      $(pkg-config --cflags --libs alsa)
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 cezanne-amp-usecase $out/bin/cezanne-amp-usecase
    runHook postInstall
  '';

  meta = {
    description = "CS35L41 fast use-case tuning helper for cezanne (MT6885)";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
  };
}
