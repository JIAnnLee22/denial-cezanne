# Offline aarch64 Mesa 26.2.6 + cezanne G77/PanVK patches 0001-0018.
# Adds a patch to cross GCC's libgomp configure to disable -Werror
# (GCC 16 libgomp target.c format-truncation false positive under fortify).
let
  flake = builtins.getFlake "nixpkgs";
  pkgs = import flake { system = "x86_64-linux"; };
  lib = pkgs.lib;

  cross = pkgs.pkgsCross.aarch64-multiplatform.extend (final: prev: {
    gcc-unwrapped = prev.gcc-unwrapped.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace libgomp/configure --replace-fail \
          'if test "x$enable_werror" != "xno"' \
          'if test "x$enable_werror" = "xyes"'
      '';
    });
  });

  patchDir = ../src/cezanne-linux-port/software-patches/mesa;
  patchNames = builtins.filter
    (n: builtins.match "00[0-9][0-9]-.*\\.patch" n != null)
    (builtins.attrNames (builtins.readDir patchDir));
  patches = map (n: patchDir + "/${n}") (lib.sort (a: b: a < b) patchNames);

  mesaSrc = pkgs.fetchurl {
    url = "https://archive.mesa3d.org/mesa-26.2.6.tar.xz";
    hash = "sha256-uUNrPhqL52+9SCPciE+QWWq3xqxeGGejBeZv/M+zGpI=";
  };
in
(cross.mesa.override {
  galliumDrivers = [ "panfrost" "llvmpipe" "softpipe" "zink" ];
  vulkanDrivers = [ "panfrost" "swrast" ];
  vulkanLayers = [ "device-select" "overlay" "screenshot" "anti-lag" "vram-report-limit" ];
}).overrideAttrs (old: {
  version = "26.2.6";
  src = mesaSrc;
  patches = (old.patches or [ ]) ++ patches;
  postPatch = ''
    patchShebangs .
  '';
})
