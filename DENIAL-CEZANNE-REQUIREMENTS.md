# Denial Mobile × Redmi K30 至尊纪念版移植需求方案

| 文档信息 | 内容 |
| --- | --- |
| 文档版本 | v1.0 |
| 编制日期 | 2026-12-25 |
| 目标设备 | Redmi K30 至尊纪念版（M2006J10C / cezanne） |
| 平台 | MediaTek Dimensity 1000+（MT6889，厂商内核平台名 MT6885）、ARM64 |
| Bootloader | 用户已确认解锁 |
| 开发路线 | A：现有 cezanne Linux + Denial；B：合并至 Linux Perpetua + Phonewave |
| 当前状态 | 需求与技术方案；未编译验证、未真机测试、未执行刷机 |

## 1. 项目背景与目标

本项目旨在将 Denial Mobile 移植到已解锁 BL 的 Redmi K30 至尊纪念版，使设备能够运行原生 GNU/Linux、Denial Wayland 桌面及必要移动端服务，并逐步建立与 Denial 官方设备一致的内核构建和系统集成体系。

小米公开的 Android 11 内核分支 cezanne-r-oss 基于 Linux 4.14.186，适合作为设备树、寄存器、面板和外围硬件的参考，不作为最终内核基线。第三方 cezanne-linux-port 项目报告其基于 Linux 7.3.1 的移植已实现显示、触摸、Panfrost/PanVK、UFS、Wi-Fi、音频等功能，可大幅减少从零适配成本。Denial 官方 Linux Perpetua 和 Phonewave 已支持 MT6877 的 pissarro、ivan 等设备，提供了较成熟的设备组织和构建范式。

**核心策略：先验证应用与图形兼容，再完成底层合并。** 路线 A 达标之前不强制替换现有内核、Mesa、启动 shim 或设备服务；路线 B 在 A 完成后独立推进。

> 证据等级：既有项目源码和作者硬件测试记录属于参考证据；本手机上的构建、启动和功能均尚未独立验证。不得将作者报告等同于本项目验收通过。

## 2. 范围与操作边界

### 2.1 范围内

- 审查、锁定并对比相关开源仓库，编制硬件支持矩阵。
- 搭建 ARM64 编译环境，离线构建内核、模块、Mesa 和诊断镜像。
- 验证现有 cezanne Linux 与 Denial 的 DRM/KMS、EGL、GBM、GLES、DMA-BUF 兼容性。
- 在得到单独授权且具备恢复条件的真机环境中验证 Denial 桌面。
- 逐步合并 MT6885 SoC、设备及 GPU 补丁至 Perpetua。
- 适配 Phonewave 设备配置、用户空间服务、启动镜像及版本管理。
- 根据稳定性决定是否继续适配 Droidloom 和完整手机功能。

### 2.2 禁止及暂不包含

- **当前授权仅包含研究、代码开发及离线构建，不执行任何实际刷机、临时启动自定义镜像、重启设备或写入手机分区。**
- 不运行 fastboot flash、fastboot boot、刷机脚本、设备端安装钩子或任何会写入分区的命令。
- 不修改 preloader、lk、tee、vbmeta、dtbo、分区表或原厂固件分区；不切换活动槽位；不关闭安全验证来绕过测试失败。
- 不运行现有移植项目默认安装流程：其内核包包含自动写 boot 的钩子，且原项目可能将 super 用作 swap。应保留原厂固件及分区布局，另行设计并审查部署策略。
- 不重新分发厂商固件、独立设备校准文件或设备唯一标识数据。
- 不承诺所有功能均可替代 MIUI；不把未验证的快充、电话、指纹或休眠功能纳入首个桌面里程碑。

此后每次计划涉及真机启动或写入操作，都应单独征得设备持有人明确同意，提供备份、恢复和停止条件。本文本身不包含刷写命令。

## 3. 功能需求与目标等级

优先级（2026-12-31 按 Denial Mobile 必需能力重排）：P0 = Denial Mobile 核心功能/日常使用立即必需；P1 = 完整体验与稳定性高优先；P2 = 后续扩展。阶段 A、B 各有独立验收门槛。

| ID | 需求 | 阶段 | 优先级 | 验收指标 |
| --- | --- | --- | --- | --- |
| REQ-01 | 可复现构建 | A/B | P0 | 固定源码提交、依赖版本、配置和补丁序列；干净环境构建成功 |
| REQ-02 | 原厂设备信息与镜像基线 | A | P0 | 获取 MIUI 版本、内核、分区布局、匹配 stock boot 的 SHA-256 与解包结果 |
| REQ-03 | 内核及 USB 调试 | A/B | P0 | 内核能到达用户空间；USB 网络或串行日志可用；保留失败日志 |
| REQ-04 | 原生显示 | A/B | P0 | AMOLED 1080×2400，稳定 60Hz，Atomic KMS、XRGB8888 可用 |
| REQ-05 | GPU 加速 | A/B | P0 | 识别 G77，硬件 GLES ≥3.0，GBM/EGL 正常，DMA-BUF 共享成功 |
| REQ-06 | 触摸输入 | A/B | P0 | GT9896 正常识别，通过全屏触摸、滑动、至少双点触摸 |
| REQ-07 | Denial 桌面 | A/B | P0 | preflight 通过或非阻塞项已解释；启动、应用、旋转、切换与退出均正常 |
| REQ-08 | 电池保护与温控 | A/B | P0 | 电池状态可读、热区可读并确认保护策略，基础充电安全验证后才长时间运行 |
| REQ-09 | 存储及网络 | A/B | P0（存储）/ P1（Wi-Fi/BT 阻塞，独立立项） | UFS、文件系统、Wi-Fi 连接及蓝牙发现；不得破坏原厂数据 |
| REQ-10 | 音频及振动 | A/B | P0（音频）/ P1（振动） | 音量可控、播放录音及通话音频正常、振动反馈，保护及设备校准不失效 |
| REQ-11 | Vulkan / 120Hz | A/B | P1 | PanVK 枚举并通过基础渲染；60/120Hz 切换后无异常 |
| REQ-12 | 统一 Perpetua 内核 | B | P0 | MT6885 配置、设备树及必要补丁可通过项目配置和编译检查 |
| REQ-13 | Phonewave 兼容 | B | P0 | 设备识别、固件挂载、启动/救援逻辑、模块与镜像匹配 |
| REQ-14 | 睡眠及唤醒 | B | P1（高优先） | 循环测试无死机；记录待机电流及未实现节能项目；RTC 唤醒可用 |
| REQ-15 | Droidloom | B | P2 | Binder 等内核接口满足选定版本，启动 Android 环境及测试应用 |
| REQ-16 | 通信（电话/短信/移动数据） | B | P0 | 基带识别、SIM 注册、通话/短信/数据链路及 ModemManager/dmail 可用 |
| REQ-17 | 传感器（Sensors/自动旋转） | B | P0 | 传感器 hub 启动、校准加载成功，加速度/陀螺/接近/光线数据可用 |
| REQ-18 | 摄像头（Snapshot/libcamera） | B | P1（高优先） | ISP6S/seninf 与传感器枚举、首帧、拍照/录像在 Denial Camera 可用 |
| REQ-19 | 指纹及 TEE | B | P1（高优先） | 锁屏指纹解锁与 TEE 服务可用；失败时明确禁用且不阻塞启动 |
| REQ-20 | 持久化根文件系统与 Phonewave 集成 | B | P0 | rootfs 持久化、固件/校准只读挂载、模块与镜像匹配，不再仅依赖 RAM rootfs |
| REQ-21 | 背光亮度与显示控制 | B | P0 | 背光 sysfs 可读写，systemd-backlight 不失败，设置应用可调亮度 |
| REQ-22 | 振动/马达（AW8697） | B | P1 | 触摸/铃声振动可控，evdev/FF 接口可用 |
| REQ-23 | GNSS/NFC/FM/IR、APU/vcodec 等 | B | P2 | 各项独立立项，不影响 Denial Mobile 核心闭环 |

### 3.1 Denial Mobile 适配优先级（当前执行顺序）

依据：Denial Mobile 默认应用集为 Files、Gallery、Clock、Phone（通话/短信）、Sensors，
Camera 由 Snapshot 提供（`nixos/packages/denial-apps.nix`、`nixos/modules/cezanne.nix`、
`docs/nixos-modem-apps.md`）。现有 Perpetua 基线已完成显示/GPU/触摸/Denial 桌面、
电池充电/温控、RTC/按键/AUXADC、UFS、CPU DVFS/SVS 与 USB/TCPC，因此优先级从“SoC 外设
完整性”转为“Denial Mobile 应用可用闭环”。

| 优先级 | 项目 | 对应 Denial Mobile 能力 | 状态/阻塞 |
| --- | --- | --- | --- |
| P0 立即 | 音频（AFE + MT6359 codec + CS35L41/耳机） | 通话铃声、音乐/视频、麦克风、Phone 通话音频 | Perpetua 未移植；路线 A 补丁 0018/0037/0038 + OOT AFE 参考 |
| P0 立即 | 基带/通信（mtk_ccci + dmail + ModemManager） | Phone 通话/短信/移动数据 | 已有 NixOS modem 用户态，但 Perpetua 缺 MT6885 CCCI/固件支持，`cezanne-modemd` inactive |
| P0 立即 | 传感器（SCP sensor hub + 校准/steinerd 或 in-tree IIO） | Sensors 应用、自动旋转 | `cezanne-sensor-cal` 报 `sensor hub not up`；需 SCP/传感器链路 |
| P0 立即 | 背光亮度与显示控制 | 设置亮度、systemd-backlight | 当前 `systemd-backlight@backlight:panel0-backlight` failed |
| P0 立即 | 持久化 rootfs + Phonewave 设备集成 | Files/Gallery/设置保存、固件与 NVRAM | 目前 RAM rootfs 推送；需持久化 rootfs/分区与 Phonewave 集成 |
| P1 高优先 | 摄像头（ISP6S/seninf + Snapshot/libcamera-cezanne） | Camera 应用取景/拍照 | 用户态已打包；Perpetua 缺摄像头内核栈/IOMMU LARB13 |
| P1 高优先 | Wi-Fi/BT（MT6635/CONNAC2） | 设置 Wi-Fi/蓝牙、通知/网络 | 无 in-tree 驱动，按规范独立立项；当前 `cezanne-wifi`/wpa_supplicant failed，RNDIS 过渡 |
| P1 高优先 | 睡眠唤醒/s2idle + RTC 唤醒 | Clock 闹钟、日常待机 | 需 0025 suspend、RTC 唤醒、thermal 重编程；当前未验证 |
| P1 高优先 | 指纹/TEE | 锁屏认证 | `cezanne-tee`/`cezanne-fp-illumination` failed；OOT/vendor 需重写/整合 |
| P1 | 振动（AW8697）、Vulkan/120Hz | 触感反馈、游戏/高刷 | 马达与 PanVK/120Hz 后续；显示 0026 golden/IOMMU/SMI 仅作为 enabler |
| P2 | GNSS/NFC/FM/IR、APU/vcodec、Droidloom | 扩展功能 | 不影响 Denial Mobile 核心闭环，后置 |

执行原则：先做 P0 中可独立验证的背光修复与音频/传感器/基带链路，再推进 Camera 与
持久化 rootfs/Phonewave；Wi-Fi/BT 因无 in-tree 驱动单独并行，不作为其他项前置；
IOMMU/SMI/display golden 不再单独列为首要任务，按 Camera/电源管理实际依赖补齐。

## 4. 技术架构

### 4.1 路线 A：复用现有 Linux

```mermaid
flowchart TD
  A[原厂 BL / Firmware] --> B[cezanne boot shim]
  B --> C[cezanne Linux ARM64 内核及 DTB]
  C --> D[板级驱动 / mediatek-drm / Panfrost]
  D --> E[Arch Linux ARM + 专用 Mesa / PanVK]
  E --> F[Denial Wayland 桌面]
  E --> G[现有 cezanne 硬件服务]
```

保留现有设备驱动、设备树、启动 shim 和关键用户空间服务；仅在图形接口确有差异时做最小修正。不要以替换为 Denial 的 Mesa 包作为前置条件。

### 4.2 路线 B：进入官方设备结构

```mermaid
flowchart TD
  A[原厂 BL / Firmware] --> B[cezanne 启动路径]
  B --> C[Linux Perpetua + MT6885 支持]
  C --> D[cezanne DTB / 配置 / 驱动]
  D --> E[Phonewave early userspace / 模块 / 固件配置]
  E --> F[Arch Linux ARM]
  F --> G[Denial / Phonewave / 可选 Droidloom]
```

优先保持 A 已验证的启动路径和标准 mediatek-drm，只有证明兼容后再将其迁移至 Perpetua 的 FDT handoff 或其他显示实现。不强制使用 mediatek-dpu。

## 5. 源码依赖及关键参考

| 组件 | 仓库 / 路径 | 用途 |
| --- | --- | --- |
| 现有 cezanne Linux | [DrShadow34/cezanne-linux-port](https://github.com/DrShadow34/cezanne-linux-port) | 首选内核、设备树、Mesa、启动 shim、硬件服务参考 |
| 硬件报告 | [HARDWARE.md](https://github.com/DrShadow34/cezanne-linux-port/blob/main/HARDWARE.md) | 作者测试状态及遗留问题 |
| 内核补丁 | [linux/PATCHES.md](https://github.com/DrShadow34/cezanne-linux-port/blob/main/linux/PATCHES.md) | 独立补丁与内核外模块 |
| cezanne Android | [DrShadow34/cezanne-android-port](https://github.com/DrShadow34/cezanne-android-port) | Android 与现代内核 HAL 的额外参考 |
| 官方内核 | [linux-perpetua](https://github.com/denialwm/linux-perpetua) | B 阶段目标，研究基线分支 perpetua/v7.3 |
| 手机服务 | [phonewave](https://github.com/denialwm/phonewave) | 设备支持、boot 打包、固件、系统服务 |
| 桌面 | [denial](https://github.com/denialwm/denial) | Wayland、Flutter、会话 |
| 原生应用 | [denial-apps](https://github.com/denialwm/denial-apps) | 电话、设置、相机等 |
| Android 环境 | [droidloom](https://github.com/denialwm/droidloom) | 后续 Android 应用兼容 |
| 小米原厂源码 | [cezanne-r-oss](https://github.com/MiCode/Xiaomi_Kernel_OpenSource/tree/cezanne-r-oss) | 4.14.186，参考板级硬件 |
| Mesa | [Mesa](https://gitlab.freedesktop.org/mesa/mesa) | GLES / Vulkan 用户空间 |
| 官方文档 | [安装手机](https://manual.denialwm.org/docs/install-on-a-phone/)、[入门](https://manual.denialwm.org/docs/getting-started/) | 图形要求与启动方案，不直接照搬刷机步骤 |

锁定版本：以实际获取的 commit SHA 为准；不要将移动 main 分支当作固定版本。cezanne 补丁基线 7.3.1、Perpetua 研究分支 v7.3 不保证可直接应用；须记录版本差异并完成审查。

### 5.1 硬件与复用策略

| 硬件 | cezanne 参考实现 | Denial 参考 | 处理 |
| --- | --- | --- | --- |
| SoC | MT6885/MT6889 | MT6877/MT6897 | 复用独立移植的 MT6885 时钟、pinctrl、power domain、IOMMU |
| 屏幕 | J10 DSC 命令模式 | pissarro K16 DSC 视频模式 | 保留现有 J10 面板驱动；不拷贝时序 |
| GPU | Mali-G77 MC9，Valhall v9 JM | G68/G78，Valhall v9 JM | Panfrost 而非 Panthor；补 G77 model ID 和 SoC quirk |
| 触摸 | GT9896 | GT9896 | 参考同芯片驱动，重核 GPIO、电源及固件 |
| 振动 | AW8697 | AW8697 | 参考标准 FF/evdev 接口 |
| 音频 | 双 CS35L41，0x40/0x41 | 双 CS35L41，0x40/0x42 | 自有音频路由、固件和校准 |
| Wi-Fi / BT | MT6635 / soc3_0 | MT6635 / soc5_0 | 保留正确平台固件及设备校准，不混用 |
| 充电 | MT6360/BQ25970/XMUSB350 | 不同电池及充电电路 | 必须独立验证，不移植电压电流参数 |
| 指纹 | 屏下光学 | pissarro 侧边电容 | 保留原有 TEE 接口，后续整合 |
| 摄像头 | 升降电机及多传感器 | 不同硬件 | 后续单独适配，保留安全收回机制 |

### 5.2 GPU 补丁

- [cezanne G77 Mesa model](https://github.com/DrShadow34/cezanne-linux-port/blob/main/software-patches/mesa/0001-panfrost-add-mali-g77.patch)。
- [cezanne v9 JM PanVK](https://github.com/DrShadow34/cezanne-linux-port/blob/main/software-patches/mesa/0002-panvk-valhall-jm-v9.patch)。
- [cezanne 内核 G77/MT6885](https://github.com/DrShadow34/cezanne-linux-port/blob/main/linux/patches/0010-drm-panfrost-mali-g77-mt6885.patch)。
- [Phonewave Mesa 配方](https://github.com/denialwm/phonewave/blob/main/image/recipes/mesa-denial/PKGBUILD)。
- [Phonewave v9 JM PanVK](https://github.com/denialwm/phonewave/blob/main/image/recipes/mesa-denial/patches/panvk-add-Valhall-v9-JM-support.patch)。

避免叠加两个项目的同类 Vulkan 后端补丁；选择一个 Mesa 基线和一组配套内核 UAPI，先验证 EGL/GLES，再验证 Vulkan。禁止伪造 GPU 型号或将软件渲染作为 P0 验收通过依据。第三方 Vulkan 实现不等于 Khronos 认证。

## 6. 开发环境及工作区

- 主机：推荐 Arch Linux x86-64，8 核以上、16GB（建议 32GB）RAM、100GB 以上磁盘。
- 构建：Clang/LLVM/LLD、make、makepkg、bc、bison、flex、openssl、cpio、dtc、python、perl、rsync、Meson、Ninja、QEMU（需要 ARM64 用户空间构建时）、erofs-utils。
- 工具：mkbootimg、unpack_bootimg、avbtool、adb、fastboot（本阶段仅用于离线检查或已授权的只读查询）。
- 镜像模板：与手机当前 MIUI 固件匹配的原厂 boot.img；另准备完整可恢复线刷包，不执行。
- 依赖与开源构建脚本先审查，避免脚本自动调用设备写入工具。

建议工作区：

```text
denial-cezanne/
├── src/
│   ├── cezanne-linux-port/
│   ├── linux-perpetua/
│   ├── phonewave/
│   ├── denial/
│   └── xiaomi-kernel/
├── stock/                 # 本地保密，不提交 Git
├── patches/
├── build/
├── artifacts/
├── logs/
├── tests/
├── docs/
└── manifest.lock
```

manifest.lock 记录：源码 URL、commit、版本、编译工具版本、配置 SHA-256、补丁顺序和产物 SHA-256。原厂镜像及设备信息只存放于受控本地目录。

## 7. 路线 A：执行任务与验收

### A0 — 设备资料和源码审查

- [ ] A0.1 确认 MIUI 版本、分区名/大小、A/B 状态、设备标识。
- [ ] A0.2 获取匹配原厂 boot，确认恢复资料及数据备份；不得自动提权或读取设备秘密。
- [ ] A0.3 锁定四个项目提交，审查构建、自动安装、固件及许可证。
- [ ] A0.4 确认现有移植不需要重用 super 分区；若存在此依赖则单独设计替代方案。

只读采集示例（由用户在原厂系统开启 USB 调试后执行）：

```bash
adb shell uname -a
adb shell getprop ro.product.device
adb shell getprop ro.board.platform
adb shell getprop ro.build.version.incremental
adb shell getprop ro.build.ab_update
adb shell getprop ro.boot.slot_suffix
adb shell ls -l /dev/block/by-name
adb shell 'cat /proc/device-tree/model'
adb shell 'cat /proc/device-tree/compatible'
```

ADB 权限不足时记录，不自动 Root。日志公开前去除序列号、MAC、IMEI 等设备标识。

### A1 — 离线基线构建

- [ ] A1.1 下载固定版本内核、驱动和依赖。
- [ ] A1.2 使用现有 PKGBUILD/config 编译内核与模块。
- [ ] A1.3 编译 DTB、启动 shim、initramfs，并生成离线 boot 样品。
- [ ] A1.4 按当前 G77 Mesa 基线构建配套软件包。
- [ ] A1.5 校验包内容，禁止触发安装钩子。
- [ ] A1.6 归档编译日志、源码清单及镜像检查记录。

源码链接：[PKGBUILD](https://github.com/DrShadow34/cezanne-linux-port/blob/main/linux/packaging/linux-cezanne/PKGBUILD)、[makepkg-host.conf](https://github.com/DrShadow34/cezanne-linux-port/blob/main/software-patches/packaging/makepkg-host.conf)。

仅在主机上、审查脚本与依赖后使用以下构建流程：

```bash
mkdir -p ~/denial-cezanne/src
cd ~/denial-cezanne/src
git clone https://github.com/DrShadow34/cezanne-linux-port.git
cd cezanne-linux-port
git rev-parse HEAD
# 将已确认的源码版本锁定后再继续构建
cp /path/to/verified-stock/boot.img linux/packaging/linux-cezanne/stock-boot.img
cd linux/packaging/linux-cezanne
makepkg --config "$HOME/denial-cezanne/src/cezanne-linux-port/software-patches/packaging/makepkg-host.conf"
```

注意：不要添加 -i，不要在手机上安装该包。若依赖缺失、校验失败或脚本包含未审查写入行为，停止。上述命令为参考流程而非已运行验证的脚本。

**A1 退出门槛（可在当前授权内完成）：** 构建成功，产物含 kernel Image、匹配模块、DTB、initramfs、boot 样品；镜像检查通过；没有设备写入。进入以下阶段前必须获得真机验证授权。

### A2 — 真机图形接口验证（待授权）

保留现有 cezanne 内核和专用 Mesa。首先确认设备具备安全调试环境；获得单独授权后，再执行只读诊断：

```bash
uname -a
ls -l /dev/dri
dmesg | grep -Ei 'panfrost|mediatek-drm|dsi|gpu|iommu'
drm_info
modetest -M mediatek -c -p
eglinfo -B
vulkaninfo --summary
```

- [ ] A2.1 识别 DRM primary node、render node 及 60Hz 显示模式。
- [ ] A2.2 验证 Atomic KMS、GBM/EGL、GLES 3.0+、XRGB8888 与 DMA-BUF。
- [ ] A2.3 使用实际 GPU 驱动，不使用 llvmpipe 作为通过凭证。
- [ ] A2.4 记录热区、电池、充电状态，若保护未确认则停止长期测试。
- [ ] A2.5 根据版本验证 PanVK，记录失败项目，不承诺完整 Vulkan 一致性。

### A3 — Denial 桌面验证（待授权）

- [ ] A3.1 核查目标 Denial ARM64 版本与 Flutter Engine ABI。
- [ ] A3.2 在隔离 rootfs 进行依赖检查，保留 G77 Mesa 及 Vulkan ICD。
- [ ] A3.3 执行 denial-session --check，记录未通过项。
- [ ] A3.4 运行桌面、原生应用、触摸输入、键盘、窗口切换。
- [ ] A3.5 完成连续运行及基础休眠唤醒验证，记录日志及异常。

先不安装 Phonewave 的所有硬件服务，不同时启动多个控制充电、基带、音频或指纹的服务。

**A 路线完成门槛：** REQ-01 至 REQ-08 全部通过，稳定完成 Denial 原生图形会话。REQ-09 至 REQ-11 记录状态，未完成 P1 不得隐瞒。若 A 无法达标，优先解决现有图形栈，不进入 B 的全面驱动迁移。

## 8. 路线 B：Perpetua 与 Phonewave 集成

### B0 — 合并策略和冲突分析

Perpetua 已有 MT6877、MT6897 专用配置和 mediatek-dpu 驱动；它们不是 MT6885 的直接替代。应以 A 已验证的内核行为为基准，采用小提交、逐模块回归策略。

| 顺序 | 子系统 | 参考补丁编号（需审查依赖） |
| --- | --- | --- |
| 1 | Clock / reset | 0002、0008、0042、0044 |
| 2 | Pinctrl / GPIO | 0006 |
| 3 | Power domain | 0009、0022 及相关依赖 |
| 4 | USB / IOMMU / SMI | 0001、0004、0043 |
| 5 | CPU DVFS、温控 | 0013、0012、0060、0062、0063 |
| 6 | GPU | 0010、0054、0061 |
| 7 | DRM、DSI、DSC、J10 面板 | 0021–0028 中适用补丁及依赖 |
| 8 | GT9896 | 0007、0057、0058 |
| 9 | 网络、音频及其他 | 按子系统选择必要改动和内核外模块 |

补丁序号是检索起点，不代表可以独立 cherry-pick；核查完整补丁文档和相互依赖、适配 API 差异，避免重复合并和无关优化。

Perpetua 现有适配提交参考：[pissarro DTS](https://github.com/denialwm/linux-perpetua/commit/7ce689e82b0661293d59749ea074f7d1d2eebf27)、[MT6877 视频模式](https://github.com/denialwm/linux-perpetua/commit/cbd655cd331a74030826386a999a3087ec7ac85a)、[TE 同步](https://github.com/denialwm/linux-perpetua/commit/e0179469647711ebd383f4009800d2c69710cbb0)、[隐式同步修复](https://github.com/denialwm/linux-perpetua/commit/470192130df710f33079c167ed71c44cf5e3d264)。

### B1 — 新增设备定义

计划目录（待开发，非现已存在）：

```text
linux-perpetua/
├── arch/arm64/boot/dts/mediatek/
│   ├── mt6885.dtsi
│   ├── mt6885-lk-reserved.dtsi
│   └── mt6885-xiaomi-cezanne.dts
├── arch/arm64/configs/mt6885.config
└── devices/cezanne/
    ├── device
    └── kernel.config
```

device 初始草案（需与实际启动策略保持一致）：

```bash
name='Xiaomi Redmi K30 Ultra'
vendor=mediatek
soc=mt6885
boot=android-v2
```

kernel.config 关注项：CONFIG_BUILTIN_DTB_NAME、CONFIG_DRM_MEDIATEK、CONFIG_DRM_PANFROST、CONFIG_USB_CONFIGFS_ECM/ACM/F_FS、CONFIG_OVERLAY_FS、CONFIG_PSTORE、CONFIG_TMPFS，以及实际 SoC/面板/电源驱动符号。仅在采用 Perpetua FDT handoff 并验证 stock DTB 匹配时启用对应接管配置。

合并完成后参考官方编译流程（仅主机）：

```bash
ARCH=arm64 LLVM=1 devices/config cezanne ../build-cezanne
make ARCH=arm64 LLVM=1 O=../build-cezanne -j"$(nproc)" Image modules dtbs
make ARCH=arm64 LLVM=1 O=../build-cezanne INSTALL_MOD_PATH="$PWD/../modules-cezanne" modules_install
```

### B2 — Phonewave 设备配置及服务

```text
phonewave/devices/cezanne/
├── device.toml
├── rootfs/
└── boot/
    ├── build-boot.sh
    └── tail/
        ├── phone.conf
        ├── stock-firmware.conf
        ├── tail-packages
        ├── hapticd/
        ├── dmail/
        └── fingerprint/
```

- [ ] 新增设备事实：codename、model、SoC、DTB、显示模式、触摸及 GPU。
- [ ] 设备识别与 mount 策略依据实际非 A/B 或 A/B 布局确定，不硬编码 _b。
- [ ] 逐项适配 hapticd、steinerd、ALSA UCM、网络等必要服务。
- [ ] 基带、TEE、指纹服务先分析独立项目接口，冲突隔离后再迁移。
- [ ] 固件路径按当前原厂版本严格匹配，原厂和校准分区仅只读。
- [ ] 禁用自动 boot 更新及救援脚本中的写分区动作，直到单独审查并获授权。

### B3 — 镜像与回归

- [ ] 核对传统 Android v2 镜像与 Phonewave 早期用户空间兼容。
- [ ] 校验内核 release、模块 ABI、固件清单和 EROFS tail 定位。
- [ ] 独立验收 Boot、USB 诊断和 rootfs；重新执行 A 的全部 P0 测试。
- [ ] 按需测试 Droidloom，需要独立验证 Binder、namespace、cgroup、设备权限及 GPU 接口。
- [ ] 记录所有不支持功能，完善移植文档与可选 PR；未经授权不向上游提交代码。

**B 完成门槛：** REQ-01 至 REQ-08、REQ-12、REQ-13 通过，A 基线不回退，能够生成可复现的专用内核与 Phonewave 设备镜像；P1/P2 按单项验收并列出遗留问题。

## 9. Boot 镜像设计与安全检查

参考资料：[cezanne 打包脚本](https://github.com/DrShadow34/cezanne-linux-port/blob/main/linux/boot/mkboot-mainline.sh)、[Perpetua android-v2](https://github.com/denialwm/linux-perpetua/blob/perpetua/v7.3/devices/boot/android-v2)、[Phonewave pissarro build-boot](https://github.com/denialwm/phonewave/blob/main/devices/pissarro/boot/build-boot.sh)、[FDT handoff](https://github.com/denialwm/linux-perpetua/blob/perpetua/v7.3/Documentation/devicetree/bindings/arm/fdt-handoff.yaml)。

| 参数 | 研究参考值 |
| --- | --- |
| boot header | v2 |
| page size | 2048 B |
| kernel address | 0x40080000 |
| ramdisk address | 0x47c80000 |
| DTB address | 0x4bc80000 |
| kernel | gzip，保留原厂 DTB 模板 |
| boot 分区 | 64 MiB |
| recovery 分区 | 128 MiB |

这些值来自参考代码，必须以当前设备及 stock boot 实际解包信息复核。Android v2 不是 GKI init_boot 分离形式。

路线 A 保留现有 shim，路线 B 评估 FDT handoff。Perpetua android-v2 的 gzip 分支存在对 2048 页的支持，但未证明适配 cezanne shim、footer、原厂 DTB 和模块 tail，因此需要专门打包测试。

离线检查示例：

```bash
mkdir -p stock-unpacked
unpack_bootimg --boot_img stock/boot.img --out stock-unpacked
avbtool info_image --image stock/boot.img
file stock-unpacked/kernel
sha256sum stock/boot.img
stat -c '%n %s bytes' stock/boot.img
```

镜像审查必备清单：
- [ ] Header / page size / addresses / cmdline 与模板及设计一致。
- [ ] 原厂 DTB section 完整，shim 或 FDT handoff 有明确测试方案。
- [ ] Kernel、ramdisk、DTB、tail 和 footer 均未超过真实分区边界。
- [ ] Footer 分区名、镜像长度、偏移及校验符合当前启动链。
- [ ] 模块及内核 release 匹配；没有自动刷写逻辑。
- [ ] 原厂镜像与候选镜像有独立 SHA-256、日志和恢复计划。

不生成被标记为“可直接刷机”的镜像，除非后续实际验证并获明确许可。

## 10. 验收测试计划（授权真机后）

下列阈值为本方案建议的初始工程门槛，不是已测结果。安全项目先于性能测试。每项记录 commit、日志、通过/失败、复现步骤。

| ID | 测试 | 建议通过条件 |
| --- | --- | --- |
| T01 | Boot/USB 调试 | 连续 3 次经批准的启动到用户空间；USB 诊断可达；无不可恢复故障 |
| T02 | 显示 | 60Hz 下持续 30 分钟，无黑屏、闪烁和 FIFO 错误 |
| T03 | GLES/GBM | 硬件 GLES 3.0+，页面翻转及 DMA-BUF 共享通过 |
| T04 | UI | Denial 会话、启动菜单、输入、窗口切换、退出各正常；持续至少 30 分钟 |
| T05 | Touch | 四角、边缘、十次滑动及双指操作准确 |
| T06 | 电源安全 | 温度、电池数据可信，热保护和基础充电状态验证；无异常升温或电量行为 |
| T07 | 存储 | 仅在测试目录小容量读写；不触及原厂分区；无 I/O 错误 |
| T08 | 网络 | Wi-Fi 重连 5 次；检查连接、DNS、下载；蓝牙扫描 |
| T09 | 音频 | 低音量双声道播放、麦克风录音；无持续异常噪声或保护故障 |
| T10 | Vulkan/刷新率 | 基础 Vulkan 渲染与 60/120Hz 模式切换，无 GPU reset |
| T11 | 休眠 | 10 次屏幕休眠/唤醒；保存功耗记录，未验证深度休眠时明确限制 |
| T12 | 回归 | B 全部通过 A 的 P0 测试；所有异常及回退项有记录 |
| T13 | 移动服务 | 非紧急测试通话、短信、指纹、摄像头按独立用例验收；不依赖未验收的通信功能 |
| T14 | Droidloom | 启动并运行约定测试 App；检查图形、输入、权限与退出 |

出现意外重启、过热、充电异常、文件系统错误、GPU reset、固件不匹配、无法诊断或恢复时立即停止该轮测试。

## 11. 风险登记

| 风险 | 影响 | 控制措施 |
| --- | --- | --- |
| 第三方移植代码大量 AI 辅助产生，且未广泛审计 | 稳定性和安全不确定 | 逐文件审查、固定版本、静态检查、分阶段回归 |
| 定制 Mesa 被包管理器替换 | G77 无法识别或桌面黑屏 | 锁定内核/Mesa/ABI，检查软件包冲突 |
| boot 容量、页面大小或 AVB 不匹配 | 启动失败 | 离线解包复核，保存原厂镜像，禁止直接刷写 |
| 内核包自动安装钩子或脚本复用 super | 不可预期分区写入或数据丢失 | 主机构建与安装分离；审查并禁用自动部署 |
| 充电、电池、温控实现不完整 | 设备损坏风险 | 保留原厂硬件保护，独立验收，不复制其他机型参数 |
| TEE / NVRAM / 固件校准不匹配 | 数据、通信、指纹失效 | 只读访问，核对固件版本，不写校准分区 |
| MT6885 SoC patch 与 Perpetua 冲突 | 编译失败或运行回退 | 小粒度合并，先编译再回归，不盲目套用补丁系列 |
| 基础功能可用但功耗过高 | 无法日常使用 | 记录实际待机电流，验证 thermal/cpufreq、runtime PM、休眠 |
| 无法获得当前原厂镜像 | 无法验证 boot 模板或恢复 | 暂停生成目标 boot；先获取匹配的原厂线刷包 |

## 12. 交付物

| 阶段 | 交付物 |
| --- | --- |
| A0 | 设备基线清单、源码与硬件报告、版本 manifest、风险清单 |
| A1 | 内核/模块/Mesa 构建产物、离线 boot 样品、哈希、构建日志与解包报告 |
| A2/A3 | 图形接口诊断日志、Denial preflight、P0 验收报告与遗留问题 |
| B1 | MT6885 + cezanne DTS / config / 补丁系列、独立编译记录 |
| B2/B3 | Phonewave 设备定义、固件清单、受审查的离线打包脚本、镜像检查与回归报告 |
| 最终 | 可复现源码与构建说明、功能矩阵、恢复计划、发布候选及明确限制 |

所有产物标注用途和状态（offline-only / untested / tested）。未获真机验证授权时只能交付离线构建结果，不标记为可刷或已完成移植。

## 13. 下一步

1. 由设备持有人提供当前 MIUI 版本、只读设备信息及匹配的原厂 boot.img。
2. 确认开发电脑是否可运行 Arch Linux 或虚拟机，确定依赖版本。
3. 完成 A0 和 A1；以真实构建日志为下一轮开发依据。
4. 真机启动方案与恢复方案评审通过、并另取得用户授权后，才进入 A2。
5. A 全部 P0 通过后，再建立独立 Perpetua 设备分支开展 B。

本方案选择优先复用现有 cezanne 现代 Linux 内核及专用 Mesa，并将 Perpetua 统一化留到后续；避免无端重写驱动。现阶段不估算精确工期，需根据实际构建和硬件验证结果拆分迭代。

