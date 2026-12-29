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

## 当前 Perpetua 离线状态（截至首个 P0 提交集）

- `devices/cezanne` 已注册（boot=android-v2）；`arch/arm64/configs/mt6885.config` 存在；
  `mt6885.dtsi` 仅有 CPU/缓存/GICv3/timer/PSCI/固定时钟等最小 SoC 基础；
  `mt6885-xiaomi-cezanne.dts` 含 memory/reserved-memory/bootargs/fdt-handoff。
- 已验证：`devices/config cezanne`、`Image modules dtbs` 无新增 warning/error、
  `devices/check cezanne OBJDIR BASE` 通过（dt-schema 仅接受 chosen/fdt-handoff 被
  dt-schema 内建 chosen schema 拒绝这一条，记录于 `devices/cezanne/dt-schema.known`）、
  `handoff/test` 本机 0 / 跨设备 2。
- 当前功能矩阵（Perpetua 树）：全部外设/显示/触摸/USB/充电/电池/传感器/modem/camera
  均未验证、尚未移植（仅离线构建与 handoff 检查通过）。
