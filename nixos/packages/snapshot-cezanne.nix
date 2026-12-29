{
  snapshot,
  lib,
  libcamera-cezanne,
  cezanne-photo,
  gst_all_1,
}:

# GNOME Snapshot 51.0 with the cezanne fork: libcamera backend (libcamerasrc),
# manual camera settings, RAW/DNG, lens switch, flash, HDR/portrait/low-light
# through cezanne-photo, and cezanne-venc hardware video recording.
(snapshot.override { libcamera = libcamera-cezanne; }).overrideAttrs (old: {
  pname = "snapshot-cezanne";
  sourceRoot = "snapshot-51.0";
  unpackPhase = ''
    runHook preUnpack
    tar --no-same-owner -xf "$src"
    runHook postUnpack
  '';
  patches = (old.patches or [ ]) ++ [
    ../../gnome-apps/snapshot/0001-cezanne-fork.patch
    ../../gnome-apps/snapshot/0002-cezanne-default-main-camera.patch
  ];

  preFixup = (old.preFixup or "") + ''
    gappsWrapperArgs+=(
      --prefix PATH : ${cezanne-photo}/bin
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : ${libcamera-cezanne}/lib/gstreamer-1.0
    )
  '';

  meta = old.meta // {
    description = "Snapshot camera with cezanne (MT6885) libcamera support";
    platforms = [ "aarch64-linux" ];
  };
})
