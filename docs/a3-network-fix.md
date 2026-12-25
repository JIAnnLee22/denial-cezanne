# A3 网络修复：WiFi / 蓝牙 / 蜂窝（2026-12-25）

## 原因

`build/arch/rootfs` 此前只装了端口内核与固件，没有把 cezanne-linux-port 的网络用户态集成进去：

1. **WiFi/蓝牙**：内核模块（`conninfra.ko`、`wmt_chrdev_wifi_connac2.ko`、`wlan_drv_gen4m_6885.ko`、`mtk_btif.ko`、`bt_drv_6885.ko`）与 `cezanne-firmware` 固件实际都在 rootfs 中，但缺少 `cezanne-wifi-up` / `cezanne-bt-up` 脚本、`cezanne-wifi.service` / `cezanne-bt.service`、`modprobe.d/cezanne-gps.conf` 与 NetworkManager `50-wake-on-wlan.conf` / `50-wifi-powersave.conf`，因此从来没有人 `modprobe` 或给 `/dev/wmtWifi` 送 NVRAM/上电，`wlan0` 不会出现。
2. **蓝牙**：Arch 的 `bluez-utils` 只有工具，`bluetoothd` 与 `bluetooth.service` 在单独的 `bluez` 包中；原 rootfs 只装了 `bluez-utils`，已补装 `bluez` 并 enable `bluetooth.service`、`cezanne-bt.service`。
3. **蜂窝**：除了缺少 `cezanne-modemd`、`cezanne-modem-nvram-import`、`cezanne-modem.service`、`78-cezanne-modem.rules`、补丁版 ModemManager（`mtk-ccmni` 插件 + `77-mm-mtk-ccmni.rules` + `0001/0002` AT 解析补丁）之外，**recovery 槽启动路径本身无法让 modem 工作**：`cezanne_ccci` 驱动在 probe 时必须从 lk 取得 `md1img` 与 `hdr_tbl_inf` 两个 tag（`linux/drivers/modem-ccci/core.c:540-545`），而 lk 只在 boot 槽正常启动时加载 `md1img`；从 recovery 槽/充电模式启动时 lk 不提供这些 tag，驱动 probe 失败，`cezanne-modemd` 会打印 `cezanne-ccci: no MD image from lk this boot, not retrying` 并以状态 3 退出（`cezanne-modemd.c:2324-2329`）。因此**移动网络必须从 boot 槽启动**，recovery 槽 RAM rootfs 测试路线无法验证蜂窝。

## 已完成的 rootfs 修复（离线）

- 从 `cezanne-base` 安装：
  - `/usr/local/bin/cezanne-wifi-up`、`/usr/local/bin/cezanne-bt-up`
  - `/etc/systemd/system/cezanne-wifi.service`（before NetworkManager）、`cezanne-bt.service`（requires wifi）
  - `/etc/modprobe.d/cezanne-gps.conf`
  - `/etc/NetworkManager/conf.d/50-wake-on-wlan.conf`、`50-wifi-powersave.conf`
  - 启用 `cezanne-wifi.service`、`cezanne-bt.service`、`bluetooth.service`
- 安装 Arch `bluez 5.88-1`（提供 `/usr/lib/bluetooth/bluetoothd`、`bluetooth.service`）。
- 从 `gnome-apps/cezanne-modem` 交叉构建并安装：
  - `/usr/bin/cezanne-modemd`（纯 C / libc，交叉编译自 `cezanne-modemd.c`）
  - `/usr/bin/cezanne-speechd`（gio-unix/json-glib/alsa，交叉编译）
  - `/usr/bin/cezanne-modem-nvram-import`
  - `/usr/lib/systemd/system/cezanne-modem.service`、`cezanne-speechd.service`
  - `/usr/lib/udev/rules.d/78-cezanne-modem.rules`
  - 额外添加 `/usr/lib/systemd/system/cezanne-modem-nvram.service`：首次启动从 `nvdata/nvcfg/protect1/protect2` 只读复制 NVRAM 到 `/var/lib/cezanne-modem`（RAM 测试时每次启动重新导入），`Before=cezanne-modem.service`。
- 安装 Arch `modemmanager 1.24.2-2` 运行时依赖及 **补丁版 ModemManager**：
  - 源码：`ModemManager-1.24.2.tar.xz`（gzip tar，SHA-256 `fbc75adcc0d7b0565f256e7ff4e8872b0a37c4413ff576665f7470932d9c1b68`）
  - 应用 `0001-modem-helpers-parse-3GPP-registration-level-3.patch`、`0002-modem-helpers-allow-spaces-in-CPMS-query-reply.patch`、`0003-plugins-new-mtk-ccmni-plugin-for-MediaTek-SoC-modems.patch`（clean apply）
  - 交叉构建：Arch rootfs sysroot + host clang/lld，`meson` 选项 `--prefix=/usr --libdir=lib`、`-Dplugin_mtk_ccmni=enabled`、`-Dpolkit=permissive`、关闭 introspection/vapi/gtk_doc/bash_completion/tests/examples；`dist_version=1.24.2-cezanne6`；对上游 `meson.build` 仅改 `config_h.set_quoted('MM_DIST_VERSION', ...)`（避免宏未加引号）。
  - 安装 `/usr/sbin/ModemManager`（实际指向 `/usr/bin/ModemManager`，版本 `1.24.2-cezanne6`）、`/usr/bin/mmcli`、`/usr/lib/ModemManager/libmm-plugin-mtk-ccmni.so` 及全部插件、`/usr/lib/udev/rules.d/77-mm-*.rules`、patched service/policy/DBus 配置；已验证插件含 `mtk-ccmni`。
- 为 boot 槽测试补充：
  - `/etc/systemd/system/cezanne-bootok.service`（加载 `cezanne-bootsel` 并写 `boot_ok=1`，重置 shim 失败计数，避免 3 次重启后回退 MIUI）
  - `/usr/local/bin/cezanne-reboot-miui`（`modprobe cezanne-bootsel; force_miui=1; reboot`，用于从 Arch 回 MIUI）
- 重新生成 rootfs 测试 initramfs 时加入 `regulatory.db` / `regulatory.db.p7s` 到 initramfs `/lib/firmware`，避免 cfg80211 在 switch_root 前加载失败。
- 修复 `a3-host-connect.sh` 与 `a3-push-rootfs.py` 的瞬时接口名问题：等待 USB 网卡名称稳定后再激活 `cezanne-diag`，不再误把瞬态 `usb0` 当最终接口导致 `start` 在步骤 3 失败。
- 为避免新服务阻塞启动：`cezanne-wifi.service` 去掉 `Before=NetworkManager.service` 并加 `TimeoutStartSec=45`；`cezanne-bt.service` 加 30 s 超时；`cezanne-modem-nvram.service` 改为 `After=local-fs.target systemd-udev-trigger.service` + 60 s 超时；`cezanne-modem.service` 加 30 s 超时；`cezanne-bootok.service` 去掉 `Before=multi-user.target` 并加 10 s 超时。
- 真机首轮启动更新 rootfs 时曾卡在启动阶段（内核仍响应 ICMP 但 sshd 未监听；怀疑与 WiFi oneshot 阻塞 NM/network.target/sshd 有关）；上述排序/超时修复后需重新测试，并可在 SSH 起来后用 `journalctl -u cezanne-wifi -u cezanne-modem-nvram -b` 定位驱动是否卡住。
- 离线验证：`build/arch/verify-rootfs.py` **147/147 PASS**；`ModemManager --version` 输出 `1.24.2-cezanne6`；`mmcli --version`、`cezanne-modemd -h`、`cezanne-speechd -h` 正常；`cezanne-wifi-up`/`cezanne-bt-up`/`cezanne-modem-nvram-import` shell 语法检查通过。

## 新产物

| 产物 | bytes | SHA-256 |
|---|---:|---|
| `artifacts/arch-rootfs-cezanne.tar.zst`（含 WiFi/BT/modem 用户态） | 598,591,504 | `3c53309ee6e2bf2f51e242c15c681ff7a2c69b22cc76fc91073027a1565a73c0` |
| `artifacts/recovery-arch-push.img`（recovery 槽测试，含 regulatory.db） | 134,217,728 | `c7b96e76647b632d110a3b3a927c42d89686f9bc86938bb7a8d704fa06c8681a` |
| `artifacts/boot-arch-push.img`（boot 槽测试镜像，CHOOSER=1 + MIUI fallback；**尚未刷入**） | 67,108,864 | `2e5b87bce7640fb01803624c0eddb63456132fd0cb75d6bb0691794bd8939375` |

boot 槽镜像信息：`avbtool info_image` 显示 original image size 36,962,304 B、footer 到 64 MiB、`Partition Name: boot`；`unpack_bootimg` 显示 kernel.gz 32,459,418 B、ramdisk 4,300,090 B、dtb 198,101 B。构建脚本 `build/a3-build-boot-push-image.sh`，日志 `logs/a3-boot-push-image-build.log`。

## 测试方法

### WiFi（recovery 槽 RAM rootfs 即可验证）

```bash
cd /home/jiannlee22/Project/linux/denial-cezanne
bash build/a3-run-test.sh start
# 启动后检查 wlan0 / 扫描 / 连接（密码默认 alarm；Denial 设置里也可配置 WiFi）
bash build/a3-ssh.sh 'ip -br link; rfkill list; systemctl status cezanne-wifi.service --no-pager -l; dmesg | tail -80'
bash build/a3-ssh.sh 'nmcli device wifi list --rescan yes'
bash build/a3-ssh.sh 'nmcli device wifi connect "<SSID>" password "<PASSWORD>"'
# 结束后恢复
bash build/a3-run-test.sh stop
```

若 `cezanne-wifi.service` 失败，优先检查 `journalctl -u cezanne-wifi -b`、`/dev/disk/by-partlabel/nvdata` 是否存在、`/dev/wmtWifi` 是否生成及 dmesg 里 conninfra/connac2/NVRAM 错误。

### 移动网络（必须 boot 槽，待单独授权）

当前已准备好 `artifacts/boot-arch-push.img`，但**尚未刷写 boot 槽**。按方案 §2.2，需要单独明确授权与备份/恢复方案：

- 备份：`stock/boot.img`（当前手机 boot 分区 sha256 `1b9b24c3…`）、`stock/recovery-stock.img`、`stock/misc-stock.img` 已在位；完整线刷 ROM 仍不完整。
- 测试流程（授权后执行）：`fastboot flash boot artifacts/boot-arch-push.img` → `fastboot reboot`（shim 默认启动 Arch；lk 正常 boot 槽启动会加载 `md1img`）→ 通过 USB RNDIS 推送 rootfs 并修复/触发 switch_root → 验证 `cezanne-modem-nvram.service`、`cezanne-modem.service`、`ModemManager`、`mmcli -L`、`wwan0`/`wwan0at0`、`ip -br link`、`nmcli`/移动数据 → 用 `/usr/local/bin/cezanne-reboot-miui` 或 `fastboot flash boot stock/boot.img` 恢复，校验 boot/recovery/misc 哈希。
- 停止条件：无法进入 fastboot、启动循环超过 2 次、modem/DRM 异常、或需要写 userdata/super 等未授权分区时立即停止并恢复 `stock/boot.img`。
- 已知上游限制（HARDWARE.md）：SIM 冷启动可能识别不到，需要重新插拔 SIM（SIM tray GPIO43 开关未驱动）；移动数据/SMS/通话下行可用，通话上行音频未验证；boot 槽测试需要后续授权。

## 尚未做

- 尚未对更新后的 rootfs/测试镜像做真机 WiFi 实测；尚未写 boot 槽或做蜂窝实测。
- 未验证 Denial 设置应用内的 WiFi/移动数据 UI；可用 `nmcli`/`mmcli` 作为可靠后台验证路径。
- 未处理 SIM tray 冷启动问题、音频 UCM/通话、摄像头 probe Oops 等既有问题。
