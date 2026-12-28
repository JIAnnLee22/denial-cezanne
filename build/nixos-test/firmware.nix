{
  stdenvNoCC,
  firmwareSrc,
}:
stdenvNoCC.mkDerivation {
  pname = "cezanne-firmware";
  version = "from-stock-rootfs";
  dontConfigure = true;
  dontBuild = true;
  unpackPhase = ''
    runHook preUnpack
    runHook postUnpack
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/firmware"
    cp -a --no-preserve=ownership ${firmwareSrc}/. "$out/lib/firmware/"
    runHook postInstall
  '';
  meta.platforms = [ "aarch64-linux" ];
}
