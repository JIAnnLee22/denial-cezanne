# A0.3 源码锁定与审查

审查方式：浅克隆（`--depth=1`）+ 只读静态检查；未执行任何设备写入或安装脚本。
原始仓库位于 `src/`（不提交）。

## 锁定版本（详见 `manifest.lock`）

| 仓库 | 分支 | Commit | 许可证 | 用途 |
|---|---|---|---|---|
| DrShadow34/cezanne-linux-port | main | `f6c3dfcdede1cb06cbd75449b7153b7b5d4f263f` | 顶层 MIT；`linux/` GPL-2.0-only；补丁随上游 | 路线 A 内核/DTB/shim/Mesa/硬件服务 |
| denialwm/linux-perpetua | perpetua/v7.3 | `18f06e51ea76794046fc8ad9c080e6f0d93037ef` | GPL-2.0 WITH Linux-syscall-note | 路线 B 目标内核（基线 7.3.10） |
| denialwm/phonewave | main | `01f2aba85e9a7b5390eb015a11fbf39e64bb8406` | MIT（部分文件 LGPL-2.1+ / GPL-2.0-only） | 路线 B 设备/镜像/服务 |
| denialwm/denial | main | `ffdf3ffcdad38e533ae99e55d0afa54c90915ef9` | GPL-3.0-or-later | Denial Wayland 桌面 |
| 参考：MiCode/Xiaomi_Kernel_OpenSource | cezanne-r-oss | `9be022c0db171ac622e528752410d613c0e4e64d` | GPL-2.0 | 硬件寄存器/设备树参考（4.14.186） |
| 参考：denialwm/denial-apps | HEAD（未克隆） | `8ddbc4a2837b63fd9d6f862a7705cdcc6db5cc54` | 随应用 | 原生应用（后续） |
| 参考：denialwm/droidloom | HEAD（未克隆） | `e5746b5f399f56400b50ef8250396c2a86cbbc8f` | 随项目 | Android 环境（P2） |

## cezanne-linux-port 审查要点

- 内核基线：mainline **7.3.1**（`linux/packaging/linux-cezanne/PKGBUILD` `_kver=7.3.1`，`pkgrel=33`，内核 release `7.3.1-cezanne33`），补丁目录 84 个文件（0001–0083 + `9999-DEBUG-early-ramlog-markers.patch`）。
- 构建：`PKGBUILD` 使用内核 tarball（sha256 固定 `fa595aad…`）+ 7 个 Motorola Mobility GPL 仓库（全部按 commit pin，`sha256sums=SKIP`）+ 树内补丁/DTS/13 个树外驱动 + CONNSYS 模块；`ARCH=arm64 LLVM=1`，initramfs `init` 用 arm64 目标 nolibc 编译并自检 `__NR_mount == 40`；`mkboot-mainline.sh` 打包 Android v2 boot.img（shim + 自建 DTB + gzip Image + nolibc init，原厂 boot 的 dtb section 作为模板段，AVB footer `--algorithm NONE`）。
- 主机依赖：`clang lld llvm bc cpio perl python dtc mkbootimg android-tools git rsync`；另隐式需要 `make gzip cpp sed coreutils tar`；固件需要 `lpunpack simg2img debugfs zstd`。
- **必须的输入**：`stock-boot.img` 需手动放到 `linux/packaging/linux-cezanne/`（构建时读取其 dtb section）；本工作区已备好匹配的原厂 `stock/boot.img`（sha256 `1b9b24…`）。
- **自动写 boot 风险**：`linux/packaging/linux-cezanne/90-cezanne-boot.hook:1-10` 在安装/升级包时触发 `/usr/lib/cezanne/cezanne-flash-boot`；该脚本 `cezanne-flash-boot:9-21` 会 `dd` 写 `/dev/disk/by-partlabel/boot`。**A 阶段只构建、不安装、不触发钩子**；后续上机必须拆除此 hook 或改为显式授权执行。
- **super 分区依赖**：`HARDWARE.md:143-146` 说明固件从 super 内 vendor 提取且“before `super` is reused (the port's fstab makes it swap)”；`linux/system/cezanne-base/etc/fstab:6-7` 含 `LABEL=arch-swap`（注释写明 Swap on MIUI's old super partition）；`linux/boot/installer/to-btrfs/fstab.btrfs:6-7` 同。替代设计见 `docs/a0-deployment-alternative.md`。注意 `cezanne-base` 的 PKGBUILD 会跳过安装 `etc/fstab`，该 swap 依赖来自方案/安装流程而不是包本身；我们的替代方案明确不采用该 fstab。
- **固件**：`linux/firmware/collect-stock-firmware.sh` 只读采集 `super`（或镜像）内 vendor 的 `/firmware`、`/etc/mdota`、`/lib64/libmnl.so` 与 `scp1`；`linux/firmware/PKGBUILD` 声明固件不可再分发（`LicenseRef-vendor-firmware`），本工作区已在 `stock/` 本地完成采集并通过 GNSS 摘要校验。
- **许可证/合规**：仓库顶层 MIT；`linux/` GPL-2.0-only；MTK 连接驱动来自 Motorola GPL 发布；`software-patches/mesa` 补丁随 Mesa MIT；不得再分发厂商固件与设备校准数据。

## 路线 A / B 相关审查摘要（phonewave、denial、linux-perpetua）

- **phonewave**：设备模板 `devices/pissarro/`（`device.toml`、`boot/build-boot.sh`、`[boot] running=false bootloader=true` 门控）；`image/build`、`image/pack`、`image/boot-tail`、`image/install-userdata`、救援 `image/fastboot/fastboot.c` 均需人工显式触发；`devices/boot/android-v2` 保留 stock DTB/AVB 模板并支持 `--tail`；`image/recipes/mesa-denial/PKGBUILD` 基线为 mesa main `98a55f4…` + Valhall v9 JM 补丁（无 G77 model 条目，且与 cezanne 的 26.2.x 补丁集重叠冲突，A 阶段不混用）。
- **denial**：Rust compositor + Flutter shell；ARM64 交叉构建需 `DENIAL_ARM64_SYSROOT`（`tools/alarm-sysroot`）、`gen_snapshot` 保持 x86_64 而 `libflutter_engine.so` 为 aarch64（docs/CROSS_BUILDING.md）；`denial-session --check` 在 `packaging/arch/denial-session:487-528` 校验 compositor/bundle/DRM/render 设备；许可证 GPL-3.0-or-later。
- **linux-perpetua**：基线 7.3.10；`devices/config` 合并 config fragment，`devices/boot/android-v2` 支持 gzip/LZ4/raw 与 `--dtb`，`fdt-handoff`（`arch/arm64/kernel/fdt-handoff.c` + binding yaml）用内置 DTB 接管 LK 传入 DTB；全树 **无任何 mt6885 适配**（grep 零命中）；现有 MT6877/MT6897 可复用框架但缺少 MT6885 clk/pinctrl/pm-domain/LVTS/MCUPM/SVS 数据，显示走 mediatek-dpu 而 cezanne 走 mediatek-drm。
- **自动写分区检查**：phonewave 的写入脚本仅由人工命令触发（如 `image/install-userdata:47` dd userdata、`image/boot/flash.sh:213` fastboot flash、`tools/phone-slot-switch:134`），phonewave-boot 受 `[boot] running` 限制；linux-perpetua 树内无刷机脚本；denial 无设备写入脚本。所有项目 A 阶段仅用于静态参考/离线编译，不运行其写设备逻辑。

## 审查结论

四个项目均可在本地锁定版本并离线审查/构建；A 阶段无需运行任何手机写入操作。最大风险项：cezanne-linux-port 的自动刷 boot 安装钩子（必须禁用/隔离）、mesa 两套补丁冲突（选 cezanne 26.2.x 基线）、以及 linux-perpetua 对 MT6885 零适配需在 B 阶段系统性移植。
