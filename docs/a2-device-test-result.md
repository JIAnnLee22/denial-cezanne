# A2 真机诊断结果（fastboot boot 失败 → recovery 槽诊断启动成功）

日期：2026-12-25
授权：设备持有人授权“最小风险诊断测试”，后续同意继续按作者写槽位路线尝试。
状态：**最终成功**。`fastboot boot` 内存启动路径失败；改为作者流程的 recovery 槽诊断镜像后，`linux-cezanne 7.3.1-cezanne33` 成功从原厂 LK → shim → 内核 → 诊断 initramfs 启动到用户空间，USB RNDIS+ACM 调试通道、DRM/Panfrost/触摸/UFS 等内建驱动均 probe 成功；设备已安全重启回 MIUI，原厂 boot/recovery/misc 分区已全部恢复并校验一致（见第 6 节）。

## 1. 执行记录

执行前确认：`adb` 在线（`M2006J10C`/`cezanne`，`sys.boot_completed=1`）；`/proc/cmdline` 为 unlocked/orange；`getprop` 的 locked/green 为运行态掩盖。

1. `adb -s fuxwv4wgfuxojfnz reboot bootloader`
2. `fastboot devices` → `fuxwv4wgfuxojfnz fastboot`
3. 只读查询：
   - `fastboot getvar product` → `cezanne`
   - `fastboot getvar unlocked` → `unlocked: yes`
   - `fastboot getvar hw-revision` → `cb00`
   - `current-slot` 不存在（非 A/B）
4. 仅内存启动（`logs/a2-fastboot-boot.log`）：
   ```
   Sending 'boot.img' (65536 KB)                      OKAY [  1.743s]
   Booting                                            FAILED (usb_read failed: No such device)
   fastboot: error: Command failed
   ```
   设备在 fastboot 阶段断开 USB（宿主内核日志：13:15:01 `usb 1-6: USB disconnect, device number 32`），约 29 秒后重新枚举为原厂 MIUI（13:15:30，idVendor=18d1 idProduct=4ee7, Product `M2006J10C`）。
5. 停止并恢复：按停止条件未重试、未执行任何 `fastboot flash`/分区写入/其它镜像尝试；设备自行回到原厂 MIUI，`adb` 在线。

## 2. 结果与证据

- 设备已回到原厂系统：`uname -a` 为 `4.14.186-perf-00252-g2f26b5917fd6`（原厂内核），`sys.boot_completed=1`（`logs/a2-after-state.txt`）。
- `boot` 分区只读校验：`sha256sum /dev/block/by-name/boot` 见 `logs/a2-after-state.txt`，与 A0 备份 `stock/boot.img` 的 `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054` 一致——**确认本次未写 boot 分区**。
- 未出现诊断 USB gadget（宿主未见 `18d1:d002`；无 `/dev/ttyACM*`、无新网络接口）。
- 回 MIUI 后读到的 `/sys/fs/pstore/console-ramoops`（198,547 B，`logs/a2-pstore-console-ramoops.log`）内容是原厂 4.14 上一次启动日志（结尾为 `arch_reset: cmd = bootloader`），**不含 `7.3.1-cezanne33` 或 `DIAG:` 标记**；证明候选内核/诊断 initramfs 未运行到控制台，pstore 未被主line 内核写入。
- 结论：该机原厂 LK 在本轮未完成 `fastboot boot` 内存启动流程（下载 boot.img 成功、`boot` 命令阶段 USB 设备直接断开/重启回原厂系统），无法用该路径验证 cezanne 内核；与 OnePlus ivan（MT6877）同代 LK 记录“fastboot boot 会 crash LK”现象一致。诊断 initramfs 本身未被启动，因此其正确性尚未经真机验证。

## 3. 作者仓库的启动/部署说明调查（2026-12-25 补充）

公开仓库（cezanne-linux-port `f6c3dfc`）**没有通用安装/启动教程，也没有任何 `fastboot boot` 内存启动说明**；GitHub releases 为空，README 明确“vibecoded / 无任何支持”。可用信息只散落在注释/脚本中：

- 启动链：`HARDWARE.md:153-155`、`linux/PATCHES.md:9-11`、`linux/dts/...`：原厂 LK 从 boot 槽加载 boot.img → shim 替换 LK 传入的 DTB → 主线内核；boot.img 必须带原厂 boot 的 dtb section。
- 测试/调试镜像：`linux/boot/mkboot-mainline.sh:1-15,91-93`：默认（`CHOOSER=0`）构建 **recovery 槽位（128 MiB）** 测试镜像（`PART=recovery`，`bootopt=64S3,32N2,64N2`）；`CHOOSER=1` 才是 boot 槽位镜像（64 MiB，`buildvariant=user`）；`NO_MIUI=1` 去掉 MIUI fallback。
- 作者的实际部署方式：**写入 boot 分区**。`linux/packaging/linux-cezanne/cezanne-flash-boot:1-24` 通过 dd 把 `/usr/lib/cezanne/boot.img` 写入 `/dev/disk/by-partlabel/boot`，旧镜像存 `/var/lib/cezanne/boot-prev.img`；`90-cezanne-boot.hook` 在安装/升级 linux-cezanne 包时自动执行。恢复：Volume Up + Power 进入 recovery 槽的 rescue/installer，再 dd 回 `boot-prev.img`。
- rescue/installer：`linux/boot/installer/README:1-19`：把 Arch RAM-only ramdisk 用 `mkboot-mainline.sh` 打包后 dd 到 **recovery 分区（128 MiB）**；用 misc BCB `boot-recovery` 或 Volume Up + Power 进入，init 清 BCB，从 rescue 经 SSH 操作。
- 全文检索 `fastboot` 仅出现于固件提取（从 fastboot ROM 镜像取 super）和 `HARDWARE.md:146`，**没有 `fastboot boot` 或 `fastboot flash boot` 命令**；即作者的流程不是内存启动，而是写/恢复槽位（且作者设备在运行态用 dd 写 boot，说明其早期 bootstrap 流程未完整公开）。

因此本轮 `fastboot boot` 失败与作者文档一致（作者并未提供该路径）；若要继续真机验证，需按作者的“写槽位”路线另行评审与明确授权（例如恢复槽测试镜像或 boot 分区写入，并先备份 recovery/boot 以便恢复）。

## 4. 后续选项（均需单独授权，不在本轮范围）

1. **先完成离线 A1.4（Mesa）+ 准备可恢复部署方案**，再考虑通过 `fastboot flash boot`（会写 boot 分区；需恢复/回滚评审与单独明确授权）测试；原厂 `stock/boot.img` 已在 `stock/boot.img` 备份，且 boot 分区当前哈希与备份一致。
2. 研究其它不写主 boot 的加载路径（如 recovery 槽位/原厂 LK 命令能力）前，先做只读 fastboot 能力/文档调研；不自动重试 `fastboot boot` 或更换镜像。
3. 保持手机原厂 MIUI 不受影响；本轮未改变任何分区。

## 6. 最终结果：recovery 槽诊断启动成功（2026-12-25）

### 6.1 执行概要

1. 备份原厂 recovery（`stock/recovery-stock.img`，sha256 `1b8c8449…`）和 misc（`stock/misc-stock.img`，sha256 `23e8bfe7…`）；boot 备份已有（`1b9b24c3…`）。
2. 用 `mkboot-mainline.sh` 默认（`CHOOSER=0`，`PART=recovery`，128 MiB，`KEEP_WDT=1 VERBOSE=1`）构建诊断 recovery 镜像 `artifacts/recovery-diag-cezanne.img`（最终 sha256 `1883f73d9beca6b8393e002dd4da9d7feecd6884076cfa8a45252b2f934b9b93`；initramfs 含 Alpine minirootfs aarch64 3.22 + Dropbear + 自定义 `/init`：挂载 devtmpfs/proc/sys/configfs、清 32 字节 misc BCB、创建 USB composite gadget（RNDIS+ACM）、172.16.42.1/24、ACM 串口 shell、dropbear SSH；不挂载/写入任何其它块设备）。
3. `adb reboot bootloader` → `fastboot flash recovery artifacts/recovery-diag-cezanne.img`（写入 recovery 成功）→ `fastboot reboot` 回 MIUI → `adb reboot recovery` 进入 recovery 诊断系统。
4. 约 13:41:05（第 3 次尝试，此前两次 init 脚本缺陷已修复：configfs 挂载点顺序/UDC 只接受设备名/setsid applet 路径）USB gadget `18d1:d002` 出现，宿主出现 `/dev/ttyACM0` 与 RNDIS 网卡 `enp0s20f0u6`；通过 ACM 串口（root shell）采集到完整日志。
5. 诊断后通过串口发送 `echo b > /proc/sysrq-trigger` 重启回 MIUI（init 已清 BCB），再用 fastboot 恢复原厂 recovery；最终只读校验：boot `1b9b24…`、recovery `1b8c84…`、misc `23e8bf…` 均与备份一致（原厂 MIUI 4.14.186 正常运行）。

### 6.2 成功证据（日志 `logs/a2-serial-20261225T140459.txt`，干净 dmesg `logs/a2-diag-dmesg.txt`，sha256 `cf984de7c0ab8804cd8b7baa9c0ceaf6f1172d9a9efae30b3133c6988a010bf4`）

- 内核：`Linux version 7.3.1-cezanne33 (jiannlee22@dnwx) (clang version 21.1.8, LLD 21.1.8) #2 SMP PREEMPT Fri Dec 25 12:49:24 CST 2026 aarch64`，`Machine model: Xiaomi Redmi K30 Ultra`；`Run /init as init process` 在 `0.898s`，`DIAG: init ready` 在 `1.367s`。
- `mtk-power-controller` 那条日志的完整内容与定性：`[   10.978099] mtk-power-controller 10006000.syscon:power-controller: Timed out. Forcing sync_state()`。这是内核 `fw_devlink.sync_state=timeout` 的 10 秒超时提示（由 port 的 bootargs 主动开启），**不是致命错误**：之后系统正常进入用户空间，无 deferred device（`/sys/kernel/debug/devices_deferred` 为空）。
- 内建驱动 probe 成功（dmesg）：
  - 显示：`mediatek-drm` bound OVL/RDMA/COLOR/CCORR/AAL/GAMMA/DSI，`panel-xiaomi-j10-38-08-0a ... taking over the panel from lk`，`fb0: mediatekdrmfb`；
  - GPU：`panfrost 13000000.gpu: mali-g77 id 0x9080 major 0x0 minor 0x1`，`[drm] Initialized panfrost 1.6.0`；
  - 触摸：`Goodix GT9896 (yellowstone)` → `input: Goodix Capacitive TouchScreen`；
  - 存储：`ufshcd-mtk 11270000.ufshci`，TOSHIBA UFS LUN 枚举、`sd 0:0:0:2: [sdc] Attached SCSI disk`；
  - 其它：`mtu3` gadget、MT6360/MT6359/bq25970 电源、`mt6359-gauge`、`mediatek-cpufreq-mcupm`、SVS、LVTS、CS35L41、`mtk_rng`、PMIC keys/RTC 等均 probe。
- 用户空间/调试通道：`/sys/class/drm` 有 `card0`、`card0-DSI-1`、`card1`、`renderD128`；`/sys/class/power_supply` 有 `battery`、`bq25970`、`mt6360-chg`、`tcpm-source-psy`；UDC state=`configured`；USB gadget 产品名 `Redmi K30 Ultra diagnostic`，host 端 `cdc_acm`/`rndis_host` 绑定成功；ACM 串口 root shell 可用。
- **未验证项/遗留**：Dropbear 在诊断 init 中提前退出（dmesg `Early exit: Invalid argument: 22`），因此本轮通过 ACM 串口 shell 采集，没有通过 SSH；SSH/dropbear 原因未排查（不影响内核启动与 USB 串口/网络的验证）。未加载内核模块（诊断 initramfs 未带 modules/firmware，仅验证内建驱动与内核启动）。A2 所需的完整 Mesa/PanVK/EGL/GLES/Denial 图形桌面尚未构建/验证。

### 6.3 分区恢复与当前状态

- 第 2 次尝试后曾只刷写 recovery 分区（128 MiB 诊断镜像）；诊断系统 init 清除了 misc 的 32 字节 BCB；测试结束后通过 fastboot 恢复原厂 `stock/recovery-stock.img`。
- 最终只读校验（当前 MIUI）：boot `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`、recovery `1b8c844932c50e559138c04218d768877240b0726c9f4989550f7164e989a940`、misc `23e8bfe7145f7a9b5e02b65eb1a013978a43b2f160538b8f59155cc70c56676c`，均与备份一致；手机已回到原厂 MIUI（4.14.186）。

### 6.4 本轮新增日志/产物

- `logs/a2-fastboot-flash-recovery*.log`、`logs/a2-fastboot-restore-recovery*.log`
- `logs/a2-serial-20261225T140459.txt`（完整串口输出，含 dmesg 与 ps）
- `logs/a2-diag-dmesg.txt`（1144 行干净内核日志）
- `logs/a2-serial-extra-20261225T140522.txt`（DRM/电源/pstore/UDC 状态）
- `artifacts/recovery-diag-cezanne.img`（最终诊断 recovery 镜像，sha256 `1883f73d…`）
- 主机侧辅助脚本：`build/diag-*.sh/.py`、`build/diag/rootfs/`（Alpine minirootfs + dropbear + 诊断 `/init`）

## 7. 产物

- 失败日志：`logs/a2-fastboot-boot.log`、宿主 USB 枚举记录见 `logs/a2-after-state.txt`
- pstore 只读回读：`logs/a2-pstore-console-ramoops.log`、`logs/a2-pstore-pmsg.log`
- 诊断镜像与方案：`artifacts/boot-diag-cezanne.img`（sha256 `d416807b…`）、`docs/a2-device-test-plan.md`
