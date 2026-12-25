# Offline aarch64 Mesa 26.2.6 + cezanne G77/PanVK patches 0001-0018.
# Avoids building the separate target-GCC (only needed by clang-wrapper for
# libstdc++ libs/headers) by pointing clang-wrapper's gccForLibs at the
# already-cached cross GCC that stdenv uses.
let
  flake = builtins.getFlake "nixpkgs";
  pkgs = import flake { system = "x86_64-linux"; };
  lib = pkgs.lib;

  cross = pkgs.pkgsCross.aarch64-multiplatform;
  clangFixed = cross.llvmPackages.clang.override {
    gccForLibs = cross.stdenv.cc.cc;
  };
  llvmFixed = cross.llvmPackages // { clang = clangFixed; };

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
  llvmPackages = llvmFixed;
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
  # spirv2dxil output is only populated when the microsoft-experimental Vulkan
  # driver is built; it is not in cezanne's driver set, so drop the output.
  outputs = lib.filter (o: o != "spirv2dxil") (old.outputs or [ ]);
  postInstall = lib.concatStringsSep "\n" (lib.filter
    (l: !(lib.hasInfix "spirv2dxil" l || lib.hasInfix "spirv_to_dxil" l))
    (lib.splitString "\n" (old.postInstall or "")));
  # Nixpkgs's postFixup unconditionally patchelf's libRusticlOpenCL.so (built
  # only with gallium-rusticl, disabled per cezanne's Arch build flags).
  postFixup =
    let
      lines = lib.splitString "\n" (old.postFixup or "");
    in
    lib.concatStringsSep "\n" (map (l:
      if lib.hasInfix "patchelf --add-rpath" l
      then "patchelf --add-rpath ${cross.vulkan-loader}/lib $out/lib/libgallium*.so"
      else l
    ) lines);
  mesonFlags =
    lib.filter
      (f: !(
        lib.hasPrefix "-Dteflon=" f
        || lib.hasPrefix "-Dgallium-rusticl=" f
        || lib.hasPrefix "-Dintel-rt=" f
      ))
      (old.mesonFlags or [ ])
    ++ [
      "-Dteflon=false"
      "-Dgallium-rusticl=false"
      "-Dgallium-va=disabled"
      "-Dintel-rt=disabled"
      "-Dhtml-docs=disabled"
    ];
})
