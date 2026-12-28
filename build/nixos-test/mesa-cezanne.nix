{
  lib,
  stdenvNoCC,
  stdenv,
  autoPatchelfHook,
  patchelf,
  zstd,
  python3Packages,
  libdrm,
  llvmPackages,
  expat,
  zlib,
  lm_sensors,
  libxcb,
  libxcb-keysyms,
  libX11,
  xorg,
  libpng,
  libxshmfence,
  wayland,
  libdisplay-info,
  systemd,
  libgbm,
  libglvnd,
  vulkan-loader,
}:
let
  runtimeLibs = [
    libdrm
    (lib.getLib llvmPackages.libllvm)
    expat
    zlib
    (lib.getLib zstd)
    (lib.getLib lm_sensors)
    libxcb
    libxcb-keysyms
    libX11
    xorg.libXxf86vm
    libpng
    libxshmfence
    wayland
    libdisplay-info
    systemd
    libgbm
    libglvnd
    vulkan-loader
    (lib.getLib stdenv.cc.cc)
  ];
  autoPatchelfPythonPath =
    lib.makeSearchPathOutput "lib" python3Packages.python.sitePackages [ python3Packages.pyelftools ];
in
stdenvNoCC.mkDerivation {
  pname = "mesa-cezanne-panfrost";
  version = "26.2.6";

  src = /home/jiannlee22/Project/linux/denial-cezanne/artifacts/mesa-cezanne-26.2.6-aarch64.tar.zst;

  nativeBuildInputs = [
    autoPatchelfHook
    patchelf
    zstd
  ];
  buildInputs = runtimeLibs;

  dontConfigure = true;
  dontBuild = true;

  unpackPhase = ''
    runHook preUnpack
    mkdir unpacked
    ${zstd}/bin/zstd -dc "$src" | tar -xf - -C unpacked
    runHook postUnpack
  '';
  sourceRoot = "unpacked";

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib" "$out/share/vulkan/icd.d" "$out/share/glvnd/egl_vendor.d" "$out/share/drirc.d"
    cp -a --no-preserve=ownership usr/lib/. "$out/lib/"
    cp /home/jiannlee22/Project/linux/denial-cezanne/build/arch/rootfs/usr/lib/libSPIRV-Tools.so "$out/lib/libSPIRV-Tools.so"
    chmod 755 "$out/lib/libSPIRV-Tools.so"
    cp -a --no-preserve=ownership usr/share/drirc.d/. "$out/share/drirc.d/"
    cat > "$out/share/vulkan/icd.d/panfrost_icd.aarch64.json" <<EOF
    {
      "ICD": {
        "api_version": "1.4.354",
        "library_arch": "64",
        "library_path": "$out/lib/libvulkan_panfrost.so"
      },
      "file_format_version": "1.0.1"
    }
    EOF
    cat > "$out/share/glvnd/egl_vendor.d/50_mesa.json" <<EOF
    {
      "file_format_version": "1.0.0",
      "ICD": {
        "library_path": "$out/lib/libEGL_mesa.so.0"
      }
    }
    EOF
    runHook postInstall
  '';

  postFixup = ''
    export PYTHONPATH="${autoPatchelfPythonPath}''${PYTHONPATH:+:$PYTHONPATH}"
  '';

  meta = {
    description = "Mesa 26.2.6 with cezanne Mali-G77 PanVK patches (prebuilt)";
    platforms = [ "aarch64-linux" ];
  };
}
