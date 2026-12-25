# A3 Arch Linux ARM rootfs + Denial 离线构建报告

时间：2026-12-25
状态：**离线构建、静态校验与真机验证均已完成**（真机以 recovery 槽临时 RAM rootfs 启动 Arch + Denial；设备已恢复 stock MIUI）。真机结果见 `docs/a3-device-test-result.md`；原“尚未真机启动”的历史说明已过期。

## 交付物

| 产物 | 路径 | 大小 (bytes) | SHA-256 |
|---|---|---|---:|
| Arch rootfs + Denial + cezanne 内核/固件 | `artifacts/arch-rootfs-cezanne.tar.zst` | 588,396,661 | `0565b9c97f697023ad38e5b2bb2a8d3af17707421054d82db51235612b51433b` |
| 补丁版 Mesa 26.2.6（G77）安装文件 | `artifacts/mesa-cezanne-26.2.6-aarch64.tar.zst` | 9,123,633 | `3b79467b52d738ccac063c665148de2d6e071d3a3866efb51257c83191dccb44` |

rootfs 归档内容：38,835 个普通文件、4,699 个目录、2,673 个符号链接、2,039 个硬链接，展开后约 1,999,973,789 bytes（1.86 GiB）。归档除 `/home/alarm`（uid/gid 1000:1000）外全部为 root:root；已排除 `dev/proc/sys/run/tmp/nix` 的运行时内容。归档校验：`zstd -t` 通过；抽样成员所有权/权限正确（`/etc/shadow` 0600 root、`/usr/lib/dbus-daemon-launch-helper` 4110 root、`/etc/machine-id` 0444 root、`/home/alarm/.ssh/authorized_keys` 0600 alarm）。

构建脚本：`build/arch/`（`proot-run.sh`、`setup-gpg.sh`、`run-mesa-setup.sh`、`run-mesa-build.sh`、`configure-rootfs.py`、`verify-rootfs.py`、`pack-rootfs.py`、`cross-cc`、`cross-pkg-config`、`cross-bin/llvm-config`、`mesa-cross.ini`）。日志：`logs/arch-*.log`、`logs/arch-rootfs-verify.json`、`logs/arch-rootfs-pack.json`、`logs/mesa-arch-pack.json`。

## 1. Arch Linux ARM rootfs

- 基础：`http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz`（本地 `build/arch/ArchLinuxARM-aarch64-latest.tar.gz`，829,367,415 bytes，SHA-256 `42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319`），解压到 `build/arch/rootfs`。
- 构建/检查方式：host NixOS 27.05 x86_64；`build/arch/proot-run.sh` 用 `proot -0 -q qemu-aarch64` 进入 aarch64 rootfs 执行 pacman 与验证；交叉编译用 host clang 21.1.8/lld 21.1.8 + Arch rootfs sysroot（glibc 2.43+）。
- Denial 官方仓库已配置：`https://packages.denialwm.org/arch/$arch`，key 指纹 `AE4108FA5E91E26BE0EE331E0F5B3AD16E023091`；安装包：
  - `denial 0.7.10-1`
  - `denial-flutter-engine 1:0.7.10-1`（Flutter Engine ABI `3.50.3.denial1`；bundle `/usr/lib/denial/flutter/lib/{libapp.so,libflutter_engine.so}`、`/usr/lib/denial/flutter/data/icudtl.dat`）
  - 其他关键包：`glibc 2.43+r22+g8362e8ce10b2-2`、`systemd 261.2-1`、`llvm-libs 23.1.7-4`、`spirv-tools 1:1.4.370.0-1`、`spirv-llvm-translator 23.1.4-1`、`pipewire 1:1.6.12-1`、`wireplumber 0.5.21-1`、`NetworkManager 1.58.1-3`、`openssh 10.6p2-1`、`sudo 1.9.17.p2-7`、`mesa 1:26.3.3-1`/`vulkan-panfrost 1:26.3.3-1`（仅保留包元数据与未被覆盖的依赖文件；实际运行库以下文 26.2.6 补丁版覆盖 `/usr` 对应文件）。
- 为缩小镜像移除：Arch `linux-aarch64`、`linux-firmware*`、`clang`/`clang-libs`/`llvm`/`llvm-lit`/`gcc` 与 pacman 缓存（移除后重新解包 `cezanne-firmware-20261108-1-any.pkg.tar.xz`，恢复 177 个固件文件）。rootfs 从约 4.1 GiB 降至展开 1.86 GiB。
- 内核/模块：`artifacts/packages/linux-cezanne-7.3.1-33-aarch64.pkg.tar.xz` 解包至 `/usr/lib/modules/7.3.1-cezanne33/`（`Image` 32,438,784 bytes，959 个 `.ko`，`depmod` 生成 `modules.dep`/`modules.alias`/`modules.builtin`）。`modules.builtin` 确认：`ext4`、`f2fs`、`nfs`、`nfsv3`、`nfsv4`、`configfs`、`usb_f_rndis` 内建；`9p`、`nbd` 为模块。
- 固件：`/usr/lib/firmware` 共 177 个文件（来自 `cezanne-firmware`：WiFi/BT/conninfra/wifi.cfg/BT_FW.cfg、`mediatek/mt6885/scp.img`、`cirrus/cs35l41-*-cezanne-*`、`mediatek/cezanne/gnss-*.bin` 与 mdota 等）。

## 2. Denial 会话与设备配置

- `/etc/denial/session.conf` 追加生效行：
  - `DENIAL_DRM_DEVICE=/dev/dri/card0`
  - `DENIAL_RENDER_DEVICE=/dev/dri/renderD128`
  - `DENIAL_SHELL_PROFILE=mobile`
  - `DENIAL_DISPLAY_WAIT=30`
  - 依据 A2 真机探测：`card0` 为 `mediatek-drm`，`card0-DSI-1` 面板，`renderD128` 为 `panfrost`（Mali-G77 `0x9080`）；`PANEL` 在 `mediatek-drm` 上 probe 成功。
- `/etc/systemd/system/denial.service` 取自 Phonewave rootfs 的服务模板（`ExecStart=/usr/bin/denial-session`、`PAMName=login`、`TTYPath=/dev/tty1`、`CacheDirectory=denial`、`DENIAL_GPU_CACHE_DIR=/var/cache/denial`、`LIBSEAT_BACKEND=logind` 等），drop-in `/etc/systemd/system/denial.service.d/user.conf` 指定 `User=alarm`、`Group=alarm`、`SupplementaryGroups=video render input audio wheel`、`XDG_RUNTIME_DIR=/run/user/1000`、`DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus`；已 enable 到 `multi-user.target.wants`。
- 用户：`alarm`（uid/gid 1000）加入 `wheel/audio/input/render/video` 组；`/root` 与 `/home/alarm/.ssh/authorized_keys` 安装了 A2 诊断公钥（`build/diag/ssh/id_ed25519.pub`），仅用于本阶段真机调试，正式部署前应移除或更换。rootfs 内已生成 SSH host key（测试镜像用，正式部署可重新生成）。
- 启用的系统服务：`denial.service`、`sshd.service`、`NetworkManager.service`、`polkit.service`、`systemd-resolved.service`、`systemd-timesyncd.service`、`upower.service`、`cezanne-usb-diag.service`；`systemd-networkd.service` 已 mask（避免与 NetworkManager 冲突），`getty@tty1.service` 已禁用（避免与 Denial 抢 tty1）。用户侧已 enable `pipewire.socket`/`pipewire-pulse.socket`/`wireplumber.service`。
- 调试入口：新增 `/usr/local/bin/cezanne-usb-diag` + `/etc/systemd/system/cezanne-usb-diag.service`，开机配置 USB gadget `18d1:d003`（RNDIS+ACM）并给 RNDIS 网卡分配 `172.16.42.1/24`，在 `/dev/ttyGS0` 上用 `agetty --autologin root` 开 root 串口 shell；`NetworkManager` 配置 `usb0` 为 unmanaged。该服务不访问块设备，仅用于串口/SSH 调试。
- 其他 rootfs 配置：`/etc/fstab` 以 `LABEL=cezanne-root` 挂载 `/`（ext4，`noatime`），`/tmp` tmpfs 1G；`/etc/hostname=cezanne`；`/etc/machine-id` 已生成（`eed0e3fd59b7dcc1fc926d6aab7a6a74`）；`ld.so.cache` 已重新生成；`denial-session.target`、`denial-portal.service`、`denial-polkit-agent.service` 和 D-Bus portal 服务文件均来自 Denial 包并在位。

## 3. 补丁版 Mesa 26.2.6（Mali-G77）构建

- 源码：`build/mesa-test/mesa-26.2.6`（上游 26.2.6，SHA-256 `b9436b3e1a8be76fbd4823dc884f90596ab7c6ac5e1867a305e66ffccfb31a92`）+ cezanne-linux-port 补丁 `0001`–`0018`（18/18 已应用；`logs/mesa-patch-test.log`）。源码中确认存在：
  - `PAN_PROD_ID(9, 0, 0), 0, "G77"`（`pan_model.c`，G77 型号表）
  - `panlib_draw_indirect_v9_helper`（PanVK v9 JM 间接绘制）
  - `PANVK_JM_OVERLAP` / `PANFROST_JD_REQ_SHARED_IMPLICIT_SYNC`（render-pass overlap / JM 依赖优化）
- 构建方式：**以 Arch rootfs 为 sysroot 交叉编译**（host clang/lld 21.1.8，sysroot 内 glibc 2.43、LLVM 23.1.7、SPIR-V Tools、libdrm 等；`build/arch/run-mesa-setup.sh` + `run-mesa-build.sh`，日志 `logs/arch-mesa-setup.log`、`logs/arch-mesa-build.log`）。Meson 选项：panfrost gallium + panfrost Vulkan、EGL/GBM/GLVND/GLX DRI、`llvm=enabled`、`shared-llvm=enabled`、`teflon=false`、`gallium-rusticl=false`、`gallium-va=disabled`、`intel-rt=disabled`、`html-docs=disabled`；关闭媒体/视频编解码。`llvm-config` 通过 qemu 包装脚本在 sysroot 内执行并返回 sysroot 路径。
- 为什么不用 Nix cross 产出：此前 `build/mesa-cezanne-fix2.nix`（全驱动）与 `build/mesa-cezanne-panfrost.nix`（仅 panfrost/Vulkan，`/nix/store/yy033z1mn1mg20i5aqc8bs4kn916z7vg-mesa-aarch64-unknown-linux-gnu-26.2.6`）都能编译成功，但 `libgallium-26.2.6.so` 依赖 Nix LLVM `libLLVM.so.21.1` 而需 `GLIBC_2.44`，在 Arch rootfs（glibc 2.43）中无法加载。Arch sysroot 构建直接链接 rootfs 的 `libLLVM.so.23.1`，全部依赖为 Arch rootfs 内库，无 Nix store 路径。
- 安装到 rootfs `/usr` 的文件（同时归档在 `artifacts/mesa-cezanne-26.2.6-aarch64.tar.zst`）：
  - `/usr/lib/libgallium-26.2.6.so` 24,609,464 B
  - `/usr/lib/libEGL_mesa.so.0.0.0` 429,496 B（glvnd vendor）
  - `/usr/lib/libGLX_mesa.so.0.0.0` 415,096 B
  - `/usr/lib/libgbm.so.1.0.0` 20,968 B（26.2.6，配套 `dri_gbm.so`）
  - `/usr/lib/libvulkan_panfrost.so` 19,214,344 B（PanVK v9）
  - `/usr/lib/gbm/dri_gbm.so` 82,728 B；`/usr/lib/dri/libdril_dri.so` 121,784 B + `panfrost_dri.so -> libdril_dri.so`
  - `/usr/share/glvnd/egl_vendor.d/50_mesa.json`（`library_path: libEGL_mesa.so.0`）
  - `/usr/share/vulkan/icd.d/panfrost_icd.aarch64.json`（`library_path: /usr/lib/libvulkan_panfrost.so`）
  - Vulkan layers、drirc、GBM/EGL 头文件与 pkg-config 文件一并安装。
- 依赖闭包检查：`verify-rootfs.py` 对上述每个库解析 `NEEDED`，全部可在 rootfs `/usr/lib` 找到；无 `/nix/store` 字符串；在 proot+qemu 内用 `ctypes.CDLL` 成功加载 `libgbm.so.1`、`libEGL_mesa.so.0`、`libGLX_mesa.so.0`、`libgallium-26.2.6.so`、`libvulkan_panfrost.so`、`dri/panfrost_dri.so`。

## 4. 离线校验结果

- `python3 build/arch/verify-rootfs.py`：**90/90 PASS**，报告 `logs/arch-rootfs-verify.json`。覆盖 Denial 文件/ABI ELF、Mesa 文件与 NEEDED、EGL/Vulkan JSON 路径、G77/panfrost 符号、内核 Image 大小、177 个固件文件、session.conf/denial.service drop-in/用户组、systemd 启用/屏蔽状态、fstab/machine-id/hostname/SSH host keys、关键包元数据、无 Nix 目录/路径。
- `deniald --version`（proot+qemu）：`deniald 0.7.10 (build main.gffdf3ffcdad38e533ae99e55d0afa54c90915ef9; Flutter Engine ABI 3.50.3.denial1)`。
- `systemd-analyze verify /etc/systemd/system/denial.service /etc/systemd/system/cezanne-usb-diag.service`（rootfs 内）：无输出（通过）。
- 归档：`zstd -t` 通过；抽样成员所有权/权限与预期一致。
- **未验证**：新 rootfs 尚未在真机上启动；G77 的 Panfrost/PanVK/EGL/GBM/KMS 60 Hz、DMA-BUF、Denial 会话（systemd user manager、logind、DBus/portal、PipeWire、Flutter engine 渲染）均待真机图形/桌面测试。本任务未触碰设备分区。

## 5. 当前真机状态与下一步授权边界

- 手机仍为 stock MIUI V14.0.5.0.SJNCNXM（Android 12，内核 `4.14.186`），boot/recovery/misc 哈希与 A0 基线一致；无新刷写/重启。
- 依据方案 §2.2，下一次真机启动/重启/写分区必须单独明确授权，并提供备份、恢复、停止条件。可选路线：
  1. **推荐：recovery 槽 NFS-root 验证（不格式化 userdata）**。复用现有 128 MiB recovery 槽诊断镜像模式，制作带 RNDIS + rootfs NFS 挂载逻辑的 recovery-diagnostic 镜像；宿主机通过 USB RNDIS 导出 `build/arch/rootfs`，手机启动后由 initramfs 挂载 NFS 根并切到 Arch systemd/Denial，验证图形与桌面。内核已内建 NFSv4/ext4/configfs/RNDIS（`modules.builtin` 已核对）；nbd/9p 为模块备选。需要先离线验证宿主机 NFS server 可用性；需要授权写 recovery 槽、重启手机、测试后恢复 `stock/recovery-stock.img` 并校验分区哈希。诊断 init 仍只允许清理 misc 32 字节 BCB；不写 userdata/boot/vbmeta 等。
  2. **完整部署到 userdata（会清空 Android 数据）**：需先把 rootfs 做成 ext4 镜像（label `cezanne-root`，脚本待建）、准备带 `root=LABEL=cezanne-root` 的 boot/recovery 引导镜像；需要完整线刷 ROM 备份就绪（当前 `stock/rom/cezanne_images_V14.0.5.0.SJNCNXM...tgz` 仅下载到 5,610,180,256/5,675,852,185 bytes，尚未校验/解包）和单独明确授权。未执行。
  3. **A2 图形接口最小测试镜像**：可作为路线 1 的子步骤；NFS-root 直接验证完整 rootfs + Denial，更能覆盖目标。

## 6. 已知风险与待办

- Mesa/Denial 在真机上的硬件运行未验证（尤其 G77 PanVK shader 编译、MediaTek DRM Atomic KMS、60 Hz 模式、DMA-BUF、PAM/logind 用户会话、portal/Polkit/PipeWire）。
- rootfs 中 `denial` 包声明的 `mesa 26.3.3` 包文件与手装 26.2.6 文件路径重叠；后续 `pacman -Syu` 可能覆盖补丁版 Mesa，需要固定/重新安装或移除 Arch mesa 包。
- rootfs 测试凭据（SSH 公钥、SSH host key、USB 串口 root autologin）仅适用于本阶段调试，正式系统应清理。
- rootfs 仍含约 1.86 GiB 内容（含 Python/字体/PipeWire 等）；NFS-root 无容量压力，userdata 部署时可进一步裁剪。
- 宿主机 NFS server 与 recovery 槽 NFS 启动镜像尚未制作/验证；完整线刷 ROM 尚未下载完成。
