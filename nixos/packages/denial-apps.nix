{
  lib,
  stdenvNoCC,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  python3Packages,
  zstd,
  libdrm,
  libglvnd,
  vulkan-loader,
  libgbm,
  libinput,
  seatd,
  libxkbcommon,
  pam,
  libpulseaudio,
  fontconfig,
  wayland,
  ddcutil,
  glib,
  ffmpeg,
  pipewire,
  dbus,
}:
let
  runtimeLibs = [
    libdrm
    libglvnd
    vulkan-loader
    libgbm
    libinput
    seatd
    libxkbcommon
    pam
    libpulseaudio
    fontconfig
    wayland
    ddcutil
    glib
    ffmpeg
    pipewire
    dbus
  ];
  runtimeLibPath = lib.makeLibraryPath runtimeLibs;
  # Same reason as denial-aarch64.nix: qemu-user replaces /proc/self/exe.
  autoPatchelfPythonPath =
    lib.makeSearchPathOutput "lib" python3Packages.python.sitePackages [
      python3Packages.pyelftools
    ];
  pkg = name: hash: fetchurl {
    url = "https://packages.denialwm.org/phone/aarch64/denial-app-${name}-2026.12.25.r329-1-aarch64.pkg.tar.zst";
    inherit hash;
  };
in
stdenvNoCC.mkDerivation {
  pname = "denial-apps";
  version = "2026.12.25.r329";

  # Denial's own phone apps from the signed aarch64 phone repository:
  # Files, Gallery, Clock (+ RTC wake helper), Camera, Phone (calls/messages)
  # and Sensors. They are repackaged for NixOS like the Denial runtime.
  srcs = [
    (pkg "files" "sha256-tvnWZYd76u5rEihn1bMiAC5L9b5bKoSSqCRJXdPnsks=")
    (pkg "gallery" "sha256-l5iYzqzIrYe3ZnmzALS8PUhtV/W1w6cziatSEec9vPk=")
    (pkg "clock" "sha256-F6pAIuuldr68BL3lVj4H4oe3lBnyzB9tTgZyIXycCOk=")
    (pkg "camera" "sha256-hLsc57zBCd+LaMEFh7j8upV8EQB59T5TEb8kQMcS7aI=")
    (pkg "phone" "sha256-YmnGnYhMEThIVBDEIfjkNGb0hVj4mGys4G3V5b2gxN0=")
    (pkg "sensors" "sha256-LMHXVBRdwoNBvxXKWxsC/dXVt5lTZ8KCF6aMoJwzOPA=")
  ];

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
    for src in $srcs; do
      ${zstd}/bin/zstd -dc "$src" | tar -xf - -C unpacked
    done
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

    # Rewrite Arch package paths (/usr/lib/denial-apps) to this store path.
    for f in $out/share/applications/*.desktop; do
      [ -f "$f" ] && substituteInPlace "$f" \
        --replace-fail "/usr/lib/denial-apps/" "$out/lib/denial-apps/"
    done
    for f in \
      $out/lib/systemd/system/*.service \
      $out/lib/systemd/user/*.service \
      $out/share/dbus-1/services/*.service \
      $out/share/dbus-1/system-services/*.service; do
      [ -f "$f" ] && substituteInPlace "$f" \
        --replace-fail "/usr/lib/denial-apps/" "$out/lib/denial-apps/"
    done

    for f in $out/lib/denial-apps/*; do
      if [ -f "$f" ] && [ ! -L "$f" ]; then
        patchelf --remove-needed ld-linux-aarch64.so.1 "$f" 2>/dev/null || true
      fi
    done
  '';

  meta = {
    description = "Denial phone companion apps (Files, Gallery, Clock, Camera, Phone, Sensors)";
    homepage = "https://github.com/denialwm/denial-apps";
    license = with lib.licenses; [
      gpl3Plus
      asl20
      cc-by-sa-40
    ];
    platforms = [ "aarch64-linux" ];
  };
}
