{
  modemmanager,
  lib,
}:

# ModemManager with the MT6885 AT parsing fixes and the mtk-ccmni plugin
# (cezanne-ccci WWAN AT port + DPMAIF network links). The patches are the
# same series cezanne-linux-port applies to its Arch ModemManager package.
(modemmanager.override { withIntrospection = false; }).overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [
    ../../software-patches/modemmanager/0001-modem-helpers-parse-3GPP-registration-level-3.patch
    ../../software-patches/modemmanager/0002-modem-helpers-allow-spaces-in-CPMS-query-reply.patch
    ../../software-patches/modemmanager/0003-plugins-new-mtk-ccmni-plugin-for-MediaTek-SoC-modems.patch
  ];

  mesonFlags = (old.mesonFlags or [ ]) ++ [
    "-Dplugin_mtk_ccmni=enabled"
  ];

  postPatch = (old.postPatch or "") + ''
    substituteInPlace src/plugins/mtk-ccmni/77-mm-mtk-ccmni.rules \
      --replace-fail 'DRIVERS=="cezanne-ccci"' 'DRIVERS=="mtk-ccci"'
  '';

  meta = old.meta // {
    description = "ModemManager with the cezanne (MT6885) mtk-ccmni plugin";
    platforms = [ "aarch64-linux" ];
  };
})
