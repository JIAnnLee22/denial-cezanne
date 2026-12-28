{
  lib,
  stdenvNoCC,
  modulesDir,
  features ? { },
  ...
}:
let
  version = "7.3.1";
  modDirVersion = "7.3.1-cezanne33";
  configfile = /home/jiannlee22/Project/linux/denial-cezanne/src/cezanne-linux-port/linux/packaging/linux-cezanne/config;
  configText = builtins.readFile configfile;
  configAttrs = lib.listToAttrs (
    lib.filter (x: x != null) (
      map (
        line:
        let m = builtins.match "^(CONFIG_[A-Za-z0-9_]+)=(.*)$" line;
        in if m == null then null else { name = builtins.elemAt m 0; value = builtins.elemAt m 1; }
      ) (lib.splitString "\n" configText)
    )
  );
  config = configAttrs // {
    isSet = attr: builtins.hasAttr ("CONFIG_" + attr) configAttrs;
    getValue = attr: let n = "CONFIG_" + attr; in if builtins.hasAttr n configAttrs then builtins.getAttr n configAttrs else null;
    isYes = attr: (configAttrs."CONFIG_${attr}" or null) == "y";
    isNo = attr: (configAttrs."CONFIG_${attr}" or null) == "n";
    isModule = attr: (configAttrs."CONFIG_${attr}" or null) == "m";
    isEnabled = attr: config.isYes attr || config.isModule attr;
    isDisabled = attr: (!(config.isSet attr)) || (config.isNo attr);
  };
in
stdenvNoCC.mkDerivation {
  pname = "linux-cezanne";
  inherit version modDirVersion;
  target = "Image";
  buildDTBs = false;

  outputs = [
    "out"
    "dev"
  ];

  dontConfigure = true;
  dontBuild = true;
  unpackPhase = ''
    runHook preUnpack
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib/modules" "$dev"
    cp -a --no-preserve=ownership ${modulesDir} "$out/lib/modules/${modDirVersion}"
    cp ${modulesDir}/Image "$out/Image"
    touch "$out/lib/modules/${modDirVersion}/.modules.cer.template"
    ln -s .modules.cer.template "$out/lib/modules/${modDirVersion}/modules.cer"
    find "$out/lib/modules/${modDirVersion}" -name '*.ko' -exec sh -c 'for f do : > "$f.cer"; done' sh {} +
    runHook postInstall
  '';

  passthru = {
    inherit version modDirVersion features;
    baseVersion = version;
    target = "Image";
    inherit config configfile;
    moduleBuildDependencies = [ ];
    withRust = false;
    isLTS = false;
    isZen = false;
    commonMakeFlags = [ ];
    kernelOlder = lib.versionOlder version;
    kernelAtLeast = lib.versionAtLeast version;
    stdenv = stdenvNoCC;
  };

  meta = {
    description = "Prebuilt Linux 7.3.1-cezanne33 kernel (test image)";
    platforms = [ "aarch64-linux" ];
  };
}
