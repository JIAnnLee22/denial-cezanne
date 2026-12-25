# A3 真机验证结果报告（Arch rootfs + Denial）

时间：2026-12-25
状态：**真机验证成功（recovery 槽临时 RAM rootfs，Denial 已在 Mali-G77/MediaTek DSI 上启动并渲染）；设备已恢复 stock MIUI，boot/recovery/misc 哈希与基线一致。**

## 1. 实际执行路线（由 NFS-root 改为 TCP push tmpfs-root）

- 原计划为 recovery 槽 NFS-root；宿主机无免密 sudo 且 NFS server/防火墙规则需要 root，另 Alpine busybox 无内建 NFS mount helper。实际改为无 root 的 USB RNDIS IPv4 传输 + RAM tmpfs root：
  1. 手机 recovery 槽启动新诊断镜像 `artifacts/recovery-arch-push.img`（仅写 recovery 槽；init 只清 misc 前 32 字节 BCB，与 A2 相同）。
  2. 宿主通过 `nmcli device connect enp0s20f0u6`（非交互 polkit 授权成功）激活既有的 `cezanne-diag` 连接（`172.16.42.2/24`）；手机 RNDIS 侧固定 `172.16.42.1/24` 和 `fe80::1/64`。
  3. 手机 initramfs 监听 TCP 44322；宿主 `build/a3-push-rootfs.py` 从 `artifacts/arch-rootfs-cezanne.tar.zst` 流式解压出未压缩 tar，经 TCP 发送 2,034,851,840 bytes，65.4 s，约 30 MiB/s。
  4. 手机解包到 3 GiB tmpfs `/newroot`，准备 fstab/串口 getty 后 `switch_root /newroot /sbin/init`，后续通过 IPv4 `root@172.16.42.1` SSH 控制与采集。
- 测试镜像：
  - `artifacts/recovery-arch-push.img`：134,217,728 bytes，SHA-256 `0d6cf8be6a6fbf87cf232808d951ebc27aff17d0bef38d4ed759b5c2debf459c`
  - 构建脚本 `build/a3-build-push-image.sh`；日志 `logs/a3-push-image-build.log`（SHA-256 `3c3827cd5fc31bcd843a9c9c435f7072fb36b1be51a4ee9e456400c972ccb056`）
  - 镜像 unpack 校验：ramdisk 内 `/init`、`/autologin.conf`、`/bin/busybox` 与 `build/diag/rootfs-push` 源文件逐字节一致；AVB footer 为 recovery 128 MiB、algorithm NONE。
- **busybox tar 提取问题与现场修复**：Alpine busybox tar 会跳过链接目标含 `..` 的 symlink（840 个）和 hardlink（2039 个），导致 `/usr/bin/init` 等缺失。这属于测试 initramfs 的提取工具问题，不是 rootfs 归档本身的问题。测试中通过 initramfs TCP shell（44323）运行 `build/a3-repair-rootfs.py`，按归档元数据重建全部 symlink/hardlink，并审计：`COUNT_ALL=48246`、`COUNT_LINKS=2673`、`COUNT_FILES=40874`、`INIT_OK`、`DENIAL_OK`、`/newroot=1998 MiB`（与归档成员一致）。随后终止阻塞的接收进程并手动触发 `/run/rootfs.valid` 完成 switch_root。后续若复用 push 镜像应改用 GNU tar 或把修复步骤内置。

## 2. 真机启动与图形/Denial 验证结果

- 内核：`7.3.1-cezanne33 #2 SMP PREEMPT`；Arch systemd 达到 `running`，`systemctl --failed` 为 0。用户管理器为 `degraded`，唯一失败单元是 `xdg-document-portal.service`（flatpak 门户未安装，非 Denial 依赖）。
- DRM/KMS：
  - `/dev/dri`：`card0`、`card1`、`renderD128`。
  - `/sys/class/drm/card0-DSI-1`：`connected`，模式 `1080x2400`（121.718 Hz 首选 + 60.859 Hz）；内核日志确认 `mediatek-drm` 绑定、`panel-xiaomi-j10-38-08-0a taking over the panel from lk`、`panfrost mali-g77 id 0x9080`。
  - Denial 启动日志：`atomic TEST_ONLY accepted output="DSI-1" crtc=62 plane=38 1080x2400 refresh_millihz=121718`；Wayland `wayland-1`、Xwayland `:0`、输出 scale 1.75；键盘/电源键/Goodix 触摸屏输入设备均已加入。
- Mesa/Panfrost/PanVK：
  - `eglinfo`（GBM platform）：EGL 1.5，EGL driver `panfrost`，OpenGL core renderer `Mali-G77 MC9 (Panfrost)`，OpenGL core 3.1 Mesa 26.2.6。
  - `vulkaninfo --summary`：GPU0/1 `Mali-G77 MC9`，deviceID `0x90800011`，`DRIVER_ID_MESA_PANVK` / `panvk`，Mesa 26.2.6，apiVersion 1.4.354。
  - Denial GLES：尝试 3.2 失败（EGL BAD_MATCH）后回退并使用硬件 GLES 3.0 创建 compositor/screencopy/Flutter raster 上下文（满足 GLES ≥ 3.0）；发布 `linux-dmabuf v4` + renderer feedback，直接扫描输出 `XR30 Linear`，Flutter Impeller 使用 Vulkan 后端。
  - 启动期间已渲染 `vulkan_frames=100`，`device_vram_mib=allocated 112.8, imported 78.6`，shell 动画帧持续 presented。
- Denial 会话：
  - `denial-session --check`（root 与 alarm）全部 ok：card0、renderD128、driver panfrost、hardware/default、mobile、Impeller（Slimpeller）、Xwayland。
  - `deniald` 成功初始化 Stagecraft（Vulkan Mali-G77 MC9，renderD128）、Flutter 物理输出纹理、Xwayland/XEmbed tray、portal IPC、通知服务、输入与 PAM 原生认证。
  - `denialctl windows`：`org.denialwm.Welcome "Welcome to Denial" (pid 6055, DSI-1): focused, drawing`。
  - 默认 30 s 无操作后 Denial 自动锁屏并 DPMS 关闭 DSI-1；通过 `/dev/uinput` 注入电源键唤醒，锁页帧正常重绘；注入虚拟键盘输入默认 alarm 密码后 `denialctl status` 显示 `locked=false`、输出 `powered=true`、KMS `enabled=On`，`denialctl outputs` 显示 `DSI-1: active — 1080×2400 @ 121.718 Hz, scale 1.750`。虚拟键盘输入路径与解锁流程均通过真机验证；物理 Goodix 触摸手势未单独记录。
- 音频/其他：PipeWire/WirePlumber/PipeWire-Pulse 用户服务运行；WirePlumber 报 V4L2 摄像头 ioctl 警告，ALSA 日志有 `Playback_1: ASoC: no backend DAIs enabled`（音频路由/UCM 尚未配置，不影响本次图形/桌面验证）。

## 3. 观察到的内核/平台问题（非阻塞但仍存在）

- 启动时 deferred probe 路径出现一次 `Internal error: Oops - BRK`，调用栈位于 `__video_register_device` ← `cezanne_camsv` ← `cezanne_sensor`（imx682/s5k3t2 摄像头链路），内核被标记 tainted D；系统继续启动，DRM/Panfrost/Denial 稳定工作，但正式部署前应禁用/修复摄像头传感器模块加载。
- 日志有重复 `fuse: Unknown symbol (err -2)`；`mtk-socinfo` -ENOENT；`mt6360-tcpc` 注册 tcpci port 失败；`cezanne-scp` 启动初期多次 EINVAL 后最终 `SCP ready`；`pstore ramoops writing error (-28)`。
- `denial.service` 的 `systemctl status` 显示 Main PID 为 bash `denial-session`、Tasks 0 的计费异常，但 cgroup 外实际存在 alarm 用户的 `deniald`（PID 5939）及完整渲染进程；服务保持 active。
- 输出选择了面板首选 121.718 Hz，60.859 Hz 模式同时被 KMS 枚举；未单独强制测试 60 Hz modeset。

## 4. 设备操作与恢复校验

- 执行前基线（`logs/a3-pre-state.txt`，SHA-256 `4b8b28a69a051f976f4eb293178f3b36479e7a580d253f57723b7b600548a029`）：
  - boot `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`
  - recovery `1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940`
  - misc `23e8bfe7145f7a9b5e02b65eb1a013978a43b2f160538b8f59155cc70c56676c`
- 执行动作：`adb reboot bootloader` → `fastboot flash recovery artifacts/recovery-arch-push.img` → `fastboot reboot` → `adb reboot recovery`；测试完成后通过 sysrq 强制重启（systemctl reboot 在 tmpfs root 下未完成），手机回到 stock MIUI；`adb reboot bootloader` → `fastboot flash recovery stock/recovery-stock.img` → `fastboot reboot`。
- 恢复后校验（MIUI `V14.0.5.0.SJNCNXM`，Android 12，内核 `4.14.186-perf-00252-g2f26b5917fd6`）：
  - boot / recovery / misc 哈希与基线完全一致；
  - 未写 boot、userdata、super、preloader、lk、tee、vbmeta、dtbo、分区表；仅写 recovery 槽（已恢复）及清 misc BCB 32 字节（哈希回到基线）。
- 宿主状态：`enp0s20f0u6` 随手机重启消失；`/dev/ttyACM0` 已消失；`nmcli` 连接 profile `cezanne-diag` 保留（inactive）。

## 5. 证据日志（logs/）

| 文件 | bytes | SHA-256 |
|---|---:|---|
| `logs/a3-pre-state.txt` | 652 | `4b8b28a69a051f976f4eb293178f3b36479e7a580d253f57723b7b600548a029` |
| `logs/a3-push-image-build.log` | 345 | `3c3827cd5fc31bcd843a9c9c435f7072fb36b1be51a4ee9e456400c972ccb056` |
| `logs/a3-collect-20261225T162228.txt` | 38,279 | `407765d406601a10cffe5a8ffae4f45a3967b368e2e236518c1b3952c992b68d` |
| `logs/a3-query-20261225T162250.txt` | 54,815 | `5476d53694c701584763ea59e9b57a91b11f70d503fde63a03130db4fae8da4d` |
| `logs/a3-post-unlock-20261225T162418.txt` | 40,945 | `cc11fc6c48d2a2b938f97941884af5c5da56af09e618e6f691d2e5a14f175498` |

辅助脚本：`build/a3-build-push-image.sh`、`a3-push-rootfs.py`、`a3-repair-rootfs.py`、`a3-ssh.sh`、`a3-ssh-wait.sh`、`a3-icsh.py`、`a3-uinput.py`、`a3-type.py`、`a3-collect.py`、`a3-query.py`、`a3-post-unlock.py`、`a3-sysrq-reboot.py`。

## 6. 结论与剩余工作

- **已通过**：aarch64 Arch rootfs 在 cezanne 真机启动、systemd/用户会话/DBus/portal/PipeWire 运行、MediaTek DRM Atomic KMS 输出、Panfrost EGL/GLES 3.0 与 PanVK Vulkan、Denial 完整合成器 + Flutter Impeller Vulkan 桌面渲染（Welcome 窗口 focused/drawing）、锁屏唤醒与密码解锁、真机恢复原厂分区。
- **未覆盖**：持久化 userdata 部署、重启后保存状态、60 Hz 强制切换、物理触摸手势、摄像头/音频/指纹/基带/电话、完整线刷 ROM 恢复包校验（下载仍未完成）。
- 正式系统部署前建议：修复 push 测试镜像的 tar 提取（或直接使用 ext4 rootfs 部署）、处理摄像头驱动 Oops/FUSE 符号错误、配置音频 UCM、更换测试 SSH host key 与默认 alarm 密码、固定 Denial 输出/DPMS 配置。
