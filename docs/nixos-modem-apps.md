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
  Phone（通话/短信）、Sensors。
- 已接入 `services.denial-phone.apps`、`environment.systemPackages`、
  `systemd.packages`、`services.dbus.packages`，并在 Denial 会话设置
  `XDG_DATA_DIRS=/run/current-system/sw/share:/run/opengl-driver/share`。
- 验证：应用二进制均可在 Denial Wayland 会话下正常启动；Clock 的
  `denial-clockd.service` 与 `denial-clock-wake.service` 运行正常；桌面文件出现在
  `/run/current-system/sw/share/applications`。
- 限制：Phone 依赖 Phonewave `dmail`（当前 NixOS 镜像未集成），Sensors 依赖
  phonewave `steinerd` 后端；Files、Gallery、Clock 可独立使用。Denial Camera 改由
  下面的 cezanne 相机栈提供（原 `denial-app-camera` 依赖 braun，已从基础包移除）。

## 相机（Snapshot fork + libcamera-cezanne）

- `nixos/packages/libcamera-cezanne.nix`：libcamera v0.7.2 + `0001-cezanne.patch`，
  仅构建 simple pipeline + simple IPA，开启 `softisp-gpu`、GStreamer `libcamerasrc`，
  `sysconfdir=/etc` 让 `/etc/libcamera` 配置与 tuning 生效。
- `nixos/packages/snapshot-cezanne.nix`：Nixpkgs Snapshot 51.0（与 fork 基线一致）
  叠加 `gnome-apps/snapshot/0001-cezanne-fork.patch`，wrapper 加入
  `cezanne-photo`/`cezanne-mono` PATH 和 libcamera GStreamer 插件路径。
- `nixos/packages/cezanne-photo.nix`：用 Nixpkgs OpenCV 4.14（代替 Arch OpenCV 5）
  构建 `cezanne-photo` 和 `cezanne-mono`。
- `cezanne.camera.enable` 安装 `/etc/libcamera/configuration.yaml` 与 4 个 IPA
  tuning yaml、`modules-load.d/cezanne-camera.conf`（`system_heap`/`cma_heap`）和
  `62-cezanne-dma-heap.rules`；内核 OOT 相机模块随现有 prebuilt 模块树加载。
- 真机验证：Snapshot 识别到 5 个 camera（imx682/s5k3t2/hi1337/s5k5e9/ov02b1b），
  使用对应的 `/etc/libcamera/ipa/simple/*.yaml`；simple 流 `1080x1442-ABGR8888`
  配置成功并从 `/dev/video4` 收到首帧，Denial 中 Camera 窗口正常显示/绘制。
- 已知：iio-sensor-proxy 未运行，Snapshot 的方向 D-Bus 查询有 warning（不影响取景）；
  64MP AI 超分（cezanne-upscale/APU）、HDR/人像后处理尚未逐一真机验证。
