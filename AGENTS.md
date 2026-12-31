# AGENTS.md — denial-cezanne / Redmi K30 Ultra 协作规范

本仓库负责 Redmi K30 Ultra（cezanne，MT6885/MT6889）的 Denial 用户态、NixOS 集成与设备测试流水线。
内核与 DT 在各路线的独立仓库维护，不要在 `denial-cezanne` 里直接改内核源码/补丁。

## 1. 当前路线与硬边界

- **路线 B（活跃适配）**：`../linux-perpetua` 的 `cezanne` 分支已在真机启动 Denial 桌面，
  **尚不能宣称日用或 PR 就绪**（证据与验收见 §3）。fork 为 `JIAnnLee22/linux-perpetua`，
  PR 目标为 `denialwm/linux-perpetua` 的 `perpetua/v7.4`。
- **路线 A（对照）**：`JIAnnLee22/cezanne-linux-port` 的 `7.3.1-cezanne33`（补丁、OOT 驱动、
  boot shim/mkboot）配合 Arch/Denial 与 NixOS 测试。按镜像核对内核和模块来源，不能假定所有
  NixOS 镜像均已切换到 B。
- **`src/*` 是只读锁定副本**：`src/linux-perpetua` 仍是 `perpetua/v7.3`（`18f06e5`，Linux
  7.3.10），不代表 B 的进度；`src/cezanne-linux-port`、`src/phonewave`、`src/denial` 同样只读。
- **设备写入必须单独授权**：不要擅自刷写 boot/recovery/misc/userdata/super、
  改分区/槽位、关闭校验或重启手机来跳过验证。原厂备份在 `stock/`（`boot.img`、
  `recovery-stock.img`、`misc-stock.img`），测试前确认恢复路径；`build/nixos-test/build-boot-image.sh`
  生成的 boot 槽镜像带 MIUI 回退（CHOOSER=1）。
- **当前 NixOS 真机测试是 RAM rootfs**：靠 boot/recovery 镜像的 push initrd 接收
  `artifacts/nixos-rootfs-cezanne.tar.zst` 后 `switch_root`；rootfs 重启即丢。重启后若停在
  initrd，需要宿主 `bash build/nixos-test/push-rootfs.sh`。
- **调制解调器验收必须从 boot 槽启动**：recovery 槽 lk 不加载/校验 `md1img`，路线 A 的 `cezanne_ccci` 会报
  `MD boot ROM did not pass`；boot 槽镜像正常启动才能得到 `boot ROM pass` 和 `modem state ready`。
- **禁止提交**原厂固件/校准 blob、`artifacts/`、`stock/`、rootfs、日志、密钥、设备唯一标识；
  这些都在 `.gitignore` 中。`manifest.lock` 只记录可公开的固定版本和哈希。

## 2. 当前功能实现与注意点

### 移动网络（NixOS）

- 相关文件：`nixos/packages/cezanne-modem.nix`、`nixos/packages/modemmanager-cezanne.nix`、
  `nixos/modules/cezanne.nix`、`gnome-apps/cezanne-modem/cezanne-modem-nvram-import`。
- `cezanne.modem.enable`（默认 true）安装 `cezanne-modemd`、`cezanne-speechd`、NVRAM 导入服务、
  78/77 udev rules，并启用带 `mtk-ccmni` 插件和 3 个 AT 解析补丁的 ModemManager
  （`1.24.2-cezanne6`，关闭 introspection 以适配 aarch64/qemu 构建）。ModemManager 显式加入
  `multi-user.target` 并排在 `cezanne-modem.service` 之后。
- NVRAM 从 `nvdata`/`nvcfg`/`protect1`/`protect2` 只读复制到 `/var/lib/cezanne-modem`；脚本在已有
  NVRAM 时返回 0（避免 persistent root 上 oneshot 失败）。`cezanne-modemd` 的 firmware 路径已改为
  `/run/current-system/firmware/mediatek/cezanne/`。
- **路线 A 历史限制**（路线 B 端口及验收见 §3）：ModemManager 能识别 modem（`mtk-ccmni` 插件，
  IMEI/固件可读），但 SIM 冷启动可能
  报 `sim-missing`（上游 `HARDWARE.md` 已记录需重新插拔 SIM）；无 SIM 时 MD 可能进入
  `exception`。未完成移动数据/SMS/通话实测，不要声称蜂窝数据已验证。
- 路线 A 验证态：boot 槽启动日志应出现 `cezanne-ccci: boot ROM pass`、`modem state handshake/ready`，
  `/dev/wwan0at0`、`/run/cezanne-modem/at-ready`、`wwan0` 存在。

### 相机（路线 A：Snapshot fork + libcamera-cezanne）

- 相关文件：`nixos/packages/libcamera-cezanne.nix`、`nixos/packages/snapshot-cezanne.nix`、
  `nixos/packages/cezanne-photo.nix`、`nixos/modules/cezanne.nix` 的 `cezanne.camera.enable`。
- **实现依据是 cezanne-linux-port 的主线适配**：libcamera **v0.7.2** +
  `software-patches/libcamera/0001-cezanne.patch`，仅构建 simple pipeline/simple IPA，开启
  `softisp-gpu` 和 GStreamer `libcamerasrc`；Snapshot **51.0** +
  `gnome-apps/snapshot/0001-cezanne-fork.patch`；`/etc/libcamera` 配置和 4 个 IPA tuning
  （`hi1337`/`imx682`/`s5k3t2`/`s5k5e9`）来自 `linux/system/cezanne-base`。
- 与主线原样的差异：
  - 额外加了 `gnome-apps/snapshot/0002-cezanne-default-main-camera.patch`：fresh profile
    默认选 `imx682` 主摄（否则可能落到 macro 传感器），这是本仓库新增改动；
  - `cezanne-photo`/`cezanne-mono` 用 Nixpkgs OpenCV 4.14 编译（Arch 原版用 OpenCV 5）；
  - 内核 OOT 相机模块（`cezanne_camsv`、`imx682`、`s5k3t2`、`cezanne_sensor`、`dw9719`、
    `fan53870` 等）当前来自 `build/arch/rootfs/usr/lib/modules/7.3.1-cezanne33` 预构建模块树，
    `nixos/packages/cezanne-kernel.nix` 尚未从源码构建这些 OOT 模块；
  - `gst-plugins-cezanne`（硬件解码/回放补丁）、`cezanne-upscale`（APU 64MP）、`cezanne-popupd`
    （前摄升降）未接入，不要声称完整功能矩阵已覆盖。
- **Denial 原生 Camera 未适配**：`denial-app-camera` 依赖 Phonewave `braun`
  （`org.braun.Camera1`），与 cezanne 的媒体拓扑/fourcc/RAW 位对齐不兼容，已从
  `denial-apps` 基础包移除；Denial launcher 中的 Camera 是 Snapshot。
- 真机验证基线：Snapshot 能枚举 5 个 camera、加载对应 `/etc/libcamera/ipa/simple/*.yaml`，配置
  `1080x1442-ABGR8888` simple 流并收到首帧，`org.gnome.Snapshot` 窗口在 Denial 中绘制；iio
  orientation 查询有 warning（不影响取景）。

### Denial 配套应用

- `nixos/packages/denial-apps.nix` 重打包官方 aarch64 phone 仓库 `2026.12.25.r329` 的：
  Files、Gallery、Clock（含 `denial-clockd` / `denial-clock-wake`）、Phone（Calls+Messages）、
  Sensors。Camera 不在其中（见上）。
- 通过 `services.denial-phone.apps` 接入 systemPackages/systemd.packages/dbus；Denial 会话环境
  必须保留 `XDG_DATA_DIRS=/run/current-system/sw/share:/run/opengl-driver/share`，否则 launcher
  扫不到 desktop 文件。
- 限制：Phone 依赖 Phonewave `dmail`（未集成，会报 `ServiceUnknown`）；Sensors 依赖 `steinerd`
  （未集成）；Packages 依赖 pacman/libalpm，NixOS 上跳过；Files/Gallery/Clock 可独立使用。

### NixOS 测试流水线（常用）

```bash
cd /home/jiannlee22/Project/linux/denial-cezanne
bash build/nixos-test/userns.sh nix --store local build --no-link --print-out-paths -f build/nixos-test/expr.nix
bash build/nixos-test/userns.sh bash build/nixos-test/collect-closure.sh
python3 build/nixos-test/build-rootfs.py
bash build/nixos-test/userns.sh bash build/nixos-test/run-activation.sh
python3 build/nixos-test/pack-rootfs.py
bash build/nixos-test/build-push-image.sh
bash build/nixos-test/build-boot-image.sh
# 当前手机 SSH: root@172.16.42.1，key build/diag/ssh/id_ed25519
```

- `build/nixos-test/run-activation.sh` 在 userns 里可能返回 `activation rc=1`（users/specialfs 片段
  在 uid/gid 映射下失败），但 `/etc/static`、systemd units、etc 文件仍会生成；打包前确认关键
  `/etc` 链接/服务单元，不要只看 rc。
- 新文件要先 `git add -N <file>`（flake 以 git 树为源），否则 Nix 报 "not tracked by Git"。
- userns overlay store 在替换下载缓存时可能触发 Nix 2.35 `rename-tmp` 崩溃：先在宿主
  `nix build --no-link --option extra-platforms aarch64-linux .#packages.aarch64-linux.<pkg>` 预取
  依赖（到编译失败即停），清理 `build/nixos-test/userns-root/store-upper/tmp-*`/`rename-tmp-*`，
  再进 userns 构建。
- 解包自带 vendor 的 tarball（如 snapshot）在 userns 下 tar 会尝试 chown 到未映射 uid；用
  `tar --no-same-owner` 的 `unpackPhase`。
- `artifacts/nixos-rootfs-cezanne.tar.zst` 解压后约 4.0GB，RAM tmpfs 上限 5G；不要随意往 rootfs
  加回大量 GStreamer/GTK 依赖，先检查体积。
- 真机测试/重启/刷写前确认授权与恢复路径；当前测试机的 SIM/外设状态可能变化，验证前用 SSH
  实测，不要依赖旧结论。

## 3. `linux-perpetua` 移植评审（路线 B）

**已过真机桌面 bring-up，当前优先复现基线和验证无线、蜂窝业务。** 日用可靠性和上游交付
需要分别验收。本次只读评审未上机，以下是固定快照：

- `denial-cezanne`：`cba75a9`；`../linux-perpetua`：本地 `origin/perpetua/v7.4`（Linux 7.4.0，
  `bdc940b88`）到 `cezanne`（`a79b197e1`）共 145 个提交。分支无跟踪，这不是未推送数（见 §4）。
- 主工作区 `docs/perpetua-cezanne-record.md` 的本地未提交内容记至 fix19；`../build-perpetua/`
  有 fix20–25 镜像，不代表已验收。不能把旧版真机成功或失败外推到当前快照。

### 3.1 Perpetua 项目规范（必须遵守）

- 设备目录：`devices/<codename>/device`（仅 `name/vendor/soc/boot` 四字段）、
  `devices/<codename>/kernel.config`（含 `CONFIG_BUILTIN_DTB_NAME="<vendor>/<soc>-<vendor>-<codename>"`）、
  可选 `devices/<codename>/dt-schema.known`。
- config 合并顺序：`defconfig` → `mobile.config` → `<vendor>.config` → `<soc>.config` →
  `devices/<codename>/kernel.config`；`devices/config` 会检查 fragment 是否被 Kconfig 静默丢弃。
- SoC 目录约定：`arch/arm64/boot/dts/mediatek/mt6885.dtsi` + 板级 dts；驱动必须 in-tree，
  带 binding/Kconfig；按 topic 拆分提交（upstream backport → SoC dtsi → bindings → drivers →
  板级 dts → config），每个逻辑变化一个 commit，过 `checkpatch.pl`。
- 质量门禁：`devices/config` + `make ARCH=arm64 LLVM=1 O=... Image modules dtbs` 无新警告；
  `devices/check cezanne OBJDIR BASE` 全过；`devices/handoff/test BUILTIN.dtb STOCK.dtb ...`
  三组断言通过（自己 0、跨设备 2）；boot 链 `devices/boot/android-v2` 或 `mediatek-lk` +
  `fdt-handoff` 打包自校验通过。
- boot/handoff：`android-v2` 支持 header v2/pagesize/gzip/raw/AVB NONE/`--tail`/`--evidence`；
  FDT handoff 在 `/chosen/fdt-handoff` 声明 `stock-compatible`、`stock-model`、
  `keep-initrd` 及板级 stock→target 属性映射；不得依赖 bootloader 的 stock DTB 做目标配置。
- Phonewave 配合：`devices/<codename>/{device.toml,boot/build-boot.sh,boot/tail/...}` +
  `services/*`；`device.toml` 记录 soc/dtb/display/touch/gpu/haptics/boot partitions/running；
  tail 放 `phone.conf`、`stock-firmware.conf/.sha256`、`tail-packages`、服务配置；固件从设备
  分区只读挂载，vault/blob 不入库。
- **明确禁止**：OOT/vendor stack、`drivers/*/vendor`、`#include "x.c"`/文本 include、
  `of_machine_is_compatible()` 板级分支、`module_param` 控制硬件使能、把参考内核 shared 改动
  直接搬入（先 upstream/backport，再重写）。参考内核只作为证据，不是基线。
- **完成定义**：Gate 1 构建/检查全过；PR 附功能矩阵（display/touch/storage/USB/Wi-Fi/BT/audio/
  charging/battery/sensors/thermal/suspend/modem/camera，标注 works/partly/not）和 Step 0
  `record.md`（恢复路径、分区备份、boot 解包、stock FDT、参考内核 pin）。

### 3.2 移植进度与证据边界

内核已有 `devices/cezanne/{device,kernel.config,dt-schema.known}`（`boot=android-v2`）、
`arch/arm64/configs/mt6885.config` 和 `arch/arm64/boot/dts/mediatek/` 下的 `mt6885.dtsi`、
`mt6885-xiaomi-cezanne.dts`，启动采用内置 DTB + FDT handoff。

| 子系统 | 已有证据 | 尚不能确认 |
|---|---|---|
| 启动与桌面 | 历史真机：NixOS RAM rootfs、SSH、Denial；经典 `mediatek-drm` cmd-mode 双 pipe 点亮 J10，背光、GT9896 触摸可用，Panfrost probe | GPU 性能、长期稳定性 |
| 平台与供电 | 历史真机：UFS、CPU DVFS/SVS、USB/TCPC、基础充电与 gauge | 热保护、快充、休眠恢复 |
| MT6635 无线 | fix16–19：BT `hci0` UP，Wi-Fi 有 `phy1`/`wlan0`，当时未扫出网络 | Wi-Fi 联网、BT 配对重连 |
| 蜂窝 | fix15：`mtk_ccci` 在 MT6885 上完成 probe、BROM、HS1/HS2 | SIM 冷启动、数据、短信、通话 |
| 音频与系统集成 | AFE/MT6359 + 双 CS35L41 与 NixOS 模块已接线；音频、持久化 rootfs 均仅有离线证据 | 实机播录、持久化启动与回退；Phonewave `device.toml`/tail 尚未闭环 |
| 其他外设 | SCP 传感器、相机 ISP6S/seninf、指纹/TEE、APU、编解码缺少 B 实机验收证据 | §2 路线 A 的 Snapshot 首帧不计入 B |

### 3.3 改进优先级与验收条件

- **P0 可复现**：逐次记录内核与用户态提交、kernel/rootfs/启动镜像哈希，脱敏日志仅本地留存。
  按 §1 确认授权与恢复路径后，用同一组产物回归冷启动、SSH、桌面、触摸和 USB，再逐项验证业务。
- **P0 Wi-Fi/BT**：DTS 的 `firmware-name` 为 `mediatek/cezanne-wifi-nvram.bin`；
  `mt76/mt7921/soc.c` 中 CLC 先于 host NVRAM，涉及分片与统一命令。`nixos/modules/cezanne.nix`
  已转为 `mt7921-soc`/`btmtksoc` 绑定。核对从 `nvdata` 只读提取的校准数据是否在绑定前到达
  固件路径，确保导入、加载和命令失败可定位；不能仅凭旧扫描结果判定根因。验 Wi-Fi 扫描、关联、
  取址、双向传输；验 BT 地址跨重启稳定、配对与重连，不记录地址值。
- **P0 蜂窝**：CCCI 端口与 sysfs、`nixos/packages/cezanne-modem.nix` 和 udev 已适配。逐段验
  boot 槽 modem ready → `/dev/wwan0at0` → `/run/cezanne-modem/at-ready` → ModemManager 冷启动
  无需重新插拔即可识别 SIM → 建立 bearer 并通过 `ccmni0` 双向传输。另列两项：短信收发；
  通话呼入、呼出及双向语音。握手或端口出现不能替代业务验收。
- **P1 音频与传感器**：核对 DSP 固件加载和 UCM 路由，分别验证双扬声器播放与麦克风录音；
  验证 SCP 传感器校准、轴向、采样和唤醒后恢复。
- **P1 稳定性**：多轮休眠唤醒后复核显示、触摸、网络及待机耗电；核对供电切换、gauge 读数和
  热限流。bq25970 直充、xmusb350 QC/协议须保守验证，保留原厂保护策略，不得跳过热安全或
  电池验证。持久化 rootfs 要验证重启后数据保留、启动失败时可回退至已知可用环境。
- **P2 后置**：相机先验 ISP6S/seninf 媒体拓扑与首帧；指纹/TEE、APU、vdec/venc 分项提供
  实机证据，不以路线 A 的 OOT 模块或寄存器 replay 表代替 in-tree 实现。

### 3.4 独立交付门禁（待复核）

按 §3.1、`.github/CONTRIBUTING.md` 和 `devices/README` 在候选提交上复跑构建、检查、handoff
与打包自校验。handoff fixture 的内核区间仍是临时值，须经授权据真机 `/proc/iomem` 校正后
重跑断言。补齐 Phonewave 设备配置、tail 与服务，清理实验痕迹，按 §4 逐提交审核历史，附上
Step 0 记录与功能矩阵；桌面启动或生成镜像均不能替代这些门禁。

## 4. 提交与推送规范

- **验证有进展先 commit**：任何修改经离线构建/检查或真机验证确认有进展后，先做本地 commit
  再继续下一项工作；不要把大量已验证改动堆在工作区。commit 按单一逻辑变化拆分，提交信息
  说明改动与原因。
- **push 前审核未 push 提交**：需要 push 前先检查所有未 push 提交（`git log @{u}..HEAD`、
  `git diff @{u}..HEAD`），逐条对照 Denial/linux-perpetua 上游规范
  （`.github/CONTRIBUTING.md` 与 `devices/README`）：提交拆分与顺序（upstream backport → SoC
  dtsi → bindings/drivers → 板级 dts → config fragments）、标题前缀、`checkpatch.pl`、禁止
  OOT/vendor/`of_machine_is_compatible`/文本 include/module_param 使能硬件、PR 描述所需证据与
  AI 模型声明等。
- **无跟踪分支**：显式指定审核基线（本次内核快照 `base=bdc940b88`），使用 `git log "$base"..HEAD`
  和 `git diff "$base"..HEAD` 审核整组移植；另核对实际推送目标的远端引用，确认哪些提交尚未推送。
- **不合格的未 push 提交必须重写**：若审核发现不符合规范，用 `git rebase -i`、`git commit
  --amend` 或重新拆分/合并提交并改写提交信息，符合规范后再 push；不要用额外 commit 叠在未
  push 历史上修补。已 push 的提交不要随意重写（除非已与上游明确协调）。

## 5. Agent 协作规范（Subagent 为主）

- **主会话只负责任务安排和结果验收**：主会话（主代理）只负责拆解任务、明确约束与验收标准、
  委派 subagent、整合与验收子代理结果；不亲自做文件调研、实现、构建、调试、提交、文档修改、
  设备操作等任何具体执行工作。所有具体执行工作必须交给 subagent。
- **默认以 subagent 为主要开发方式**：将任务拆成边界清晰、可独立验证的小块，优先委派给
  subagent 并行推进，避免单个主会话堆积过多文件、日志和长构建上下文导致遗漏或误判。
- **适合委派**：所有具体执行工作，包括多文件/跨模块调研、驱动与补丁盘点、日志分析、独立实现、
  构建/检查、checkpatch、代码评审、文档整理、提交拆分/rebase/amend/本地 commit、测试矩阵分析
  以及经授权的设备操作。
- **Profile 选择**：只读调研用 `explore`，代码评审用 `review`，会改文件的实现用 `general` +
  `isolation: "worktree"`；先检查 diff 再 apply/discard。长任务用 `async: true`，通过
  `action: "wait"` / `subagent_wait` 收集，不要轮询状态。
- **给足任务上下文**：每个子任务明确目标、仓库/路径、已知约束、验收标准、输出格式与禁止事项
  （尤其是禁止设备写入、禁止修改 `src/*` 锁定副本、禁止引入 OOT/vendor 代码进 Perpetua）。
- **控制主会话上下文**：大日志、全量文件列表、批量构建输出在 subagent 或脚本内汇总，只返回
  结论、关键路径/行号、命令结果和未决问题；主会话只验收关键结论与证据，不重复执行子代理工作。
- **提交与设备操作由子代理执行，主会话验收**：代码/文档修改、构建/检查、checkpatch、
  rebase/amend/拆分提交和本地 commit 均由子代理完成，主会话只验收结果并决定下一步任务。
  涉及重启/刷写/SSH 改设备状态的操作仍必须由用户向主会话明确授权；主会话在委派任务中写明
  精确范围、恢复方案和风险，由执行子代理在授权范围内完成，不得越权。
- 并行任务有依赖或需要合并结论时使用 `synthesis`；子代理结果不得臆测，重要结论需交叉核验。
- 每次阶段性汇报由主会话基于子代理提交的证据整理，不声称未验证项已通过。

## 6. 禁止/必须确认清单（速查）

- 未经明确授权：不刷写任何分区、不改槽位、不重启真机、不自动恢复/写入 `stock`/`userdata`/`super`。
- 不把预构建/临时测试态写成"已完成"；每项功能需有真机或离线证据，区分已验证/推断/待验证。
- 不混用路线 A/B 的内核和驱动；不在 `denial-cezanne` 里修改 `src/*` 锁定源码。
- 不引入新 OOT 内核模块进 `cezanne.nix`/`cezanne-kernel.nix` 而不说明依赖的预构建模块来源。
- 不把 Arch 包里的 OpenCV 5/路径假设照搬进 Nix；NixOS 路径/库版本必须实测或写清差异。
- 不删除 `/etc/libcamera` 配置、`XDG_DATA_DIRS`、`cezanne-bootok`、`cezanne-modem` 等已验证
  workaround；修改前先查 `docs/` 与提交历史。
- 独立调研/打包/评审可优先并行交给 subagent；改动按阶段拆分提交，先检查 diff 再提交。
- 参考文档：`DENIAL-CEZANNE-REQUIREMENTS.md`、`docs/nixos-modem-apps.md`、
  `docs/a3-network-fix.md`、`docs/fingerprint-bringup.md`、`nixos/README.md`、
  `src/cezanne-linux-port/HARDWARE.md`。
