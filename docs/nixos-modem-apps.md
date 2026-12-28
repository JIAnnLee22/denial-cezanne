# NixOS 移动网络与 Denial 配套应用验证（2026-12-28）

## 移动网络（cezanne / MT6885）

- NixOS 集成：`nixosModules.cezanne` 的 `cezanne.modem.enable`（默认开启）会安装
  `cezanne-modem` 用户态、NVRAM 导入服务、`78-cezanne-modem.rules` 和打补丁的
  ModemManager（`mtk-ccmni` 插件 + AT 解析补丁），并自动启动 ModemManager。
- **必须从 boot 槽启动**：recovery 槽启动时 lk 不加载并校验 md1img，`cezanne_ccci`
  的 MD boot ROM 检查失败（`MD boot ROM did not pass`）。boot 槽启动可看到：
  - `cezanne-ccci: MD image 0x20c435c bytes, ready to boot`
  - `cezanne-ccci: boot ROM pass, status 0x5443000c 0x53320000`
  - `modem state handshake` → `ready`，生成 `/dev/wwan0at0`、`/run/cezanne-modem/at-ready`
  - ModemManager（1.24.2 + mtk-ccmni 补丁）识别 modem，插件 `mtk-ccmni`，
    IMEI/固件/支持制式正常。
- 当前测试机在 cold boot 时 ModemManager 报 `failed reason: sim-missing`
  （与上游 `HARDWARE.md` 记录的“SIM 冷启动需重新插拔”一致）；未做实体 SIM 重插和
  移动数据连接验证。
- 测试镜像：`artifacts/boot-nixos-push.img`（boot 槽，CHOOSER=1，含 MIUI 回退）
  与 `artifacts/nixos-rootfs-cezanne.tar.zst`（`build/nixos-test/build-boot-image.sh`）。

## Denial 配套应用

- `nixos/packages/denial-apps.nix` 将官方 aarch64 phone 仓库（`2026.12.25.r329`）
  的 Denial 原生应用重打包进 NixOS：Files、Gallery、Clock（含 clockd / RTC wake）、
  Camera、Phone（通话/短信）、Sensors。
- 已接入 `services.denial-phone.apps`、`environment.systemPackages`、
  `systemd.packages`、`services.dbus.packages`，并在 Denial 会话设置
  `XDG_DATA_DIRS=/run/current-system/sw/share:/run/opengl-driver/share`。
- 验证：六个应用二进制均可在 Denial Wayland 会话下正常启动；Clock 的
  `denial-clockd.service` 与 `denial-clock-wake.service` 运行正常；桌面文件出现在
  `/run/current-system/sw/share/applications`。
- 限制：Phone 依赖 Phonewave `dmail`（当前 NixOS 镜像未集成），Camera/Sensors 依赖
  phonewave `braun`/`steinerd` 后端；Files、Gallery、Clock 可独立使用。
