# A0.2 恢复资料与备份清单

状态：本地保密（`stock/` 不提交 Git、不对外分发；含设备校准/标识数据）
生成时间：2026-12-25，仅从已连接的原厂 MIUI 系统只读采集

## 原厂镜像与分区备份

目录：`stock/miui-V14.0.5.0.SJNCNXM/`（`stock/boot.img` 为 boot 副本）

| 文件 | 大小（bytes） | SHA-256 | 用途 |
|---|---:|---|---|
| `boot-stock.img` | 67,108,864 | `1b9b24c38cfdc4e40c145196cbc830f840fbf88cfe54c6b49d739f1397ca0054` | 匹配 V14.0.5.0.SJNCNXM 的原厂 boot；`linux-cezanne` 构建的 `stock-boot.img` |
| `scp1.img` | 6,291,456 | `e556153d849f9b93256fc17857fb74e37e9f6e8c6c3a6430ac03b853deecf216` | SCP 传感器协处理器固件 |
| `nvdata.img` | 67,108,864 | `fa7b746e3e70f47358a2c93d5e081d83112be155ae4442594c2f1cc159cb430d` | Wi-Fi/BT MAC 与校准，机密 |
| `nvcfg.img` | 33,554,432 | `92620c0eede15fbad03a9d9ab5016cd704cb0f7b9f6bda859146f116585859a3` | 传感器校准，机密 |
| `persist.img` | 71,163,904 | `4aaad1d4ddbb8c90370fbae9a36ffeb464959b3f16a39db5cdb0368b64ee993d` | 扬声器/霍尔等校准，机密 |
| `protect1.img` | 8,388,608 | `845fa341c7661b8d77639625b0dacecfd3bbab37198cb5c3cc2e61caba1102c6` | 基带 NVRAM 备份，机密 |
| `protect2.img` | 8,388,608 | `2ccd1b5742afc9913857f81ee5f473df00d4995f99d7a357d73e2d10be68a37b` | 基带 NVRAM 备份，机密 |
| `vendor-stock.tar` | 40,068,608 | `ebb56ac7f4a47bac33c1e02cee0181186eee65e180bdd9db872cf061ab41bf64` | 原厂 `/vendor/firmware`、`/vendor/etc/mdota`、`/vendor/lib64/libmnl.so` 原始归档 |
| `stock-firmware.tar.zst` | 3,346,525 | `1b83a695ffc9bea09c21681a6116b30e25eec7869ca01ad19fdbceafc0c3b53a` | 按 `collect-stock-firmware.sh` 布局打包，`cezanne-firmware` 构建源 |

已校验（采集时）：
- `extract-dsp.py` 从 `libmnl.so` 提取的 `gnss-l1.bin` / `gnss-l5.bin` SHA-256 与项目针对 V14.0.5.0.SJNCNXM 写死的摘要一致（`134cfb93…` / `5bae0462…`）。
- `scp1.img` MediaTek image header 有效（6 section，有效负载 1,336,096 bytes）。
- `stock-firmware.tar.zst` 内已包含 `linux/firmware/PKGBUILD` 要求的全部 vendor 文件、`mdota`、`libmnl.so`、`scp1.img` 与 `SHA256SUMS`。

## 未备份/待补齐项

- `super`（9,126,805,504 bytes）未拉取完整镜像；vendor 固件所需内容已单独采集。若后续需要完整恢复包，另拉 `super.img` 或下载官方完整线刷包。
- `userdata`（~465 GiB）未备份，属用户数据；任何刷机/清机前需用户另行备份。
- 官方完整线刷包（fastboot archive）：`cezanne_images_V14.0.5.0.SJNCNXM_20230705.0000.00_12.0_cn_1342c50d37.tgz`（约 5.3 GB，CN 版）尚未下载到本地；仅作为恢复资料候选项，不执行刷写。

## 恢复约束（待真机阶段授权后细化执行步骤）

- 当前未执行任何 `fastboot boot`/`fastboot flash`/写入分区命令。
- 后续若获授权：先核对 bootloader 状态与 `vbmeta`/AVB 约束，保留 `stock/boot.img`，失败时仅可回退已授权的 boot 分区；不得修改 `preloader`/`lk`/`tee*`/`vbmeta`/`dtbo`/分区表（遵循方案 2.2/9 节）。
- 本备份目录含设备机密数据，不进入 `manifest.lock` 以外的公开产物，不复制到仓库提交内容。
