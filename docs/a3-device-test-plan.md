# A3 后续真机验证方案（待单独授权，尚未执行）

状态：**已执行（2026-12-25 真机验证成功并已恢复 stock MIUI；实际路线改为 recovery 槽 TCP push 到 RAM tmpfs-root，详见 `docs/a3-device-test-result.md`）。** 以下保留原 NFS-root 计划作为背景；当前手机仍为 stock MIUI V14.0.5.0.SJNCNXM（Android 12，运行内核 `4.14.186`），boot/recovery/misc 哈希已校验与 A0 基线一致。

## 备份与当前基线

| 分区/镜像 | 路径 | SHA-256 |
|---|---|---|
| stock boot | `stock/boot.img` | `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054` |
| stock recovery | `stock/recovery-stock.img` | `1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940` |
| stock misc | `stock/misc-stock.img` | `23e8bfe7145f7a9b5e02b65eb1a013978a43b2f160538b8f59155cc70c5666c` |
| 完整线刷 ROM（未完成） | `stock/rom/cezanne_images_V14.0.5.0.SJNCNXM_20230705.0000.00_12.0_cn_1342c50d37.tgz` | 5,610,180,256 / 5,675,852,185 bytes，未校验/解包 |

禁止修改：`preloader`、`lk`、`tee`、`vbmeta`、`dtbo`、分区表；禁止关闭安全验证；禁止复用 `super` 为 swap；不得重新分发厂商固件/校准数据。

## 路线 1（推荐）：recovery 槽 NFS-root 验证完整 rootfs + Denial

目标：不格式化/不写 `userdata`，不修改 Android 系统分区，仅使用 recovery 槽临时启动一个诊断 initramfs，把 `build/arch/rootfs` 通过 USB RNDIS 上的 NFS 挂载为根文件系统，验证 Arch systemd、Denial、DRM/Panfrost/PanVK 与桌面。

### 设备动作前的离线准备（不接触手机）

1. 基于 `artifacts/packages/linux-cezanne-7.3.1-33-aarch64.pkg.tar.xz`（内核 `7.3.1-cezanne33`，`mt6880` 相关 DSI/panfrost/ufshcd 等驱动）与 A2 诊断 initramfs 工具链，生成 `recovery-arch-nfs.img`（128 MiB，写入 recovery 槽的 mainline boot 头）。
2. initramfs 增加：configfs 挂载 USB gadget RNDIS(+ACM)、usb0 固定地址 `172.16.42.1/24`、`mount -t nfs -o vers=4.2,proto=tcp,nolock 172.16.42.2:/export/cezanne-root /newroot`、`switch_root /newroot /sbin/init`；失败则回到串口/SSH 诊断 shell，不写任何块设备（除清 misc 32 字节 BCB 以避免重启循环，与 A2 相同）。
3. 宿主机验证 NFS server 可导出 `build/arch/rootfs`（`nfs-utils`）；内核 `modules.builtin` 已确认 NFSv3/NFSv4 client、ext4、configfs、usb_f_rndis 内建，`nbd`/`9p` 为模块备选。宿主机同时配置 RNDIS 对端地址 `172.16.42.2/24`。
4. 离线校验：`verify-rootfs.py` 90/90、内核 Image/模块/固件齐全、initramfs 含 NFS 挂载与 USB gadget 脚本、镜像大小与 SHA-256 记录到 `artifacts/SHA256SUMS`，并打印供授权确认的最终镜像路径/哈希。

### 真机步骤（需要用户明确授权后执行）

1. 再次只读校验现有 boot/recovery/misc 哈希；确认 `adb devices` 只含目标设备 `fuxwv4wgfuxojfnz`。
2. `adb reboot bootloader` → `fastboot flash recovery <recovery-arch-nfs.img>`（仅 recovery 槽；`Fetching super ... unknown command` 警告可忽略但必须确认写入成功）→ `fastboot reboot` → `adb reboot recovery`。
3. 宿主通过 `/dev/ttyACM0` 串口与 RNDIS 采集日志：确认内核 `7.3.1-cezanne33`、NFS root 挂载成功、`systemd` 到 `multi-user.target`、`denial.service` 启动；采集 `dmesg`、`journalctl -u denial`、`/sys/kernel/debug/dri/*`、`vulkaninfo`/`eglinfo`/`modetest` 输出与屏幕照片/现象。
4. 若登录可用，检查 `renderD128`/`card0`、Panfrost PanVK、GLES、60 Hz、输入与 PipeWire/portal；保存日志到 `logs/a3-*`。

### 恢复与回滚（无论测试成功/失败/中途停止都执行）

1. 停止测试进程，记录手机当前状态；必要时长按电源键重启到 bootloader（或 `adb reboot bootloader`）。
2. `fastboot flash recovery stock/recovery-stock.img` 恢复原厂 recovery。
3. `fastboot reboot`，等待回到 stock MIUI（`adb shell getprop ro.build.display.id` 为 `V14.0.5.0.SJNCNXM`，内核 `4.14.186`）。
4. 只读校验 boot/recovery/misc 哈希与上表一致；如 any 不一致立即停止并报告，不得继续其他操作。
5. 若 fastboot 不可用：通过 LK 的 fastboot 组合键进入；禁止尝试写 boot/其他分区；若出现启动循环，保持 recovery 槽已刷回原厂后再排查。

### 停止条件（任一满足立即停止并执行恢复）

- 无法进入 fastboot、USB 设备无法枚举、手机连续重启超过 2 次；
- 内核 panic、initramfs 无法挂载 NFS root、USB gadget/串口不出现；
- 需要写 `userdata`/`boot`/`misc` 之外任何分区，或需要修改 preloader/lk/tee/vbmeta/dtbo/分区表；
- 屏幕/DRM/Panfrost 验证出现不可恢复异常（黑屏/花屏/挂死）且串口无响应；
- 任何命令返回非预期错误，或分区哈希与备份不一致。

## 路线 2（后续）：完整部署到 userdata（会清空 Android 数据，单独授权）

- 需要 `mkfs.ext4 -L cezanne-root` 的 rootfs 镜像/分区；会擦除 MIUI 数据，必须先确认完整线刷 ROM 可恢复、个人数据已备份并取得单独明确授权。
- 需准备带 `root=LABEL=cezanne-root` 的 boot/recovery 引导镜像及首次启动 init；本次未执行，也不在路线 1 的授权范围内。
- 建议路线 1 验证 Denial/图形通过后再进行路线 2，且保持原厂分区布局，不做 swap 分区。

## 当前授权请求（二选一，均不包含 userdata 写入）

- **批准路线 1 离线准备**：仅生成/校验 NFS-root recovery 镜像与宿主机 NFS 导出脚本，不接触手机；
- **批准路线 1 真机测试**：在离线镜像就绪并给出最终哈希后，授权执行上述 recovery 槽写入/重启/恢复步骤；或者明确指定仅先执行离线准备。
