# A2 最小风险真机诊断计划（仅 `fastboot boot` 内存启动）

状态：诊断镜像、主机连接脚本、恢复与停止条件已准备；**尚未执行任何真机重启/启动/写入，等待设备持有人明确授权**。
日期：2026-12-25
设备：Redmi K30 Ultra `M2006J10C` / `cezanne`（当前运行原厂 MIUI V14.0.5.0.SJNCNXM，bootloader 经 `/proc/cmdline` 确认为 unlocked/orange）

## 1. 本次验证目标与范围

- 目标：在不写任何手机分区的前提下，验证离线构建的 `linux-cezanne 7.3.1-cezanne33` 内核能通过原厂 LK 以“内存加载（`fastboot boot`）”方式启动到用户空间，并建立 USB 诊断通道（首选 RNDIS + SSH；备用 USB ACM 串口 shell），采集只读 `dmesg`/设备信息。
- 明确不做：`fastboot flash`、写 boot/recovery/super/userdata/任何分区；不修改 vbmeta/dtbo/preloader/lk/tee；不切换槽位；不安装任何包；不挂载/写入 `nvdata`/`nvcfg`/`persist`/`protect*`；不运行手机内置安装脚本。
- 本次只验证 REQ-03 的最早期部分（内核启动到用户空间 + USB 调试通道）；不替代 A2 图形/Denial 验证。

## 2. 已准备产物

| 文件 | 用途 | 大小 / SHA-256 |
|---|---|---|
| `artifacts/boot-diag-cezanne.img` | 诊断用 boot 镜像（shim + 自建 board DTB + `Image` + 诊断 initramfs，64 MiB 分区尺寸，AVB algorithm NONE，header v2，无原厂 MIUI fallback） | 67,108,864 B / `d416807b1994716a6f145410b57e86e6d488c4c00f0f8cb6d7f58a98d717bcfe` |
| `artifacts/boot-cezanne-7.3.1-33-aarch64.img` | A1 离线 boot 样品（内部无诊断 userland，不用本次测试） | 67,108,864 B / `bd81dcfa3cd5c2c090203daee6bfd1c8a6b99e28d6d9162fc34c0d6d4b15297b` |
| `build/diag/rootfs/` | 诊断 initramfs 根：Alpine minirootfs aarch64 3.22（busybox/musl/ip）+ Dropbear 2025.88 + utmps/skalibs + 自定义 `/init` | `init` 仅配置 USB gadget/configfs、proc/sys、RNDIS IP 172.16.42.1/24、dropbear SSH、ACM 串口 shell；不挂载块设备 |
| `build/diag/ssh/id_ed25519[.pub]` | 诊断 SSH 密钥（仅本地，已公钥写入 initramfs `/root/.ssh/authorized_keys` 与 `/etc/dropbear/authorized_keys`，密码登录禁用） | 本地私钥保持 600 |
| `build/diag-host-connect.sh` | 主机检测 USB 网卡并配置 172.16.42.2/24（NetworkManager/nmcli，失败回退 sudo ip） | — |
| `build/diag-ssh.sh` | 主机 SSH 进入诊断系统（root@172.16.42.1） | — |
| `build/diag-serial.py` | 备用：打开 `/dev/ttyACM*` 发送只读诊断命令并保存日志（`logs/a2-serial-*.txt`） | — |

诊断镜像已验证（`logs/diag-boot-unpack.txt`、`logs/diag-boot-avb.txt`）：header v2/2048、kernel load 0x40080000、ramdisk 0x47c80000、tags 0x4bc80000、dtb 0x4bc80000、dtb section 198,101 bytes 与原厂一致；ramdisk 4,294,787 B；board DTB bootargs 已使用 `loglevel=8 ignore_loglevel`、`console=tty0`、`panic=5`，并保留 `pstore@4d010000` ramoops（兼容 Android `/sys/fs/pstore` 读回）；`KEEP_WDT=1` 让内核接管看门狗（若早期 hang，LK 看门狗仍可复位）。

## 3. 执行步骤（须获授权后执行）

1. **确认现状（只读）**：`adb devices` 确认 `fuxwv4wgfuxojfnz` 在线；`adb shell getprop ro.product.device` 为 `cezanne`。
2. **进入 fastboot（会重启手机，须授权）**：`adb reboot bootloader`。
3. **只读确认 fastboot**：`fastboot devices`、`fastboot getvar product`、`fastboot getvar unlocked`（仅查询；若 `unlocked: no` 则中止，不尝试刷写）。
4. **仅内存启动**：`fastboot boot artifacts/boot-diag-cezanne.img`（只尝试一次；失败/无输出不重试、不改为 flash）。`fastboot boot` 不写任何分区；若该机 LK 不支持/崩溃，长按电源重启即回原厂 MIUI。
5. **等待 USB 诊断通道**（最长 90 s）：
   - 主机应出现 USB gadget 设备（vid:pid `18d1:d002`），并出现 `/dev/ttyACM*` 与新的 USB 网络接口（RNDIS/CDC）。
   - 首选：运行 `build/diag-host-connect.sh`（如需 root/polkit 提示，按提示授权主机侧操作；不涉及手机写入），然后 `build/diag-ssh.sh up` 或 `build/diag-ssh.sh 'uname -a'`。
   - 备用：若网络不可用，运行 `python3 build/diag-serial.py --wait 60` 通过 `/dev/ttyACM*` 与诊断 shell 交互（脚本会自动发送只读命令并保存日志）。
6. **只读采集**（仅执行只读命令）：`uname -a`、`cat /proc/version`、`cat /proc/device-tree/model`、`ls /sys/class/drm`、`dmesg`（保存完整 dmesg）、`ls /sys/fs/pstore`、`cat /proc/cmdline`（本地留存前去除序列号等标识）。记录驱动 probe 情况（config 中 `DRM_MEDIATEK=y`、`DRM_PANFROST=y`、`TOUCHSCREEN_GOODIX_YELLOWSTONE=y`、`SCSI_UFSHCD=y`、`MAGIC_SYSRQ=y` 等为内建；模块未打入诊断 initramfs，本测试不加载模块）。
7. **退出并回到原厂系统**：优先在诊断系统中只执行 `echo b > /proc/sysrq-trigger`（重启；不写分区）；若不可用，长按电源键约 10 秒强制重启；设备应重新进入原厂 MIUI。禁止在 fastboot 模式下执行任何 flash 命令。
8. **日志留档**：将主机采集的 SSH/串口输出与宿主 `dmesg` USB 记录保存到 `logs/a2-*.txt`；回到 MIUI 后可用只读方式读取 `/sys/fs/pstore`（`adb shell su -c 'ls /sys/fs/pstore'`，仅读不写）补充 ramoops 内核日志。

## 4. 恢复与停止条件

- **分区零修改**：本次唯一操作是 `fastboot boot` 内存加载，不写 boot/recovery/vbmeta；最坏情况强制断电重启即回原厂 MIUI。已有 `stock/boot.img`（sha256 `1b9b24…`）与 nvdata/nvcfg/persist/protect1/protect2/scp1 备份，但本次不需要也不执行任何刷写恢复。
- **立即停止条件**：`fastboot boot` 报错、卡住或进入未知界面；90 s 内无 USB gadget/串口/网络；设备异常发热、反复重启、黑屏无响应；出现任何写入/格式化提示；USB 主机侧异常。出现任一情况立即长按电源强制重启、保持不刷写，并记录现象。
- **不重试/不升级操作**：首次内存启动异常即停止，不尝试 `fastboot flash`、不改动 vbmeta、不切换槽位、不尝试第二个镜像。
- **授权边界**：本文件不构成自动执行授权；执行前需设备持有人明确确认本轮“仅 `fastboot boot` 内存启动 + 只读诊断”。

## 5. 预期结果判定

- 成功（最小）：设备进入用户空间，USB ACM/RNDIS 至少一个通道可用，`uname -a` 显示 `7.3.1-cezanne33 aarch64`，dmesg 采集成功，随后可正常重启回 MIUI。
- 部分成功：内核有早期日志（tty0/pstore 或在回 MIUI 后 `/sys/fs/pstore` 可读）但未到用户空间/USB 通道；记录日志并停止，不刷写。
- 失败：无任何日志/反复重启；强制回原厂系统，记录并停止。
