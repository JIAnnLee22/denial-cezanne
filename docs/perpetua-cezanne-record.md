# cezanne — linux-perpetua Step 0 / P0 record

设备：Xiaomi Redmi K30 Ultra（M2006J10C，codename `cezanne`），SoC MT6885/MT6889
（`ro.board.platform=mt6885`，`ro.hardware=mt6889`，runtime DT model `MT6889Z/CZA`，
compatible `mediatek,MT6885`）。本文件只记录已查证事实；未验证项明确标注。

## 恢复路径与备份（未修改）

- 非 A/B 设备；boot（64 MiB，`sdc42`）、recovery（128 MiB，`sdc1`）、misc（4 MiB，
  `sdc2`）备份位于 `denial-cezanne/stock/`：`boot.img`、`recovery-stock.img`、
  `misc-stock.img`；`docs/a0-recovery-inventory.md` 记录 SHA-256。
  - stock boot `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`
  - stock recovery `1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940`
  - stock misc `23e8bfe7145f7a9b5e02b65eb1a013978a43b2f160538b8f59155cc70c5666c`
  - 注意：`stock/misc-stock.img` 前 19 字节为 `bootonce-bootloader`（原厂备份原样），
    与常规空 BCB 不同；使用它恢复 misc 前需确认预期。
- 未经明确授权不执行任何分区写入/刷机/重启；真机测试前确认恢复路径与电量。
- 当前已授权写入仅 boot 单分区（早期曾单独授权 recovery 分区）；misc 的 BCB 实验
  为本次自动 fastboot 调查的一部分，仅写前 32 字节 command 字段。

## 启动链与 stock FDT

- 原厂 boot.img：Android boot header v2，page 2048，kernel 0x40080000（gzip）、
  ramdisk 0x47c80000、dtb 0x4bc80000（198101 bytes）、AVB SHA256_RSA2048；
  boot 链适配器选用 `devices/boot/android-v2`（无 init_boot）。
- stock boot.img 解包 dtb：FDT magic 位于解包 dtb 段偏移 64；root `model = "MT6885"`、
  `compatible = "mediatek,MT6885"`，memory `0x40000000` size `0x3e605000`。
- 真机 Android 运行态 `logs/a0-dt-model.bin` / `a0-dt-compatible.bin` 记录
  model `MT6889Z/CZA`、compatible `mediatek,MT6885`，故 DTS `fdt-handoff` 同时匹配
  `stock-model = "MT6889Z/CZA", "MT6885"`。
- 主机 `devices/handoff/test` fixture：由上述 stock dtb 重建，补
  `/chosen/linux,initrd-start/end`（0x47c80000–0x47d98000）；kernel range
  0x40080000–0x48000000 为按 stock 加载地址取的临时值（**未从真机 /proc/iomem 采集，待首次真机启动确认**）。
- **已验证的 Perpetua 启动镜像方式**：`devices/boot/android-v2 TEMPLATE IMAGE RAMDISK OUT`
  （模板用 `denial-cezanne/artifacts/boot-nixos-push.img`，**不传 `--dtb`**，保留模板
  stock DTB，由内核 fdt-handoff 引导内置 Perpetua DTB）；`--dtb` 直接传路线 A DTB
  或 shim 方式不可靠。

## 参考内核 pin

- 参考仓库 `cezanne-linux-port` 锁定 commit `f6c3dfcdede1cb06cbd75449b7153b7b5d4f263f`；
  基于 Linux 7.3.1（`7.3.1-cezanne33`），84 个 in-tree 补丁 + OOT 驱动 + `dts/`。
- 仅作为设备证据；Perpetua 树（Linux 7.4.0，`perpetua/v7.4`）不引入 OOT/vendor/文本
  include/`of_machine_is_compatible`/`module_param` 使能硬件。

## 当前 Perpetua 进度（`cezanne` 分支，HEAD `dc20e405a`，本地未 push）

基于 `perpetua/v7.4`（`bdc940b88`），已集成 97 个本地提交（全部位于
`origin/perpetua/v7.4` 之上、未 push；分支未设 upstream；主工作树干净）：

| 提交集 | 数量 | 内容 |
|---|---|---|
| 设备骨架/board/handoff/config | 5 | `devices/cezanne`（boot=android-v2）、MT6885 SoC 基础 dtsi、板级 dts、arm dt-bindings、`mt6885.config` |
| pinctrl | 4 | binding、驱动、dts 节点、config |
| clock | 5 | binding（含 reset）、onecell 表容量修正、驱动、dts 控制器、config |
| pmdomain | 4 | binding、驱动、dts 电源域、config |
| LVTS thermal | 7 | LVTS/efuse binding、驱动、dts 传感器与热区、config |
| ramoops / simplefb / PLL_AO / USB / watchdog / PMIC / UFS | 16 | 见下；其中 earlycon-ramlog 探针已从系列移除 |
| Panfrost GPU | 5 | dtsi GPU/OPP 表 → binding（MT6885 Mali-G77, 5 域）→ driver（G77 ID 0x9000、timestamp shift/hold、64-bit VA、soft-reset/cycle/job 修复、MT6885 mfgcfg timestamp quirk）→ devfreq OPP notifier → board enable GPU |
| 触摸 GT9896 | 3 | dtsi I2C0/I2C5 控制器 → board MT6360(VTP)+GT9896 节点 → config GOODIX_GT9896 |
| J10 面板驱动 | 3 | binding `xiaomi,j10-38-08-0a` → `panel-xiaomi-j10-38-08-0a.c`（bridge/DSC/backlight/HBM/doze/idle/color）+ Kconfig/Makefile + `include/drm/mtk_drm.h` → config |
| simplefb 保留内存修复 | 1 | `/chosen` 添加 `ranges`、`reserved-memory/framebuffer@7ae10000`（0x1df0000, no-map） |
| DSI 命令模式 kick 控制台 | 5 | kick binding → `mtk-dsi-cmd-kick` 驱动（60/120Hz/TE/双 pipe 翻转/RDMA golden/stuck recovery/backlight）+ header/Kconfig/Makefile → `drm_sysfb` 更新钩子 → board `lk_kick` 节点 → config（DRM_SIMPLEDRM=y、FB_SIMPLE=n、MTK_DSI_CMD_KICK=y） |
| 显示平台支撑（0022） | 4 | mmsys/mutex binding 兼容 → mm clocks 55 gates → DISP power domain（ID 9）→ mt6885 mmsys/mutex 路由+kick 共享映射 |
| DRM cmd-mode 核心（0023 + 额外 binding） | 3 | `mtk_mutex_clear_mods()` → DSI binding mt6885 → `mtk_crtc/ddp/rdma/dsi/drm_drv` MT6885 单 pipe cmd-mode+DSC（RDMA cmd-mode FIFO、TE/DSI frame trigger、DSC 真配置、bind defer） |
| 显示 DTS/bindings | 3 | 显示组件/DSI PHY/RDMA/panel bindings → SoC 单 pipe 显示节点 → board 启用显示 + mt6359_vibr + J10 panel 节点 |
| 面板核心回调/内置 config（0031/0034/0065/0066） | 2 | output gain/CTM、DSI idle refresh、cmd-mode HS/EXT_TE 时序、frame-start flip、DIRTYFB、DSI connected/HS gating；`DRM_MEDIATEK=y` 等内置 |
| 双 pipe 120Hz（0024） | 3 | mmsys dual-pipe 路由/mutex → MT6885 DRM 双 pipe 拆分/合成（缺失回退单 pipe）→ DTS pipe1 节点与 aliases |
| PMIC 子节点 | 2 | board dts 增加 MT6359 RTC（1968 epoch）、power key、AUXADC 节点 → config `RTC_DRV_MT6397=y` |
| 真机首测修复 | 5 | `drm/mediatek`: TE 中断触发帧（0027）→ DSI shadow/continue/ULPS（0026 DSI）→ mutex clear_mods 移到添加模块之前 → idle workqueue；`regulator: mt6360` 查找 `regulators` 容器节点 |
| 充电/电池 | 4 | MT6359 fuel gauge binding → 路线 A 0014 gauge 驱动 + MFD cell/config → board MT6360 charger/OTG VBUS + gauge 完整电池 profile + `pmic_adc` label → config `BATTERY_MT6359=y` |
| CPU DVFS/cpuhp/SVS | 9 | cpufreq MCUPM binding/驱动（0013+0032+0060 动态 OPP/CCI）→ cpuhp/CCI/SVS bindings → cpuhp + mtk-svs MT6885 banks（0059）→ config → dtsi CPU DVFS/idle/SVS 节点 → board CPU rails/MT6315_6 → SVS probe 重试（0077）→ 关闭 simpledrm 使 mediatek-drm 为 card0 |
| USB/TCPC | 4 | mt6360-tcpc binding 增加 `richtek,vbus-regulator` → `tcpci_mt6360` 按 regulator-name 使用 MT6360 OTG boost（路线 A 0040；当前树已有 alert 使能，无需 0035）→ board DTS 增加 MT6360 tcpc/connector（无 P1 audio/FSA4480）→ config 内置 TYPEC/TCPM/TCPCI/MT6360/USB_ROLE_SWITCH |

- 离线验证（各提交集均执行）：`devices/config cezanne`、`Image dtbs`（增量）无新增
  warning/error；`devices/check cezanne /dev/shm/perpetua-build/cezanne bdc940b88`
  EXIT=0（含 dt-schema、handoff identity；例外记录于 `devices/cezanne/dt-schema.known`）；
  `scripts/checkpatch.pl` 除新文件 `FILE_PATH_CHANGES` 外 0 error/warning。
- 最新构建产物：`/dev/shm/perpetua-build/cezanne/arch/arm64/boot/Image`（当前 HEAD
  SHA-256 `f006de77ed121b4fd4049bf046d6ca0788f12ed962f102f79a17f27cf987e7ed`，含
  Panfrost+touch+panel+mtk-drm card0 + RTC/keys/AUXADC + 充电/gauge + CPU DVFS/SVS + MT6360 TCPC），
  `mt6885-xiaomi-cezanne.dtb`；`devices/handoff/test` 本机 fixture 返回 0
  （`ready: the kernel boots its built-in tree`）。
  备用测试镜像（均未刷入）：
  - `build-perpetua/perpetua-p0-boot-builtin-gpu-touch-kick.img`
    SHA-256 `22984e8931f0569f96db5cc509df75046e26414b2c2ea8412d9dbe595f0ecce8`（显示核心前，含 kick console）
  - `build-perpetua/perpetua-p0-boot-builtin-display.img`
    SHA-256 `90a485a66df176dd7b0d0ab1c0ba9f5a403b32e8d9c9616966ca933a78ca6936`（单 pipe 显示核心）
  - `build-perpetua/perpetua-p0-boot-builtin-display-dual.img`
    SHA-256 `9924aef3619ea6ff95cd5e6328b0de7b6e48f87f052d23b91d8f8e8d6c523c32`（单+双 pipe）
  - `build-perpetua/perpetua-p0-boot-builtin-display-pmic.img`
    SHA-256 `1e748ee1effa3b37e177d9dc513d4c6b4851e8ce7332203444032f858e6e55de`（含双 pipe+RTC/keys/AUXADC）
  - `build-perpetua/perpetua-p0-boot-builtin-fix1.img`
    SHA-256 `130c48cbc808ed0e60b4f2b9c1c79a6417acb1b94e66e1d8600da25fb4757a5f`（TE 触发 + MT6360 regulator 修复）
  - `build-perpetua/perpetua-p0-boot-builtin-fix2.img`
    SHA-256 `c2c04170e13b5958cc4b9b40637afedcbb817f9a383b7593857a2205a9c592b3`（DSI shadow/continue 修复）
  - `build-perpetua/perpetua-p0-boot-builtin-fix3.img`
    SHA-256 `20297a7ba2dbcf43fc249d52ecc4861db70ab759b96c041749f1d63b561b4457`（DSI mutex 修复、屏幕点亮）
  - `build-perpetua/perpetua-p0-boot-builtin-fix5-chg.img`
    SHA-256 `8101a919bd78b5b4e9c874ad3b1d15059da8e2cdca96a5f948b42581b32da8eb`（含 charger + MT6359 gauge）
  - `build-perpetua/perpetua-p0-boot-builtin-fix8-card0.img`
    SHA-256 `a14b885593206f1df93dca1a562d9fa92a7e2ba4ba15450349408a160a0c03bb`（真机当前运行版本，CPU DVFS/SVS + mediatek-drm card0）
  - `build-perpetua/perpetua-p0-boot-builtin-fix9-tcpc.img`
    SHA-256 `f5078ae47ed7781495531cc1c1f77744fe962ee0980a4ea84b4087e0913b41db`（**待真机验证**：MT6360 TCPC/OTG VBUS）
- 已验证（离线）：构建/检查/交接链路；上述所有离线提交。
- **真机已验证（Perpetua 7.4.0+，最新 #28）**：设备从 fastboot 刷入
  `perpetua-p0-boot-builtin-fix3.img` 后完整启动至 initrd；`NIXOS-INIT` RNDIS 可用，
  `/dev/fb0` 为 `mediatekdrmfb` 1080x2400，`card1-DSI-1` connected/enabled，用户目视确认
  **屏幕已点亮并显示内容**；mtk-drm 双 pipe（`dual pipe: 8 blocks join at 12`）与 J10
  面板（`taking over the panel from lk`）正常，无 DSI busy timeout；Panfrost probe
  `mali-g77 id 0x9080`、`/dev/dri/card0` 正常；GT9896 probe `firmware 0301001b sensor 1`、
  input1/input2 注册；VTP LDO2 enabled 3.0V；mtk-pmic-keys、mt6359 rtc、AUXADC 节点注册。
  触摸实际滑动手势、Panfrost 实际渲染负载待 rootfs/合成器验证；UFS/MT6360 子节点告警仍存在。
- 设备当前状态：运行 `fix10-backlight` 镜像并已重新推送 NixOS rootfs（RAM），`denial.service`
  与 `sshd` active；SSH root@172.16.42.1 可达，card0=mediatek-drm、card1=Panfrost、
  renderD128 可用；boot 分区为 fix10 镜像，misc BCB 已清除。
- **背光/亮度真机已验证（fix10，内核 HEAD `507470a45`）**：删除 kick 驱动重复注册的
  `panel0-backlight` 后，`/sys/class/backlight` 仅剩 J10 面板的 `1400e000.dsi.0`
  （max_brightness=2047，默认 1024/1023）；initrd 写 1024 成功，NixOS 下写 900 读回 676
  （面板曲线）成功，`systemd-backlight@backlight:1400e000.dsi.0` active (exited, status=0)，
  failed 服务降为 4 项（fp/tee/wifi/wpa_supplicant）。fix10 SHA
  `15007e35fd05894dc1b3834a03ea8abe66ffaa6a50f1c07ff6a0b8fadba6654e`。
- **音频内核 P0 已离线完成（fix11，内核 HEAD `9b5b72b1d`，未真机验证）**：
  6 个提交——dt-bindings/driver 分离：AFE `mediatek,mt6885-audio` + optional_reset、
  mt8192 machine 新增 `mediatek,mt6885-mt6359-cs35l41-sound` 卡、CS35L41 legacy CSPL
  pause/resume 与 `cirrus,dsp-start-on-pll-lock`；SoC dtsi 新增 i2c6/i2c7/audsys/afe；
  board 新增 MT6359 codec、vaud18、双 CS35L41（0x40/0x41，共享 GPIO30 reset）、音频
  pinctrl 与 sound 卡（不含耳机/FSA4480/通话）；config 新增 `CONFIG_SOUND=y`、`SND`、
  `SND_SOC_MT8192`、machine、`MT6359`、`CS35L41_I2C`、`I2C_MT65XX`。
  离线验证：`devices/config`、`Image modules dtbs`、`devices/check bdc940b88` EXIT=0、
  checkpatch 0 error/warning。fix11 镜像 SHA
  `66c117618153e0b21bd0c7515a2afbd714dd98c1ef1103b6f09e2b4e3ee1f604`（待真机验证；
  CS35L41 DSP 固件/UCM/PipeWire 用户态尚未接入）。
- **WiFi/BT/conninfra MT6885 已离线集成（fix12，内核 HEAD `db525f4c5`，未真机验证）**：
  12 个提交——conninfra（`mtk-consys` 新增 `mediatek,mt6885-consys`、16 个寄存器窗口/
  CONN 域/MT6359 vcn13/vcn18/vcn33-1/vcn33-2、GPIO172-182 conn pinctrl、`CONFIG_MTK_CONSYS=y`）；
  BT（`btmtksoc` 新增 `mediatek,mt6885-bt` 及 MT6885 RGU/CFG 偏移参数化、btif/btmtksoc
  bindings、btif+bluetooth 节点、`CONFIG_BT_MTKSOC=y`）；WiFi（`mt7921/soc.c` 新增
  `mediatek,mt6885-wifi` soc3_0 数据、WFSYS 上电/下电、WFDMA1 TX/WFDMA0 RX 最小支持、
  ROM/RAM 固件名、`CONFIG_MT7921E=y`/`MT7921_SOC=y`）。离线验证：`devices/config`、
  `Image modules dtbs`、`devices/check bdc940b88` EXIT=0、checkpatch 0 error（仅新文件
  MAINTAINERS 警告）。**未实现/待真机**：WiFi 第二 ROM 镜像、NVRAM 校准（nvdata
  APCFG/APRDEB/WIFI）、WFDMA1 扩展中断、mac80211 注册完整路径；BT 固件加载/校准/BTIF
  时序；conninfra 上电/ACK/寄存器版本。路线 A OOT vendor 模块仅作证据，未引入。fix12 SHA
  `5d33baa980a359d28a2d84046c299f260107ca268139cc00bef83835fb25c466`。
- **持久化 rootfs 离线链路已提交（`71443cb`）**：`make-rootfs-image.sh` 生成
  LABEL=cezanne-root ext4；`nixos-init` 优先挂载持久化根并回退 RAM 接收；
  `persistent-test-module.nix`/`expr-persistent.nix`/`build-push-image.sh --persistent`；
  未写 userdata、未真机验证，写入 userdata 需另行授权。
- **基带 MT6885 已离线集成（fix13，内核 HEAD `ba0e9aa91`，未真机验证）**：6 个提交——
  CCCI binding + pericfg/syscon compatibles；MT6885 MD 电源域（ID 10、SPM 0x300/0x16c、
  ext buck iso 0x398、bus-prot 0x2a0/0xb84/0xbb8）；`mtk_ccci` MT6885 SoC 数据（中断
  78/194/195/209、时钟、SPM 上电、CCIF4/5 peer reset、CCB 头、SMEM 固定布局 fallback）；
  dtsi `infracfg_ao_mem`/`pericfg`/`modem@10209000` 与 board reserved-memory（ccci tag、
  md-mem、NC/C smem/dfd/usip）及 SIM pinctrl；config `GNSS=y`/`WWAN=y`/`MTK_CCCI=y`。
  离线验证：`devices/config`、`Image modules dtbs`、`devices/check bdc940b88` EXIT=0、
  checkpatch 0 error/warning。**未实现/待真机**：LK tag/SMEM 布局核对、EMI MPU 域、
  用户态 `/dev/wwan0at0`/`ccci_sys` 端口与 ModemManager rules、SIM 冷启动。
- **音频用户态离线模块已提交（denial-cezanne `93e1856`/`428ac9f`）**：新增
  `nixos/modules/cezanne-audio.nix`（`cezanne.audio.enable`：PipeWire/WirePlumber、合并
  UCM2 树、`ALSA_CONFIG_UCM2`）与 `nixos/packages/cezanne-amp-usecase.nix`（固件路径适配），
  `test-module.nix` 强制启用；离线 `nix-instantiate --parse`/eval/单包构建通过。
  **待真机/固件**：CS35L41 DSP 固件与 delta tuning 从本地 stock 提取并放入
  `hardware.firmware`；`cezanne-audio-init`（DSP preload/校准/增益）未移植；卡名与 UCM 对齐、
  PipeWire/`alsaucm`/`aplay`/`arecord` 待验证。
- **fix13 综合镜像**：`build-perpetua/perpetua-p0-boot-builtin-fix13-audio-conn-wifi-bt-ccci.img`
  SHA-256 `5b946c299335411e53aa3335975d5edf899c7deed33fc202c3509b58dc49a39d`（含音频、
  conninfra/BT/WiFi、基带 CCCI；待真机验证）。
- **fix16–fix19 真机验证（WiFi/BT/CCCI）**：
  - fix13/fix12 刷入后 USB 无枚举，二分定位为 WiFi/BT 上电序列不完整导致总线挂起；
    conninfra-only、conn+BT 均正常，CCCI 也正常（fix15 已确认 `MT6885 CCCI modem driver probed`、
    BROM check passed、HS1/HS2、RPC 正常，`/dev/ttyC0/ccci_fs/ccci_rpc` 存在）。
  - 按 `cezanne-linux-port` 移植 conninfra 完整上电/下电序列（`061f8c857`）、EMI remap
    （`c9d3b8ca8`）、WiFi 第二 ROM EMI（`4d3989dc4`）、BT CCIF/版本轮询（`05e95f8c9`）、
    WFDMA1/扩展中断（`8653b8fd0`）后：
    - **BT 真机 probe 成功**：`hci0` UP RUNNING，加载 `soc3_0_ram_mcu/bt` 固件，
      `Bluetooth: MGMT ver 1.23`，HCI 5.2；
    - **WiFi 真机 probe 成功**：`ASIC revision: 79150000`、`WM Firmware Build Time 20211023173157`，
      MCU 命令不再超时，`/sys/class/ieee80211/phy1`、`/sys/class/net/wlan0` 已创建，
      NetworkManager 识别 wlan0（因缺 NVRAM 使用随机 MAC）；
    - CCCI/音频/conninfra 保持正常。
  - 当前仍待处理：NixOS 固件包未把 `soc3_0_*`/`WIFI_RAM_CODE_soc3_0*` 放到 `mediatek/`
    路径（测试用临时 bind-mount）；`cezanne-wifi.service`/`cezanne-bt.service` 仍按路线 A
    调 `modprobe conninfra` 并失败，需适配 in-tree 驱动；WiFi NVRAM/校准（nvdata
    `APCFG/APRDEB/WIFI`）与 BT 地址（`APCFG/APRDEB/BT_Addr`）尚未读取，WiFi 扫描暂无结果。
  - 最新测试镜像：`build-perpetua/perpetua-p0-boot-builtin-fix19-wfdma1-irq.img`
    SHA-256 `3070393a861c3f283baa902b793c5524683a289da270f1dc9193a7ff3709e453`。
- **USB/TCPC 真机已验证（fix9）**：`mt6360-tcpc` 驱动绑定成功，`/sys/class/typec/port0`
  注册，data_role 支持 host/device、power_role 支持 source/sink（当前 sink/device），
  MT6360 charger `online=1 status=Full`；rootfs 推送 4.2GB 成功、sshd 与 denial.service 正常。
  未接 PD 电源/未测 OTG source 输出，Vendor PD 对端与音频/DP alt-mode 属后续验证。
  fix9 测试镜像 SHA `f5078ae47ed7781495531cc1c1f77744fe962ee0980a4ea84b4087e0913b41db`。
- **CPU DVFS/SVS 真机已验证（fix7/fix8）**：cpufreq policies 正常（LL 500–2000MHz，
  L 730–2600MHz，schedutil），energy model domains 创建；SVS 启动因 MCUPM 初期 1.0V
  返回 -EPERM，按 0077 10s 重试后 `probe retry 1 succeeded`，CPU/GPU banks init01/init02
  完成；cpuidle state0–3 可用。
- **NixOS 桌面流程已跑通**：`build/nixos-test/push-rootfs.sh` 推送 4.2GB 归档（124s，
  32MiB/s）→ switch-root → stage2/sshd；最初 Denial 因 card0=Panfrost 失败，关闭
  `DRM_SIMPLEDRM` 使 mediatek-drm 为 card0 后，`deniald --device /dev/dri/card0
  --render-device /dev/dri/renderD128`、Xwayland、Denial apps 正常运行，用户确认进入
  Denial 桌面。注意 `cezanne-sensor-cal.service` 仍卡住阻塞 multi-user.target，
  modem/fp/wifi/TEE 等非 P0 服务在 NixOS 日志中失败（属后续项目）；`cezanne-sensor-cal` 已因 `sensor hub not up`（60s 超时）失败退出，不再阻塞 multi-user（SCP 属 P2）。
- **充电/电池真机已验证（fix5-chg，内核 #30）**：`mt6359-gauge` 启动即报告
  `4283 mV, -4 mA, 28.8 C, 89%`；`/sys/class/power_supply/battery` 有 capacity=89、
  voltage_now=4283000、current_now=-3051、temp=288、charge_now/charge_full；
  `/sys/class/power_supply/mt6360-chg.5.auto` online=1、status=Full；显示/Panfrost/
  GT9896/VTP 保持正常，无 DSI timeout。

## 真机路线 B（Perpetua）已验证里程碑（仅写 boot 单分区）

| 镜像 | SHA-256 | 真机结果 |
|---|---|---|
| `perpetua-p0-boot-builtin-pllao.img` | — | 内核启动到 NIXOS-INIT，越过 SPI 挂死点（PLL_AO 等价路线 A 0044） |
| `perpetua-p0-boot-builtin-usb-wdt.img` | `a05af85c…229fb15` | 完整启动 stage2，rootfs 4.2GB 推送成功，SSH 可达，denial.service active（watchdog 修复 31s 重启循环） |
| `perpetua-p0-boot-builtin-pmic.img` | `a63cca6c…1a7ad9` | 50 个 regulator 注册，`vsram_gpu`/`vgpu` 就位，原 power-controller 报错消失 |
| `perpetua-p0-boot-builtin-ufs2.img` | `24963b21…5cc56a` | UFS `TOSHIBA THGJFCT2T84BAKCB` 枚举，sdc 477GiB，`misc partition not found` 消失 |

- 已确认真机日志关键行：`Linux version 7.4.0+ ... #13`、`Run /init as init process`、
  `NIXOS-INIT`、`mtk-wdt ... Watchdog enabled (timeout=31 sec)`、`usb0 172.16.42.1/24`、
  `ufshcd-mtk 11270000.ufshci`。
- 已确认的根因链：PLL_AO（SPI probe 关 MAINPLL 挂死）→ watchdog 节点（LK 遗留硬狗
  无人喂导致重启循环）→ force-vbus（T-PHY+MTU3）→ PMIC regulator → UFS（不配 vcc-supply，
  MT6359P 无匹配 regulator 会 -517 defer，依赖 LK 上电）。
- UFS 非致命告警：`find ti,syscon-reset fail`、vdd-hba/vcc/vccq/vccq2 缺 regulator
  （assumed enabled）、reset control 缺绑定。
- 已知启动日志遗留：PMIC 最小节点导致 `mt6359-auxadc/rtc/keys/accdet Failed to locate of_node`
  警告；simple-framebuffer 此前报 `No memory resource`（已在 HEAD 修复：`/chosen` ranges +
  保留显存，待真机复验）。

## 路线 A 参考对照

- 用 cezanne-linux-port 重编 `7.3.1-cezanne33` 内核，真机启动成功；用户确认 Denial
  已点亮（屏幕目视）。boot 镜像 `artifacts/boot-nixos-push.img`（SHA
  `40372fc8c574fd5794fba18fa1b2450d756a879990ec37e3b58e153ab4e4c153`）。
- 以上是路线 A 参考内核证据，不构成 Perpetua 真机验证。

## 显示路线决定与现状

- Perpetua 当前只有经典 `mediatek-drm`（无 DPU 驱动）；路线 A 的显示补丁
  `0021–0034/0065/0066` 也是经典 mediatek-drm cmd-mode + DSI + DSC 路线。**决定沿用
  经典 mediatek-drm，不采用 mtk-dpu**。
- 已落地轻量阶段：`mtk-dsi-cmd-kick` + DRM `simpledrm` + `/chosen/simple-framebuffer`
  （保留 LK 的 DSI 命令模式管线并由 simpledrm fbcon 更新触发帧），作为 mtk-drm 未接管时的
  启动控制台回退；需真机验证 `/dev/fb0` 与屏幕输出。
- 已落地完整经典 mediatek-drm 单 pipe（0022/0023/0031 核心/0034/0065 DSI/0066）与
  双 pipe 120Hz（0024）移植：mm clocks、mmsys/mutex、DISP power domain、OVL/RDMA/COLOR/
  CCORR/AAL/GAMMA/POSTMASK/DITHER/DSC/DSI + MIPI-TX D-PHY，J10 面板已接入 DSI0 + panel
  节点，`DRM_MEDIATEK/MTK_MMSYS/MTK_CMDQ/PHY_MTK_MIPI_DSI=y` 内置；显示组件按无 GCE/
  IOMMU/SMI 最小方案（larbs 保持 bypass、CMA 缓冲），双 pipe 组件缺失时驱动回退单 pipe。
- **显示已真机点亮验证**（HEAD c996486cf，fix3 镜像）：单/双 pipe、J10 面板、DSC、
  TE 中断帧触发、DSI shadow/MEM_CONTI/ULPS、mutex 模块顺序修复；此前 `dsi wait not busy`
  timeout 的根因分别是 DSI shadow/continuation 缺失、TE 触发以及 `mtk_mutex_clear_mods()`
  错放在添加模块之后（清掉了 mutex 模块位）。当前无 DSI 超时，屏幕有显示。
  尚未移植：`0026` 的 OVL/RDMA/CCORR/COLOR golden settings/power-off bus protection、
  `0025` suspend、`0027` IOMMU 部分、`0029/0030` HDR/10bit、面板 sysfs 实际验证。
- 已单独验收 J10 面板驱动（`panel-xiaomi-j10-38-08-0a.c` + binding）；DTS 已接 DSI0/
  panel，面板 preferred 为 120Hz（走双 pipe）。

## 自动返回 fastboot 调查（未成功，注意当前设备状态）

- 背景：测试后希望无需按键回到 fastboot。尝试了：
  1. Linux `reboot(RESTART2,"bootloader")`：普通重启回 Perpetua（MTK LK 不认该 reason）。
  2. TOPRGU `NONRST_REG2(0x10007024)` 直接写值（`/dev/mem` 可读写；经真实 `reboot`
     syscall 验证重启）：`0x40002004`（stage2+bit2）、`0x60002003`（stage3+mode3）均回
     Perpetua；`mtk_wdt` 的 reboot notifier（bit2）未使 LK 进 fastboot。注意 busybox
     `reboot` 在 initrd 不触发真实重启，需 tiny static 程序调用 reboot syscall。
  3. BCB `bootonce-bootloader`（写入 `/dev/sdc2` 前 32 字节，经真实 reboot）：LK 忽略，
     回 Perpetua，initrd 清空 BCB。
  4. BCB `boot-fastboot`（同样写入）：真实重启后 host **不再枚举任何 USB 设备**
     （无 fastboot/RNDIS/preloader），设备当前状态未知；可能停在 stock recovery UI、
     fastbootd 未拉起 USB、或低电关机/关机充电（需物理按键）。
- **设备当前状态（重要）**：USB 无枚举、`fastboot devices` 空、RNDIS 不在线；boot 分区
  内容仍是 `perpetua-p0-boot-builtin-ufs2.img`（#13）；misc 前 32 字节曾写入
  `boot-fastboot`（重启前确认，重启后未读到）。设备恢复建议（待用户/现场操作）：
  - 长按 Power（或 Power+Volume Down 组合键）进入 fastboot；进入后核对
    `fastboot devices`。
  - 若 BCB 导致反复进 recovery，进入 fastboot 后清除/恢复 misc（`stock/misc-stock.img`
    或写零 BCB）再刷 boot；恢复 boot 可用路线 A `artifacts/boot-nixos-push.img` 或新测试
    镜像 `perpetua-p0-boot-builtin-gpu-touch-kick.img`。
  - 未经明确授权不要写其它分区；misc 实验后需记录最终内容与恢复动作。
- 教训：Android/MTK 设备不能假设 Linux reboot reason 生效；BCB/reboot-mode 需真机验证，
  且需为设备失联预留物理恢复方案。后续自动 fastboot 需在设备恢复后继续验证（尤其电池
  电量与 `boot-fastboot` 是否真正触发 recovery fastbootd）。

## Denial Mobile 适配优先级（2026-12-31 重排）

按 Denial Mobile 默认应用集与 NixOS 服务需求重排（详见 `DENIAL-CEZANNE-REQUIREMENTS.md`
第 3.1 节）：Denial Mobile 需要 Files（持久化存储）、Gallery、Clock（RTC/闹钟唤醒）、
Phone（基带通话/短信 + 通话音频）、Sensors（传感器 hub/校准）、Camera（Snapshot +
libcamera-cezanne）；因此从“SoC 外设清单式 P0”转为“应用可用闭环优先”。

### 已完成（真机验证）
- 显示栈 + J10 面板点亮、双 pipe/120Hz 配置、卡片顺序 card0=mediatek-drm；
- Panfrost GPU probe/OPP；GT9896 触摸；MT6360 充电/OTG VBUS + MT6359 gauge；
- CPU DVFS/cpuhp/SVS；UFS、RTC/keys/AUXADC、USB/TCPC；Denial 桌面、NixOS rootfs 推送与 SSH。

### 当前高优先（按顺序推进）
1. **背光亮度/显示控制（P0，快速项）**：修复 `systemd-backlight@backlight:panel0-backlight`
   failed，确认面板背光 sysfs 可读写（设置应用亮度）。
2. **音频（P0，Denial Mobile 核心）**：AFE + MT6359 codec + 双 CS35L41/耳机（路线 A
   0018/0037/0038 参考；先播放/录音/铃声，再通话音频与 UCM/PipeWire）。
3. **传感器（P0）**：SCP sensor hub/校准链路，解决 `cezanne-sensor-cal` 的
   `sensor hub not up`；提供加速度/陀螺/接近/光线或接入 steinerd/iio-sensor-proxy。
4. **基带通信（P0）**：Perpetua 的 `mtk_ccci` 接入 MT6885/固件（boot 槽 md1img），
   配合 NixOS 的 cezanne-modemd/ModemManager/dmail；先 SIM/注册，再短信/通话/数据。
5. **持久化 rootfs + Phonewave 集成（P0）**：从 RAM rootfs 推进持久化 rootfs、只读
   固件/校准/NVRAM 挂载与 Phonewave 设备定义；支撑 Files/设置保存/日常使用。
6. **摄像头（P1 高优先）**：ISP6S/seninf + IOMMU LARB13/相关时钟电源，接 Snapshot/
   libcamera-cezanne；先传感器枚举与首帧，再拍照/录像。
7. **Wi-Fi/BT（P1，独立阻塞项）**：MT6635/CONNAC2 无 in-tree 驱动，按规范单独立项；
   当前用 USB RNDIS 过渡，不作为其他项前置。
8. **睡眠/唤醒 + RTC 唤醒、指纹/TEE、振动、Vulkan/120Hz（P1）**：按 Denial 日常体验
   逐项推进；显示 0026 golden/IOMMU/SMI 作为 suspend/camera 的 enabler，不单独前置。
9. **P2**：GNSS/NFC/FM/IR、APU/vcodec、Droidloom、HDR/10bit 等后置。

仓库交付：未 push 的 97 个 Perpetua 提交仍需按规范审核/整理，属于交付门禁，不阻塞
Denial Mobile 本机功能迭代；任何真机刷写继续仅限 `boot` 单分区并保留物理恢复路径。

## 持久化 rootfs 离线方案（未真机验证，userdata 写入需另行授权）

已将 RAM rootfs 流程扩展为可离线生成、可回退的持久化方案；以下均仅离线实现/检查，
**未刷写、未写 userdata、未真机验证**：

- `build/nixos-test/nixos-init`：启动探测 `/dev/disk/by-label/cezanne-root`；无 udev 时
  扫描 `/sys/class/block` 的 ext4 label。命中则 ext4 挂到 `/newroot`，校验
  `/sbin/init` 与 `/nix/store` 后挂 pseudo-fs 并 `switch_root`；缺失、挂载失败或校验
  失败均打印 `NIXOS-INIT` 日志并回退现有 44322/44323 RAM 接收流程。保留 misc BCB 清零、
  USB gadget/RNDIS+ACM、串口日志转发。支持 cmdline `cezanne.rootfs=persistent`（失败仍
  回退）与 `cezanne.rootfs=ram`（强制 RAM）。
- `build/nixos-test/make-rootfs-image.sh`：从 `artifacts/nixos-rootfs-cezanne.tar.zst`
  或解包 rootfs 目录生成 `LABEL=cezanne-root` 的 ext4 镜像，默认输出
  `artifacts/cezanne-rootfs.ext4`、6G；支持 `--input/--output/--size/--label` 或位置
  参数。非 root 时用 `unshare -r` 保证镜像内文件属主 0:0；用 `blkid -p` 校验
  LABEL/TYPE，用 `fsck.ext4 -fn` 校验文件系统；拒绝写块设备。
- `build/nixos-test/persistent-test-module.nix` + `expr-persistent.nix`：在
  `test-module.nix` 公共配置上把 `/` 设为 `/dev/disk/by-label/cezanne-root` ext4；原
  RAM tmpfs 覆盖移至 `ram-rootfs-module.nix` 并由 `expr.nix` 引入，默认 RAM 流程不变。
- `build/nixos-test/build-push-image.sh [--persistent] [--out PATH]`（或
  `PERSISTENT=1`）：仅持久化模式在 `BOOTARGS_EXTRA` 追加 `cezanne.rootfs=persistent`，
  默认输出 `artifacts/recovery-nixos-push-persistent.img`；无参数保持原 RAM 镜像输出
  与 cmdline。
- 离线验证：`sh -n`/`bash -n`、函数级假设备分支测试（持久化成功、挂载失败回退、
  标签缺失回退、RAM 强制模式）、小目录 rootfs 镜像生成 + `blkid`/`fsck` 校验；未构建
  完整 NixOS 闭包或真机验证。
- 真机前仍需授权步骤（均未执行）：用 `expr-persistent.nix` 重建 rootfs 并打包；
  `make-rootfs-image.sh` 生成镜像；明确授权后选择承载分区（写入 `userdata` 会清除原
  Android 数据，需先备份/确认）并写入镜像、核对 `blkid`；构建并授权刷入
  `--persistent` boot/recovery 镜像；验证首次挂载、stage2、fstab/remount、数据持久化，
  以及镜像缺失/损坏时的 RAM 回退。Phonewave `device.toml`/tail 集成未完成。
- 风险：ext4 文件属主 0:0 依赖 userns 映射；默认 6G 需按目标分区调整；initramfs 无
  udev 依赖 block 扫描识别 label；userdata 写入不可逆且需单独授权。
