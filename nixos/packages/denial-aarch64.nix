{
  lib,
  stdenvNoCC,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  patchelf,
  makeWrapper,
  zstd,
  bash,
  coreutils,
  systemd,
  xwayland,
  polkit,
  util-linux,
  glib,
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
  python3Packages,
  ...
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
    polkit
    glib
    systemd
    wayland
    ddcutil
  ];
  runtimeLibPath = lib.makeLibraryPath runtimeLibs;
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    systemd
    xwayland
    polkit
    util-linux
    glib
  ];
  # Ensure auto-patchelf's Python finds pyelftools even when /proc/self/exe
  # points at a qemu-user wrapper instead of the wrapped environment.
  autoPatchelfPythonPath =
    lib.makeSearchPathOutput "lib" python3Packages.python.sitePackages [ python3Packages.pyelftools ];
in
stdenvNoCC.mkDerivation {
  pname = "denial";
  version = "0.7.10";

  # Official Denial aarch64 release packages. Upstream Denial's Nix flake is
  # currently x86_64-linux only; these are the same signed Arch Linux ARM
  # packages used by the cezanne Arch rootfs. Replace this with a source
  # derivation when Denial's flake gains aarch64 support.
  src = fetchurl {
    url = "https://packages.denialwm.org/arch/aarch64/denial-0.7.10-1-aarch64.pkg.tar.zst";
    hash = "sha256-UKr5/Li1bxlgqM8nmKcSajnUKD3o4APcEeI2Wnm1RdE=";
  };
  engine = fetchurl {
    url = "https://packages.denialwm.org/arch/aarch64/denial-flutter-engine-1%3A0.7.10-1-aarch64.pkg.tar.zst";
    hash = "sha256-kIdzztm69R+1VdXxvNiUWIyZ3p+h8fZBWlDNaTGtBf8=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
    makeWrapper
    zstd
  ];
  autoPatchelfIgnoreMissingDeps = [ "ld-linux-aarch64.so.1" ];
  buildInputs = runtimeLibs ++ [ (lib.getLib stdenv.cc.cc) ];
  appendRunpaths = [ runtimeLibPath ];

  dontConfigure = true;
  dontBuild = true;

  unpackPhase = ''
    runHook preUnpack
    mkdir unpacked
    ${zstd}/bin/zstd -dc "$src" | tar -xf - -C unpacked
    ${zstd}/bin/zstd -dc "$engine" | tar -xf - -C unpacked
    runHook postUnpack
  '';
  sourceRoot = "unpacked";

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -a usr/. $out/
    if [ -d etc ]; then
      mkdir -p $out/etc
      cp -a etc/. $out/etc/
    fi
    runHook postInstall
  '';

  postFixup = ''
    export PYTHONPATH="${autoPatchelfPythonPath}''${PYTHONPATH:+:$PYTHONPATH}"
    patchShebangs $out/bin || true
    patchShebangs \
      $out/lib/denial/denial-protect-session \
      $out/lib/elogind \
      $out/lib/systemd || true

    # Rewrite Arch package prefixes (/usr/...) to store paths; NixOS has no /usr.
    substituteInPlace "$out/lib/systemd/system/denial-protect@.service" \
      --replace-fail "/bin/sh /usr/lib/denial/denial-protect-session" \
        "${bash}/bin/bash $out/lib/denial/denial-protect-session" \
      --replace-fail "[Service]" "[Service]
Environment=\"PATH=${runtimePath}\""
    substituteInPlace "$out/lib/systemd/user/denial-portal.service" \
      --replace-fail "/usr/bin/denial-portal" "$out/bin/denial-portal"
    substituteInPlace "$out/lib/systemd/user/denial-polkit-agent.service" \
      --replace-fail "/usr/bin/denial-polkit-agent" "$out/bin/denial-polkit-agent"
    substituteInPlace "$out/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service" \
      --replace-fail "/usr/bin/denial-portal" "$out/bin/denial-portal"
    for desktop in \
      "$out/share/applications/org.denialwm.Settings.desktop" \
      "$out/share/applications/org.denialwm.Welcome.desktop"; do
      [ -f "$desktop" ] && substituteInPlace "$desktop" \
        --replace-fail "/usr/lib/denial-apps/settings" "$out/lib/denial-apps/settings"
    done
    [ -f "$out/share/wayland-sessions/denial.desktop" ] && substituteInPlace "$out/share/wayland-sessions/denial.desktop" \
      --replace-fail "/usr/bin/denial-session" "$out/bin/denial-session"

    # The launcher resolves tools such as systemctl/Xwayland through PATH.
    if [ -f "$out/bin/denial-session" ] && [ ! -L "$out/bin/denial-session" ]; then
      wrapProgram "$out/bin/denial-session" --prefix PATH : ${runtimePath}
    fi

    # Loaded with dlopen by deniald/Flutter; autoPatchelf appends
    # appendRunpaths (the runtime libs) after resolving NEEDED entries.
    for f in \
      "$out/bin/deniald" \
      "$out/bin/denial-portal" \
      "$out/bin/denialctl" \
      "$out/bin/denial-polkit-agent" \
      "$out/bin/denial-settings" \
      "$out/lib/denial-apps/settings" \
      "$out/lib/denial-apps/polkit" \
      "$out/lib/denial/flutter/lib/libflutter_engine.so"; do
      if [ -f "$f" ] && [ ! -L "$f" ]; then
        patchelf --remove-needed ld-linux-aarch64.so.1 "$f" 2>/dev/null || true
      fi
    done
  '';

  meta = {
    description = "Denial aarch64 runtime (official Arch Linux ARM release packages)";
    homepage = "https://github.com/denialwm/denial";
    license = lib.licenses.gpl3Plus;
    mainProgram = "denial-session";
    platforms = [ "aarch64-linux" ];
  };
}
