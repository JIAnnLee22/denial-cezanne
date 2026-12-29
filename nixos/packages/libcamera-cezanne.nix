{
  lib,
  stdenv,
  fetchurl,
  meson,
  ninja,
  pkg-config,
  openssl,
  libdrm,
  libevent,
  libyaml,
  libyuv,
  gst_all_1,
  gtest,
  python3,
  python3Packages,
  udev,
  libglvnd,
  withSoftispGPU ? true,
}:

# libcamera v0.7.2 with the cezanne sensor / soft-ISP patch. The simple
# pipeline handler and its software IPA are the only ones needed on this
# phone (raw CAMSV -> CPU/GPU ISP, no hardware ISP).
stdenv.mkDerivation (finalAttrs: {
  pname = "libcamera";
  version = "0.7.2";

  src = fetchurl {
    url = "https://gitlab.freedesktop.org/camera/libcamera/-/archive/v0.7.2/libcamera-v0.7.2.tar.gz";
    hash = "sha256-ZIgaS6+9oC80hhFT2PDUK+n/RvVZhAj5tYWwehDESMk=";
  };

  patches = [
    ../../software-patches/libcamera/0001-cezanne.patch
  ];

  outputs = [
    "out"
    "dev"
  ];

  postPatch = ''
    patchShebangs src/py/ utils/
  '';

  strictDeps = true;

  buildInputs = [
    openssl

    # GStreamer libcamerasrc plugin
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base

    libevent
    libdrm
    udev
    libyuv
    libyaml
    gtest
  ]
  ++ lib.optionals withSoftispGPU [ libglvnd ];

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    python3
    python3Packages.jinja2
    python3Packages.pyyaml
    python3Packages.ply
    openssl
  ];

  mesonFlags = [
    (lib.mesonEnable "v4l2" true)
    (lib.mesonEnable "udev" true)
    (lib.mesonEnable "gstreamer" true)
    (lib.mesonEnable "tracing" false)
    (lib.mesonEnable "pycamera" false)
    (lib.mesonEnable "qcam" false)
    (lib.mesonEnable "cam" false)
    (lib.mesonEnable "apps-output-dng" false)
    (lib.mesonEnable "softisp-gpu" withSoftispGPU)
    (lib.mesonEnable "documentation" false)
    (lib.mesonEnable "libunwind" false)
    (lib.mesonEnable "libdw" false)
    (lib.mesonEnable "lc-compliance" false)
    (lib.mesonEnable "rpi-awb-nn" false)
    (lib.mesonEnable "android" false)
    (lib.mesonBool "test" false)
    (lib.mesonBool "werror" false)
    (lib.mesonOption "pipelines" "simple")
    (lib.mesonOption "ipas" "simple")
    # The cezanne tuning/configuration files are installed under /etc/libcamera.
    (lib.mesonOption "sysconfdir" "/etc")
  ];

  env.NIX_CFLAGS_COMPILE = "-Wno-error=deprecated-declarations -Wno-error=array-bounds";

  # Re-sign IPA modules after strip/RPATH fixup (same as Nixpkgs libcamera).
  postFixup = ''
    ../src/ipa/ipa-sign-install.sh src/ipa-priv-key.pem $out/lib/libcamera/ipa/ipa_*.so
  '';

  meta = {
    description = "libcamera with cezanne sensor and software ISP support";
    homepage = "https://libcamera.org";
    license = lib.licenses.lgpl2Plus;
    platforms = [ "aarch64-linux" ];
  };
})
