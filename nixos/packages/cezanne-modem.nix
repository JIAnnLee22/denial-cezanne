{
  lib,
  stdenv,
  pkg-config,
  glib,
  json-glib,
  alsa-lib,
}:

# Modem userspace for the Redmi K30 Ultra (cezanne): NVRAM file service, RPC,
# MD power/boot control (cezanne-modemd) and call audio (cezanne-speechd).
# The kernel side is cezanne_ccci from cezanne-linux-port.
stdenv.mkDerivation {
  pname = "cezanne-modem";
  version = "1.0";
  src = ../../gnome-apps/cezanne-modem;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    glib
    json-glib
    alsa-lib
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    # NixOS exposes firmware under /run/current-system/firmware, not /usr/lib.
    substituteInPlace cezanne-modemd.c \
      --replace-fail '"/usr/lib/firmware/mediatek/cezanne/"' \
        '"/run/current-system/firmware/mediatek/cezanne/"' \
      --replace-fail '"/sys/devices/platform/cezanne-ccci"' \
        '"/sys/devices/platform/soc/10209000.modem"' \
      --replace-fail '"/sys/module/cezanne_ccci"' \
        '"/sys/bus/platform/drivers/mtk-ccci"'
    substituteInPlace 78-cezanne-modem.rules \
      --replace-fail 'DRIVERS=="cezanne-ccci"' 'DRIVERS=="mtk-ccci"'
    $CC -O2 -Wall -o cezanne-modemd cezanne-modemd.c
    $CC -O2 -Wall -o cezanne-speechd cezanne-speechd.c \
      $(pkg-config --cflags --libs gio-unix-2.0 json-glib-1.0 alsa) -lm
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 cezanne-modemd $out/bin/cezanne-modemd
    install -Dm755 cezanne-speechd $out/bin/cezanne-speechd
    install -Dm755 cezanne-modem-nvram-import $out/bin/cezanne-modem-nvram-import
    install -Dm755 cezanne-sim-watch $out/libexec/cezanne-sim-watch
    install -Dm644 78-cezanne-modem.rules $out/lib/udev/rules.d/78-cezanne-modem.rules
    runHook postInstall
  '';

  meta = {
    description = "Modem file service, RPC, boot and call audio for cezanne (MT6885)";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}
