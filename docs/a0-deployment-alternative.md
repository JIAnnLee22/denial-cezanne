# A0.4 super 分区依赖与替代部署设计

状态：设计决策（A 阶段，不执行真机部署；所有分区写操作仍禁止）

## 事实（证据）

1. 现有 cezanne-linux-port 的集成 fstab 把原厂 `super` 分区当作 swap 使用：
   - `linux/system/cezanne-base/etc/fstab:6-7`：`LABEL=arch-swap none swap ...`，注释 “Swap on MIUI's old super partition (same UFS device)”。
   - `linux/boot/installer/to-btrfs/fstab.btrfs:6-7` 同样配置。
   - `HARDWARE.md:143-146` 明确说明固件需在 `super` 被重用前采集（“the port's fstab makes it swap”）。
2. 本机 `super` 为单分区容器（9,126,805,504 bytes，`/dev/block/sdc47`，无 A/B slot）；vendor 固件所需内容已从运行中的 stock 系统离线采集到 `stock/`（`stock-firmware.tar.zst`、`vendor-stock.tar`、`scp1.img`），不依赖设备端 `super` 继续存在。
3. 需求方案 2.2 明确：不修改分区表/原厂固件分区、不运行原项目默认安装流程（内核包自动写 boot 钩子；`super` 作 swap）；应保留原厂固件及分区布局，另行设计并审查部署策略。

## 决策：保留原厂分区布局，禁止复用 super

- **不把 `super` 改为 swap/repurpose**：保留 `super` 中 MIUI vendor 及原厂布局；后续若上机，固件优先使用本机采集的 `stock-firmware.tar.zst` 构建的本地 `cezanne-firmware` 包（不分发），或按 phonewave 的 `stock-firmware` 思路只读挂载 vendor；两者都不写 `super`。
- **swap 方案**：不安装仓库的 `LABEL=arch-swap` fstab 条目；如需 swap，仅使用 zram，或在 `userdata` 根文件系统内使用 swapfile（可选，默认关闭以降低写入与风险）。
- **部署根文件系统位置（后续获授权再实现）**：参照原项目早期/phonewave 思路将 rootfs 放在 `userdata` 内的独立子卷/文件系统/loop 镜像（例如 btrfs 子卷或 ext4 镜像文件），保留 `super` 与其余原厂分区；`boot` 分区仅在明确授权后通过显式命令更新（不走 `pacman` 自动钩子）。
- **禁用自动写 boot**：离线构建只产出 `.pkg.tar.xz` 与 boot 样品；未来设备端不安装带 `90-cezanne-boot.hook`/`cezanne-flash-boot` 的包，或先移除 hook 与 flash 脚本并把部署流程改为人工审查的独立步骤。
- **保留的只读原厂分区**：`preloader*`、`lk*`、`tee*`、`gz*`、`sspm*`、`spmfw`、`mcupm*`、`md1img`、`audio_dsp`、`scp*`、`vbmeta*`、`dtbo`、`nvdata`、`nvcfg`、`persist`、`protect*`、`nvram`、`super`。默认只读访问。
- **数据与固件不公开**：`stock/` 目录含设备校准/标识数据与厂商固件，仅本地保留，不提交/不发散。

## A 阶段验收影响

A0.4 通过条件：确认原项目存在 super swap 依赖（已列证据）并给出不依赖 super 的部署设计（本文件）。后续 A1 离线构建仍需注意：
- `linux-cezanne` 构建仅读取本地 `stock/boot.img`（原厂 dtb section），不读取/不写 `super`；
- `cezanne-firmware` 构建使用本地 `stock-firmware.tar.zst`，不访问手机；
- 所有构建不安装包、不触发 hook、不调用 fastboot/adb 写入命令。
