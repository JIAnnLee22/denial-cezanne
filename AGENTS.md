# AGENTS.md — denial-cezanne / Redmi K30 Ultra 协作规范

本仓库负责 Redmi K30 Ultra（cezanne，MT6885/MT6889）的 Denial 用户态、NixOS 集成与设备测试流水线。
内核、DT、OOT 驱动、boot shim/mkboot 代码位于独立仓库
`JIAnnLee22/cezanne-linux-port`（本仓库 `src/cezanne-linux-port` 是只读锁定副本），不要在
`denial-cezanne` 里直接改内核源码/补丁。

## 1. 当前路线与硬边界

- **当前运行路线 A**：`cezanne-linux-port` 的 Linux `7.3.1-cezanne33`（cezanne 补丁 + OOT 驱动）
  + Arch/Denial 用户态与 NixOS 测试集成。**不是** `denialwm/linux-perpetua`，也没有 MT6885 的
  Perpetua DTS/config/驱动适配。
- **`src/linux-perpetua` 只是锁定参考**（`perpetua/v7.3`，commit `18f06e5`，基线 Linux 7.3.10），
  用于路线 B 评估，不得声称当前已有 Perpetua 支持。`src/phonewave`、`src/denial` 同样是锁定参考。
- 路线 B 工作副本：已 fork `git@github.com:JIAnnLee22/linux-perpetua.git`，当前 fork/上游
  发布分支为 **`perpetua/v7.4`**（`bdc940b`，基线 Linux 7.4.0）；本地工作树在
  `/home/jiannlee22/Project/linux/linux-perpetua`（`upstream` 指向 `denialwm/linux-perpetua`,
  开发分支 `cezanne`）。PR 目标分支应为 `perpetua/v7.4`，不是旧的 `perpetua/v7.3`。
  下面的工作量估算最初按 v7.3/7.3.10 盘点，动工前需按 v7.4.0 基线复核。
- **设备写入必须单独授权**：不要擅自 `fastboot flash`、刷 boot/recovery/misc/userdata/super、
  改分区/槽位、关闭校验或重启手机来跳过验证。原厂备份在 `stock/`（`boot.img`、
  `recovery-stock.img`、`misc-stock.img`），测试前确认恢复路径；`build/nixos-test/build-boot-image.sh`
  生成的 boot 槽镜像带 MIUI 回退（CHOOSER=1）。
- **当前 NixOS 真机测试是 RAM rootfs**：靠 boot/recovery 镜像的 push initrd 接收
  `artifacts/nixos-rootfs-cezanne.tar.zst` 后 `switch_root`；rootfs 重启即丢。重启后若停在
  initrd，需要宿主 `bash build/nixos-test/push-rootfs.sh`。
- **调制解调必须 boot 槽启动**：recovery 槽 lk 不加载/校验 `md1img`，`cezanne_ccci` 会报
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
- 已知限制：ModemManager 能识别 modem（plugin `mtk-ccmni`、IMEI/固件可读），但 SIM 冷启动可能
  报 `sim-missing`（上游 `HARDWARE.md` 已记录需重新插拔 SIM）；无 SIM 时 MD 可能进入
  `exception`。未完成移动数据/SMS/通话实测，不要声称蜂窝数据已验证。
- 验证态：boot 槽启动日志应出现 `cezanne-ccci: boot ROM pass`、`modem state handshake/ready`，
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

## 3. 切换到 `denialwm/linux-perpetua` 的规范与工作量（路线 B）

目标仓库：`https://github.com/denialwm/linux-perpetua`，当前 release 分支为
**`perpetua/v7.4`**（基线 **Linux 7.4.0**）；本地锁定参考 `src/linux-perpetua` 仍是旧的
`perpetua/v7.3`（Linux 7.3.10）。当前树 **0 处 mt6885 适配**。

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

### 3.2 cezanne 差距总账

- `cezanne-linux-port`：**84 个 in-tree 补丁约 2.3 万行**（基线 7.3.1）、**OOT 驱动约 10 万行**
  （connectivity 4.1 万、fingerprint 1.5 万、vdec 1.5 万、scp 1.2 万、camera 7.3k、venc 2.5k、
  modem-ccci 2.8k、apu 1.8k 等）、**DT 约 4.7k 行**；Perpetua 基线 7.3.10 且零 mt6885 适配。
- 基线差异：v7.3 (7.3.10) → v7.4 (7.4.0) 只需关注 7.3→7.4 的上游变化；上述 84 补丁/
  10 万行 OOT/4.7k DT 的数字来自 7.3.1 移植，迁到 7.4 时 rebase 成本需额外评估。
- 最接近的复用模板：**MT6877（pissarro/ivan）**：clock/pinctrl/pmdomain/LVTS/SVS 数据表、
  GT9896、MT6359、CS35L41、AW8697、Panfrost（G77/G68 同为 Valhall v9 JM）；MT6897/tb373fu
  作 `mediatek-lk` 参考。cezanne 当前显示走**经典 `mediatek-drm` cmd-mode**，而 Perpetua 的
  MTK 手机线用 `mediatek-dpu`，显示路线必须尽早定，且这是 P0 最大单项。

### 3.3 工作量估算（资深 MediaTek 内核工程师，已授权真机验证循环）

| 阶段 | 内容 | 人日 |
|---|---|---:|
| **P0** | 7.3.1→7.3.10 rebase、clock/pinctrl/pmdomain/thermal/SVS、CPU DVFS/cpuidle、IOMMU/SMI、DT/bindings、显示 DRM+DSI+J10、Panfrost、GT9896 触摸、USB/TCPC、充电/battery、boot/FDT handoff/config fragments | **50–70**（单人 10–14 周） |
| **P1** | AFE 音频 + MT6359/双 CS35L41 机器驱动、mtk_ccci 并入 MT6885、NFC/IR、外设收尾 | **20–30** |
| **P2** | Camera（ISP6S/seninf）、指纹/TEE、SCP 传感器、APU/vdec/venc、popup/led 等 | **60–120**（可拆分、大量可无限后置） |
| **阻塞项** | MT6635 CONNAC2 Wi-Fi/BT（无 in-tree 驱动）：按规范重写增加 **40–80**；若允许 vendor/OOT 例外另算 | **+40–80** |
| **总计** | | **约 130–300 人日；单人 6–12 个月，2–3 人并行 3–6 个月** |

### 3.4 关键风险与建议顺序

1. 先做 **P0 spike（1–2 周）**：`devices/cezanne`、`mt6885.dtsi` + clock/pinctrl/pmdomain
   fragments + `fdt-handoff` boot 验证，验证 Perpetua 构建/检查链路；显示路线（经典 DRM 还是 DPU）
   尽早决策。
2. **MT6635 Wi-Fi/BT 是规范硬阻塞**：无 mainline/in-tree 驱动；建议 P1 先用 USB 网络/RNDIS
   过渡，Wi-Fi/BT/GNSS/FM 单独立项，否则总工期不可控。
3. **Camera/SCP/APU/vcodec 后置**：camsv replay 表来自 MIUI 寄存器 dump，SCP/APU 与 Perpetua
   现有 remoteproc/vcodec 架构异构；不要把它们算进 P0 里程碑。
4. **需提前裁决的规范冲突**：Panfrost 0080–0082 GPU id 伪装/私有 uAPI、fw-reclaim 改 DT
   reserved-memory、mtk-dsi-cmd-kick、replay 表等，在 Perpetua 规范下要么重写、要么剔除、
   要么放独立实验分支；不要偷偷把 OOT/vendor 代码带进 in-tree。
5. **充电 hazard 类验证周期长**：bq25970 直充、xmusb350 QC/协议、gauge 与热保护必须保守验证，
   保留原厂保护策略，不能跳过热安全/电池验证。
6. **模组代差**：Perpetua `mtk_ccci` 目前只有 MT6877 数据，DL/DPMAIF/CCIF 与 MT6885 存在代差；
   SIM 冷启动在 cezanne 上已知未完全解决。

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
