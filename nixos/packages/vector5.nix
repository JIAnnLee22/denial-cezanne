{
  lib,
  stdenvNoCC,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  python3Packages,
  zstd,
  atk,
  alsa-lib,
  cairo,
  dbus,
  ffmpeg,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libglvnd,
  libpulseaudio,
  libxkbcommon,
  pango,
  pipewire,
  vulkan-loader,
  wayland,
  xorg,
}:
let
  runtimePackages = [
    atk
    alsa-lib
    cairo
    dbus
    ffmpeg
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libgbm
    libglvnd
    libpulseaudio
    libxkbcommon
    pango
    pipewire
    vulkan-loader
    wayland
    xorg.libX11
    xorg.libXcomposite
    xorg.libXcursor
    xorg.libXdamage
    xorg.libXext
    xorg.libXfixes
    xorg.libXi
    xorg.libXrandr
    xorg.libXrender
    xorg.libxcb
  ];
  runtimeLibs = map lib.getLib runtimePackages;
  runtimeLibPath = lib.makeLibraryPath runtimeLibs;
  autoPatchelfPythonPath =
    lib.makeSearchPathOutput "lib" python3Packages.python.sitePackages [
      python3Packages.pyelftools
    ];
in
stdenvNoCC.mkDerivation {
  pname = "vector5";
  version = "2026.12.29.r46";

  # Vector5 browser (Firefox engine) from the signed aarch64 Denial phone repo.
  src = fetchurl {
    url = "https://packages.denialwm.org/phone/aarch64/vector5-2026.12.29.r46-2-aarch64.pkg.tar.zst";
    hash = "sha256-46xKlrxeyE+ep0pyTSwXH7rn9VvaS1gRE5gYKrQRwqI=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
    zstd
  ];
  autoPatchelfIgnoreMissingDeps = [ "ld-linux-aarch64.so.1" ];
  buildInputs = runtimeLibs ++ [ (lib.getLib stdenv.cc.cc) ];
  appendRunpaths = [ runtimeLibPath ];

  dontConfigure = true;
  dontBuild = true;
  dontPatchShebangs = true;
  dontFixup = false;

  unpackPhase = ''
    runHook preUnpack
    mkdir unpacked
    ${zstd}/bin/zstd -dc "$src" | tar -xf - -C unpacked
    runHook postUnpack
  '';
  sourceRoot = "unpacked";

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a usr/. $out/
    runHook postInstall
  '';

  postFixup = ''
    export PYTHONPATH="${autoPatchelfPythonPath}''${PYTHONPATH:+:$PYTHONPATH}"

    substituteInPlace $out/share/applications/org.denialwm.Vector5.desktop \
      --replace-fail "/usr/lib/vector5/" "$out/lib/vector5/"

    while IFS= read -r -d $'\0' f; do
      patchelf --remove-needed ld-linux-aarch64.so.1 "$f" 2>/dev/null || true
    done < <(find "$out/lib/vector5" -type f -print0)
  '';

  meta = {
    description = "Vector5 web browser (Firefox engine) for Denial";
    homepage = "https://github.com/denialwm/denial-apps";
    license = with lib.licenses; [
      gpl3Plus
      mpl20
    ];
    platforms = [ "aarch64-linux" ];
  };
}
