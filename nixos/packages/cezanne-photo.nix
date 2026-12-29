{
  lib,
  stdenv,
  pkg-config,
  opencv,
  exiv2,
}:

# cezanne camera helpers used by the Snapshot fork: cezanne-mono (mono sensor
# stream / exposure brackets) and cezanne-photo (HDR, portrait, low-light,
# denoise, upscaling).
stdenv.mkDerivation {
  pname = "cezanne-photo";
  version = "1.0";
  src = ../../gnome-apps/cezanne-photo;

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    opencv
    exiv2
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    $CC -O2 -Wall -o cezanne-mono cezanne-mono.c -lm
    $CXX -O2 -std=c++20 -Wall -o cezanne-photo cezanne-photo.cpp \
      $(pkg-config --cflags --libs opencv4) -lexiv2
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 cezanne-mono $out/bin/cezanne-mono
    install -Dm755 cezanne-photo $out/bin/cezanne-photo
    runHook postInstall
  '';

  meta = {
    description = "Redmi K30 Ultra camera picture helpers for Snapshot";
    license = lib.licenses.gpl2Plus;
    platforms = [ "aarch64-linux" ];
  };
}
