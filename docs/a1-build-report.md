# A1 离线基线构建报告

日期：2026-12-25
状态：内核/模块/DTB/initramfs/boot 样品与固件包构建成功并通过离线镜像检查；Mesa 配套构建阻塞（见 `docs/a1-mesa-status.md`）；**未执行任何手机写入/刷机/重启**。

## 1. 构建输入（锁定）

| 项 | 值 |
|---|---|
| 内核源码 | mainline `linux-7.3.1.tar.xz`（sha256 `fa595aad93734f829c963c2a90ef7c3673224fd7fdae7b49406e397cde2de231`） |
| 仓内补丁 | `linux/patches/0001…0083` + `9999-DEBUG-early-ramlog-markers.patch`（84 个，来自 cezanne-linux-port `f6c3dfc`） |
| 内核配置 | `linux/packaging/linux-cezanne/config`（sha256 `590dbb7caffb38c642b9f61d6e2bbb6a48ccd7ad1e00dcd0ef3216c1f8f78150`） |
| PKGBUILD | `linux/packaging/linux-cezanne/PKGBUILD`（sha256 `13ec2b250d784b506dc061f0536764ec3522470a78d85f417a66ec39cf7df615`） |
| MediaTek 连接驱动 | 7 个 MotorolaMobilityLLC GPL 仓库，commit 见 `manifest.lock`（全部 SHA256 `SKIP`，按 commit pin） |
| 原厂 boot 模板 | `stock/boot.img`（sha256 `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`） |
| 固件提取源 | `stock/miui-V14.0.5.0.SJNCNXM/stock-firmware.tar.zst`（sha256 `1b83a695ffc9bea09c21681a6116b30e25eec7869ca01ad19fdbceafc0c3b53a`） |

## 2. 主机环境与构建偏差（NixOS 27.05 x86_64，无 `/etc/makepkg.conf`、无 `/bin/bash`）

构建使用 `nix shell` 固定工具链（clang/lld/llvm 21.1.8、make 4.4.1、python 3.14.7、bc 1.08.2、dtc 1.8.1、fakeroot 1.38.1、pacman/makepkg 7.1.0、binutils/elfutils 等）与本地派生配置 `build/makepkg-host.conf`（保留原 `makepkg-host.conf` 的 `CARCH=aarch64`、`CHOST`、`OPTIONS`、`PKGEXT=.pkg.tar.xz` 设置，仅改写 NixOS 不存在的 `/etc/makepkg.conf` 依赖和下载工具路径）。以下环境修正均记录在 `build/run-linux-cezanne*.sh`：

1. **clang 目标/主机分发**：Nix clang wrapper 对内核 `--target=aarch64-linux-gnu` 目标编译会注入 `-nostdlibinc` 并以 `-Werror=unused-command-line-argument` 失败，同时 `-nostdinc` 下缺少 clang 内置头（`arm_neon.h`）。`build/fakebin/clang` 将带 `--target=aarch64*` 的编译分发给 `clang-unwrapped 21.1.8` 并显式加 `-resource-dir`/`-isystem` wrapper 的 resource-root include；host tools 仍走 wrapper clang（需要 Nix glibc 头）。未修改内核源码或 config。
2. **host `certs/extract-cert` OpenSSL**：设置 `PKG_CONFIG_PATH=$(nixpkgs#openssl.dev)/lib/pkgconfig` 与 `LD_LIBRARY_PATH=$(pkg-config --variable=libdir libcrypto)`。
3. **kallsyms 收敛**：首次/再次构建在 `vmlinux.unstripped` 阶段报 `Inconsistent kallsyms data`。`KALLSYMS_EXTRA_PASS=1` 会多跑一遍链接，但 lld 在 `--fix-cortex-a53-843419` 下会为长跳转插入合成符号 `__CortexA53843419_*`，每次重链多一个符号并逐次偏移，仍不收敛。`build/fakebin/ld.lld` 对本机 `ld.lld 21.1.8` 去除 `--fix-cortex-a53-843419` 参数（MT6885 为 Cortex-A55/A77，不含 A53，不受该勘误影响；内核 config 保持原样），最终链接与 kallsyms 一致。
4. **构建恢复**：kallsyms 问题修复前，一次完整清洁构建已跑完源码解包/补丁/config 与全部对象编译并在链接失败；修复链接器后通过 `build/run-linux-cezanne-resume.sh` 复用同一已 prepare 源码树完成剩余构建与打包（原始 `PKGBUILD` 被 `source` 并仅将 `prepare()` 覆盖为 no-op，避免重新解包与重复编译；未改上游仓库文件）。`build/run-linux-cezanne.sh` 已同步纳入 ld.lld 修补，用于后续干净重建。

**说明**：未添加 `-i`，未执行任何 `pacman -U`、安装脚本或手机写入命令；makepkg 仅在主机打包（`.INSTALL` 与 boot 自动写 hook 未执行）。

## 3. 产物（`artifacts/`）

| 文件 | 大小（bytes） | SHA-256 |
|---|---:|---|
| `packages/linux-cezanne-7.3.1-33-aarch64.pkg.tar.xz` | 34,011,956 | `113540d0ac8be58d0d00945bf31410510db6e1079ae7f97d3bd52f961da619bd` |
| `packages/cezanne-firmware-20261108-1-any.pkg.tar.xz` | 1,278,112 | `5baf5968842aa8d564054a8b7fed501c05e0866c0740326437d6a82217b9cd0d` |
| `boot-cezanne-7.3.1-33-aarch64.img`（离线 boot 样品，取自包内 `/usr/lib/cezanne/boot.img`） | 67,108,864 | `bd81dcfa3cd5c2c090203daee6bfd1c8a6b99e28d6d9162fc34c0d6d4b15297b` |
| `cezanne-7.3.1-33.dtb`（`/usr/lib/modules/7.3.1-cezanne33/cezanne.dtb`） | 68,589 | `b02896ea8e63715dda4ea1bda0f5b65aec712b77dc2df5a0cc8cc13211504fca` |

内核包内容（`logs/linux-cezanne-pkg-contents.txt`，972 个文件）：
- `usr/lib/modules/7.3.1-cezanne33/Image`（32,438,784 bytes，arm64 Image：`MZ` + offset 0x38 `ARM\x64`，含版本字符串 `7.3.1-cezanne33`）；
- `usr/lib/modules/7.3.1-cezanne33/` 下 959 个 `.ko` 模块；抽样模块（`extra/apu/cezanne-apu.ko`）vermagic 为 `7.3.1-cezanne33`；`modules.map` 列出的树外模块全部存在（含 `src/out-mainline/*` 的树内模块已安装到 `kernel/drivers/...`）；
- `usr/lib/cezanne/boot.img`（64 MiB 离线 boot 样品）；
- `usr/lib/cezanne/cezanne-flash-boot`、`usr/share/libalpm/hooks/90-cezanne-boot.hook`、`.INSTALL`（存在但构建期未执行；**切勿在获授权前安装此包到手机**）。

固件包内容（`verify` 已检查）：175 个 `usr/lib/firmware/` 文件，含 CONNSYS Wi-Fi/BT/FM、CS35L41 bottom/top 固件、`aw8697_haptic.bin`、`mediatek/cezanne/mdota/*`、`mediatek/cezanne/gnss-l{1,5}.bin`、`mediatek/mt6885/scp.img`；无 `.INSTALL`。

## 4. 镜像检查记录（`logs/a1-boot-unpack.txt`、`logs/a1-boot-avb.txt`、`logs/a1-verify.json`，13/13 检查通过）

| 项 | 候选 boot.img | 原厂 boot.img | 判断 |
|---|---|---|---|
| header version | 2 | 2 | 一致 |
| page size | 2048 | 2048 | 一致 |
| kernel load addr | `0x40080000` | `0x40080000` | 一致 |
| ramdisk load addr | `0x47c80000` | `0x47c80000` | 一致 |
| tags load addr | `0x4bc80000` | `0x4bc80000` | 一致 |
| dtb size / address | 198,101 / `0x4bc80000` | 198,101 / `0x4bc80000` | 一致；候选 dtb section 与原厂逐字节相同（sha256 `4863a235…`） |
| cmdline | `bootopt=64S3,32N2,64N2 buildvariant=user` | 同 | 一致 |
| kernel / ramdisk（unpack） | 13,921,684 / 3,429 bytes（gzip 内核 + nolibc initramfs） | 17,394,181 / 1,142,983 | 候选结构合法；shim+自建 DTB+Image 打包，使用原厂 dtb section 作模板段 |
| AVB footer | v1.0，Image size 67,108,864，Original image size 14,127,104，VBMeta 512 B，`Algorithm: NONE`，partition `boot` | AVB SHA256_RSA2048 签名 | 离线检查通过；**不可直接刷写**（只作样品，真机刷写/启动需另行授权与恢复评审） |
| 分区边界 | boot 分区 64 MiB，镜像恰为 64 MiB，未超边界 | 64 MiB | 通过 |

无运行时/真机启动验证：`REQ-03` 及 A2/A3 均待授权，未执行。

## 5. 未完成项 / 风险

1. **A1.4 Mesa**：G77/PanVK Mesa 26.2.6 + 0001–0018 补丁已验证 18/18 可应用；NixOS 主机交叉构建因 nixpkgs 交叉 GCC 16 在 libgomp `target.c` 的 `-Werror=format-truncation` 失败而阻塞（`docs/a1-mesa-status.md`、`logs/gcc-cross-build.log`、`logs/mesa-build.log`）。需在 Arch Linux x86-64 或 Arch ARM chroot 环境重试。
2. **Bootloader 状态**：已确认解锁（`/proc/cmdline` 的 `androidboot.vbmeta.device_state=unlocked`、`verifiedbootstate=orange`；运行态 getprop 被模块掩盖为 locked/green，见 `docs/a0-device-baseline.md`）。真机启动/刷写仍须按方案 2.2 单独授权并评审恢复/停止条件。
3. **完整线刷恢复包**：官方 fastboot ROM 下载中（`stock/rom/cezanne_images_V14.0.5.0.SJNCNXM_20230705.0000.00_12.0_cn_1342c50d37.tgz`，`aria2c` 多线程续传；本报告时已完成约 5.6 GB / 5.68 GB，未校验/解包）。已具备原厂 boot 与关键分区备份、固件提取结果。
4. **构建复现性说明**：本次最终产物来自“清洁解包/补丁/config + 全量对象编译”后的恢复打包（修复链接器后只重跑链接与后续步骤）；`build/run-linux-cezanne.sh` 已包含全部修正，可在干净目录重跑验证（尚未在最终修正后完整重跑一遍全流程）。Kallsyms/lld 参数去设仅影响链接布局（去除 A53 勘误 veneer），未改 config/源码；后续应在 Arch 环境或权威工具链上复核产物哈希。
5. **未做真机测试**；不得将本报告产物标记为“可直接刷机/已移植完成”。

## 6. 归档位置

- 构建日志：`logs/linux-cezanne-build.log`（修复前失败）、`logs/linux-cezanne-failed-kallsyms.log`、`logs/linux-cezanne-resume.log`（成功打包）、`logs/vmlinux-link-test.log`、`logs/cezanne-firmware-build.log`、`logs/mesa-*.log`、`logs/gcc-cross-build.log`
- 校验：`logs/a1-verify.json`、`logs/a1-verify.out`、`logs/a1-boot-unpack.txt`、`logs/a1-boot-avb.txt`、`logs/linux-cezanne-pkg-contents.txt`
- 清单：`manifest.lock`、`artifacts/SHA256SUMS`
