# A3 真机测试快速启动

前提：手机当前为 stock MIUI，已开启 USB 调试并连接宿主（序列号 `fuxwv4wgfuxojfnz`，可用环境变量 `SERIAL` 覆盖）。

```bash
cd /home/jiannlee22/Project/linux/denial-cezanne

# 启动 Arch rootfs + Denial（仅刷写 recovery 槽；启动约需 2-3 分钟）
bash build/a3-run-test.sh start

# 查看状态
bash build/a3-run-test.sh status

# 手机屏幕自动锁屏后唤醒并解锁（默认密码 alarm）
bash build/a3-run-test.sh unlock

# 采集日志到 logs/a3-*.txt
bash build/a3-run-test.sh logs

# 结束测试：重启回 MIUI、恢复原厂 recovery 并校验分区哈希（必须执行）
bash build/a3-run-test.sh stop
```

说明：
- 启动使用 `artifacts/recovery-arch-push.img`（recovery 槽，128 MiB）与 `artifacts/arch-rootfs-cezanne.tar.zst`；rootfs 只存在于手机 RAM（tmpfs），不写 userdata/boot。
- 脚本会自动完成：刷测试 recovery → 重启进 recovery → 宿主 RNDIS 配置（优先无 sudo 的 NetworkManager）→ TCP 传输 rootfs → 修复 busybox tar 跳过的 symlink/hardlink → switch_root → 等待 systemd/SSH/Denial → 唤醒解锁。若宿主 `nmcli` 无权限，脚本会提示运行 `sudo bash build/diag-host-connect.sh`，再重试 `start`。
- 屏幕默认 30 秒无操作自动锁屏并 DPMS 关闭；按手机电源键或运行 `unlock` 可唤醒，锁屏密码为 `alarm`。
- 测试过程中若中断，运行 `bash build/a3-run-test.sh stop` 恢复原厂 recovery 与 MIUI；`stop` 会核对 boot/recovery/misc 的 SHA-256。
- WiFi：rootfs 已集成 `cezanne-wifi.service`（加载 conninfra/wlan gen4m 并从 nvdata 读校准/MAC），启动后 `wlan0` 应出现；可在 Denial 设置中或通过 SSH 使用 `nmcli device wifi list` / `nmcli device wifi connect` 连接。
- 移动网络：**recovery 槽测试路线无法启动 modem**（lk 只在 boot 槽加载 md1img）；已离线集成 `cezanne-modemd`/NVRAM 导入/补丁版 ModemManager 并构建 boot 槽测试镜像 `artifacts/boot-arch-push.img`，但刷 boot 槽需要单独明确授权与恢复确认，详见 `docs/a3-network-fix.md`。
- 详细结果与已知问题见 `docs/a3-device-test-result.md`。
