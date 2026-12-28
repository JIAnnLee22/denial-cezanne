{ lib, stdenv, pkg-config, glib, json-glib, wayland }:

stdenv.mkDerivation {
  pname = "cezanne-fp";
  version = "1.0";
  src = ../../gnome-apps/cezanne-fp;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [ glib json-glib wayland ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -o teei_daemon teei_daemon.c -lpthread
    $CC -O2 -Wall -Wno-format-truncation -o gfctl gfctl.c gatekeeper.c
    $CC -O2 -Wall -o cezanne-fpd cezanne-fpd.c gatekeeper.c \
      $(pkg-config --cflags --libs gio-2.0 json-glib-1.0)
    $CC -O2 -Wall -o fpdbus fpdbus.c \
      $(pkg-config --cflags --libs gio-2.0)
    $CC -O2 -Wall -o fod-present fod-present.c \
      denial-fingerprint-protocol.c linux-dmabuf-protocol.c \
      $(pkg-config --cflags --libs wayland-client)
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 teei_daemon $out/bin/teei_daemon
    install -Dm755 gfctl $out/bin/gfctl
    install -Dm755 cezanne-fpd $out/bin/cezanne-fpd
    install -Dm755 fpdbus $out/bin/fpdbus
    install -Dm755 fod-present $out/bin/fod-present
    runHook postInstall
  '';

  meta = {
    description = "Fingerprint (TEE service + fprintd-compatible daemon) for cezanne";
    license = lib.licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
  };
}
