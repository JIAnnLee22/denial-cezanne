# Offline aarch64 build of Mesa 26.2.6 + cezanne G77/PanVK patches 0001-0018
# using nixpkgs cross (x86_64 host -> aarch64-linux target).
# This is an offline verification build, not an Arch .pkg.tar.xz package;
# it pins the G77 Mesa source + patch set from cezanne-linux-port.
let
  flake = builtins.getFlake "nixpkgs";
  pkgs = import flake { system = "x86_64-linux"; };
  cross = pkgs.pkgsCross.aarch64-multiplatform;
  lib = pkgs.lib;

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
  vulkanLayers = [
    "device-select"
    "overlay"
    "screenshot"
    "anti-lag"
    "vram-report-limit"
  ];
}).overrideAttrs (old: {
  version = "26.2.6";
  src = mesaSrc;
  patches = (old.patches or [ ]) ++ patches;
  postPatch = ''
    patchShebangs .
  '';
})
