# A0.1 设备基线清单

采集日期：2026-12-25（只读采集；未刷机、未重启、未写入任何手机分区）
采集方式：adb（设备 `M2006J10C`，USB 连接），只读属性与分区查询
原始日志：`logs/a0-device-props.txt`、`logs/a0-partitions.txt`、`logs/a0-dt-model.bin`、`logs/a0-dt-compatible.bin`

## 设备身份

| 项 | 值 |
|---|---|
| 型号 | `M2006J10C`（Redmi K30 至尊纪念版 / Redmi K30 Ultra） |
| 设备代号 | `cezanne` |
| SoC 平台（getprop） | `ro.board.platform=mt6885`，`ro.hardware=mt6889`，`ro.boot.hardware=mt6889` |
| SoC 型号（soc.model） | `MT6889Z/CZA` |
| 设备树 model / compatible | `MT6889Z/CZA` / `mediatek,MT6885` |
| CPU ABI | `arm64-v8a` |
| RAM | 8 GB（项目 HARDWARE.md；本机未另行确认） |
| 系统 | MIUI `V14.0.5.0.SJNCNXM`，Android 12（SDK 31），build `SP1A.210812.016` |
| Build fingerprint | `Redmi/cezanne/cezanne:12/SP1A.210812.016/V14.0.5.0.SJNCNXM:user/release-keys` |
| 运行内核 | `4.14.186-perf-00252-g2f26b5917fd6 #1 SMP PREEMPT Wed Jul 5 20:21:11 CST 2023 aarch64` |
| 分区布局 | 非 A/B（`ro.build.ab_update=false`，无 `ro.boot.slot_suffix`），动态分区 `super`，单 boot/recovery |

只读采集未记录/未导出序列号、MAC、IMEI 等设备唯一标识。

## Bootloader / 验证状态（已确认解锁）

以 bootloader 传入的内核命令行 `/proc/cmdline` 为准（`logs/a0-cmdline-unlock-evidence.txt`，已去除序列号等标识）：

| 证据 | 值 |
|---|---|
| `/proc/cmdline` `androidboot.vbmeta.device_state` | `unlocked` |
| `/proc/cmdline` `androidboot.verifiedbootstate` | `orange` |
| `/proc/cmdline` `androidboot.veritymode` | `enforcing` |

**结论：Bootloader 已解锁（orange/unlocked），与需求方案首表描述一致。**

注意：设备运行态 `getprop`/`ro.boot.*` 报出 `ro.boot.flash.locked=1`、`ro.secureboot.lockstate=locked`、`ro.boot.verifiedbootstate=green`、`ro.boot.vbmeta.device_state=locked`，与 bootloader 实际传入的 cmdline 矛盾，属运行态属性被掩盖（设备装有 Magisk 及 Shamiko/LSPosed 等模块，可能由模块/属性重置隐藏解锁状态）。后续状态判断以 `/proc/cmdline` 或进入 fastboot 的只读查询为准，不能只看 getprop。

本阶段未执行解锁、刷机或重启操作；A2 真机启动仍需按方案单独授权。

## 关键分区（只读查询，完整列表见 `logs/a0-partitions.txt`）

| 分区名 | 块设备 | 大小（bytes） | 备注 |
|---|---|---|---|
| boot | /dev/block/sdc42 | 67,108,864（64 MiB） | 与方案第 9 节一致 |
| recovery | /dev/block/sdc1 | 134,217,728（128 MiB） | 与方案第 9 节一致 |
| super | /dev/block/sdc47 | 9,126,805,504 | 单一动态分区容器，含 vendor/system/product 等 |
| dtbo | /dev/block/sdc44 | 33,554,432 | |
| vbmeta / vbmeta_system / vbmeta_vendor | sdc6 / sdc7 / sdc8 | 8,388,608 各 | |
| lk / lk2 | sdc40 / sdc41 | 8,388,608 各 | lk 为启动链关键分区 |
| tee1 / tee2 | sdc45 / sdc46 | 5,242,880 / 13,107,200 | |
| scp1 / scp2 | sdc29 / sdc30 | 6,291,456 各 | scp1 为传感器协处理器固件 |
| md1img | sdc22 | 209,715,200 | 基带镜像 |
| audio_dsp | sdc25 | 8,388,608 | |
| spmfw | sdc24 | 1,048,576 | |
| mcupm_1 / mcupm_2 | sdc33 / sdc34 | 1,048,576 各 | |
| sspm_1 / sspm_2 | sdc31 / sdc32 | 1,048,576 各 | |
| nvdata | sdc10 | 67,108,864 | Wi-Fi/BT 校准与设备标识，敏感本地数据 |
| nvcfg | sdc9 | 33,554,432 | 传感器等校准，敏感本地数据 |
| persist | sdc13 | 71,163,904 | 扬声器/霍尔等校准，敏感本地数据 |
| protect1 / protect2 | sdc14 / sdc15 | 8,388,608 各 | 基带 NVRAM 备份 |
| nvram | sdc21 | 67,108,864 | 基带 NVRAM |
| preloader_a / preloader_b | mmcblk0boot0 / mmcblk0boot1 | 4,194,304 各 | 双 preloader 分区 |
| userdata | sdc60 | 499,575,128,064 | 未备份到主机（方案边界未要求，且属用户数据） |

无 `init_boot` 分区：当前镜像为 Android boot header v2（kernel + ramdisk + dtb 合一）。

## 原厂 boot.img 基线（A0.2）

文件：`stock/boot.img`（与 `stock/miui-V14.0.5.0.SJNCNXM/boot-stock.img` 同一文件）
SHA-256：`1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054`
大小：67,108,864 bytes

`unpack_bootimg`（`logs/a0-unpack_bootimg.txt`）：

| 项 | 值 |
|---|---|
| header version | 2 |
| page size | 2048 |
| kernel size / load addr | 17,394,181 bytes / `0x40080000`（gzip，magic `1f 8b`） |
| ramdisk size / load addr | 1,142,983 bytes / `0x47c80000` |
| kernel tags load addr | `0x4bc80000` |
| dtb size / address | 198,101 bytes / `0x4bc80000` |
| os version / patch level | 12.0.0 / 2023-07 |
| cmdline | `bootopt=64S3,32N2,64N2 buildvariant=user` |
| boot header size | 1660 |

与需求方案第 9 节参考值逐项一致（boot v2、2048 页、0x40080000、0x47c80000、0x4bc80000、64 MiB boot、128 MiB recovery）。

AVB（`logs/a0-avbtool.txt`）：footer v1.0；Original image size 18,741,248；VBMeta offset 18,743,296（size 1600）；算法 SHA256_RSA2048；partition `boot`；Hash descriptor digest `7e450d4d…`；fingerprint 属性与系统 V14.0.5.0.SJNCNXM 一致。候选 boot 镜像必须保持 header/地址/footer 约束，且不得在未经授权时刷写。

解包文件 SHA-256（`logs/a0-stock-boot-sha256.txt`）：
- kernel `e6f416bdac4b9f87f68017c641ac21eac5ef59e3ba8609ba7c2a3b70362986fc`
- ramdisk `4673e0572147e3f74518cc9b1331cf57eb6ee783349e210a5b5f8dfb5def1f3c`
- dtb `4863a2350631f941112771a084e6fa6d0cfb408f49838f977939b2e82c107229`

## 冒烟结论

设备与需求方案目标机型、MIUI 版本完全匹配；boot 镜像结构数值与方案一致；bootloader 经 `/proc/cmdline` 确认为 unlocked/orange（运行态 getprop 被掩盖为 locked/green）。
