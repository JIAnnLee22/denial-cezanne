{
  lib,
  fetchurl,
  linuxManualConfig,
  kernelSource,
  features ? { },
  ...
}:
let
  version = "7.3.1";
  # Kernel source patches/config are the source of truth in cezanne-linux-port.
  # Keep kernel/boot changes there, not in this repository.
  patchDir = kernelSource + "/linux/patches";
  patchNames = lib.sort (a: b: a < b) (
    lib.filter (n: lib.hasSuffix ".patch" n) (lib.attrNames (builtins.readDir patchDir))
  );
  kernelPatches = map (name: {
    name = lib.removeSuffix ".patch" name;
    patch = patchDir + "/${name}";
  }) patchNames;
in
# Scaffold: in-tree mainline 7.3.1 + cezanne patches/config are wired in.
# Out-of-tree modules/vendor connectivity drivers and the LK/shim boot image
# build are still built by cezanne-linux-port/linux/packaging/linux-cezanne
# (PKGBUILD/modules.map); port those to Nix in a follow-up.
linuxManualConfig {
  pname = "linux-cezanne";
  inherit version kernelPatches features;
  modDirVersion = "7.3.1-cezanne33";
  src = fetchurl {
    url = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-${version}.tar.xz";
    # Matches linux-cezanne PKGBUILD (sha256 fa595aad...).
    hash = "sha256-+llarZNzT4KcljwqkO98NnMiT9f9rntJQG45fN4t4jE=";
  };
  configfile = kernelSource + "/linux/packaging/linux-cezanne/config";
  target = "Image";
  buildDTBs = false;
  extraMeta = {
    description = "Mainline Linux 7.3.1 for Redmi K30 Ultra (cezanne, MT6885)";
    platforms = [ "aarch64-linux" ];
  };
}
