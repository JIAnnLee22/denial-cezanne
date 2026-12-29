# cezanne — linux-perpetua Step 0 / P0 record draft

设备：Xiaomi Redmi K30 Ultra（M2006J10C，codename `cezanne`），SoC MT6885/MT6889
（`ro.board.platform=mt6885`，`ro.hardware=mt6889`，runtime DT model `MT6889Z/CZA`，
compatible `mediatek,MT6885`）。本文件只记录已查证事实；未验证项明确标注。

## 恢复路径与备份（已有，未修改）

- 非 A/B 设备；boot（64 MiB，`sdc42`）、recovery（128 MiB，`sdc1`）、misc 备份位于
  `denial-cezanne/stock/`：`boot.img`、`recovery-stock.img`、`misc-stock.img`；
  `docs/a0-recovery-inventory.md` 记录 SHA-256。boot 槽 `stock/boot.img` SHA-256
  `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`。
- 未经明确授权不执行任何分区写入/刷机/重启；真机测试前确认恢复路径与电量。

## 启动链与 stock FDT

- 原厂 boot.img：Android boot header v2，page 2048，kernel 0x40080000（gzip）、
  ramdisk 0x47c80000、dtb 0x4bc80000（198101 bytes）、AVB SHA256_RSA2048；
  boot 链适配器选用 `devices/boot/android-v2`（无 init_boot）。
- stock boot.img 解包 dtb：FDT magic 位于解包 dtb 段偏移 64；root `model = "MT6885"`、
  `compatible = "mediatek,MT6885"`，memory `0x40000000` size `0x3e605000`。
- 真机 Android 运行态 `logs/a0-dt-model.bin` / `a0-dt-compatible.bin` 记录
  model `MT6889Z/CZA`、compatible `mediatek,MT6885`，故 DTS `fdt-handoff` 同时匹配
  `stock-model = "MT6889Z/CZA", "MT6885"`。
- 主机 `devices/handoff/test` fixture：由上述 stock dtb 重建，补 `/chosen/linux,initrd-start/end`
  （0x47c80000–0x47d98000）；kernel range 0x40080000–0x48000000 为按 stock 加载地址取的
  临时值（**未从真机 /proc/iomem 采集，待首次真机启动确认**）。

## 参考内核 pin

- 参考仓库 `cezanne-linux-port` 锁定 commit `f6c3dfcdede1cb06cbd75449b7153b7b5d4f263f`；
  基于 Linux 7.3.1（`7.3.1-cezanne33`），84 个 in-tree 补丁 + OOT 驱动 + `dts/`。
- 仅作为设备证据；Perpetua 树（Linux 7.4.0，`perpetua/v7.4`）不引入 OOT/vendor/文本
  include/`of_machine_is_compatible`/`module_param` 使能硬件。

## 当前 Perpetua 进度（`cezanne` 分支，HEAD `b99307b56`，本地未 push）

基于 `perpetua/v7.4`（`bdc940b88`），已集成 25 个本地提交（全部位于
`origin/perpetua/v7.4` 之上、未 push；分支未设 upstream；主工作树干净），
全部经子代理离线验证：

| 提交集 | 数量 | 内容 |
|---|---|---|
| 设备骨架/board/handoff/config | 5 | `devices/cezanne`（boot=android-v2）、MT6885 SoC 基础 dtsi、板级 dts（memory/reserved-memory/bootargs/fdt-handoff）、arm dt-bindings、`mt6885.config` |
| pinctrl | 4 | binding（required 属性已按评审修正）、驱动、dts 节点、config |
| clock | 5 | binding（含 reset）、onecell 表容量修正、驱动、dts 控制器、config |
| pmdomain | 4 | binding、驱动、dts 电源域、config |
| LVTS thermal | 7 | LVTS/efuse binding、驱动（MSR 全测量周期、深度挂起重编程）、dts 传感器与热区、config |

- 离线验证（各提交集均执行）：`devices/config cezanne`、`Image modules dtbs`（含 `W=1`）
  无新增 warning/error；`devices/check cezanne OBJDIR BASE` 通过（含 dt-schema、handoff
  identity，例外记录于 `devices/cezanne/dt-schema.known`）；`handoff/test` 三组断言
  0/2/2；`scripts/checkpatch.pl` 仅新文件 `FILE_PATH_CHANGES` 警告。
- 已验证（离线）：以上构建/检查/交接链路；LVTS thermal（binding/驱动/dts 传感器与
  热区/config）已集成，仅离线验证；Perpetua 内核**尚未真机启动**。
- 未验证/未移植（P0 剩余）：真机首次启动、显示/DSI/面板、USB/TCPC/充电/电池、触摸
  GT9896、Panfrost、CPU DVFS/cpuidle/SVS、IOMMU/SMI。
- 不在 P0：modem/CCCI、camera、APU、指纹、音频（P1/P2）；MT6635 Wi-Fi/BT（CONNAC2）
  无 in-tree 驱动，按规范独立立项。

## 真机路线 A 验证（参考内核 7.3.1-cezanne33，非 Perpetua）

- `fastboot flash recovery artifacts/recovery-nixos-push.img` 成功（仅 recovery 单分区，
  经授权）；设备运行 Linux `7.3.1-cezanne33` + NixOS RAM rootfs，SSH `172.16.42.1` 可达。
- 已验证：`mediatek-drm` / `panel-xiaomi-j10` / backlight 日志正常；Denial 会话绘制
  `DSI-1 1080x2400 @121.718Hz` Welcome 窗口；屏幕目视确认仍待用户。
- `mtk-power-controller ... Timed out. Forcing sync_state()` 为历史已知常规提示。
- 以上是路线 A 参考内核的证据，不构成 Perpetua 真机验证；recovery 分区当前为测试
  镜像，恢复原厂需另行授权 `bash build/nixos-test/run.sh stop`。
