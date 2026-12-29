# Redmi K30 Ultra (cezanne) — linux-perpetua P0 spike plan (1–2 weeks)

目标：在 `JIAnnLee22/linux-perpetua`（`perpetua/v7.4`，Linux 7.4.0）建立 cezanne
（MT6885/MT6889）最小可构建、可检查、可交接（fdt-handoff）的 P0 基线，验证 Perpetua
构建/检查链路并确定显示路线；不触及相机、modem/CCCI、APU、指纹、音频、Wi-Fi/BT 等
P1/P2 子系统，不引入任何 OOT/vendor 栈。

## 当前进度（记录节点：`cezanne` 分支 HEAD `b99307b56`，未 push）

- 已集成 25 个本地提交：设备骨架/board/handoff/config（5）、pinctrl（4）、clock（5）、
  pmdomain（4）、LVTS thermal（7），覆盖 D1–D4 与 D6；全部通过 `devices/config`、
  `Image modules dtbs`（含 W=1）、`devices/check`（dt-schema/handoff identity）、
  `handoff/test`（0/2/2）、checkpatch（仅新文件 FILE_PATH_CHANGES 警告）。
- 进行中/未开始：D7 显示路线决策、D8 触摸 GT9896/Panfrost、D9–D10 汇总与真机 boot
  验证未开始（Perpetua 内核尚未上机；thermal 与其余主题一样仅离线验证）。
- 真机证据当前仅来自路线 A 参考内核（7.3.1-cezanne33 + NixOS RAM rootfs），详见
  `docs/perpetua-cezanne-record.md`。

## 约束

- 参考内核 `cezanne-linux-port`（v7.3.1 + 84 个 in-tree 补丁 + ~10 万行 OOT 驱动）仅作为
  设备事实证据，不作为基线；禁止 OOT/vendor、`of_machine_is_compatible()`、文本 include、
  `module_param` 使能硬件。
- 提交按 upstream backport → SoC dtsi → bindings → drivers → 板级 dts → config fragments →
  `devices/` 顺序拆分，每个逻辑变化独立提交并通过 `scripts/checkpatch.pl`。
- 真机刷写/重启/分区写入必须另行获得明确授权；真机操作前给出恢复路径与风险。
- 未验证项必须显式标注，禁止声称未在真机验证的功能已通过。

## Week 1：构建链与 SoC 基础设施

| 天 | 工作项 | 验收/门禁 |
|---|---|---|
| D1 | 建立 `devices/cezanne/{device,kernel.config}`、`arch/arm64/configs/mt6885.config`；确定 Nix/LLVM=1 交叉工具链与 `dt-schema` | `devices/config cezanne OBJDIR` 通过；`Image modules dtbs` 可构建；基线设备（pissarro）构建链路确认 |
| D2 | 最小 `mt6885.dtsi` + `mt6885-xiaomi-cezanne.dts` + `mediatek.yaml`/vendor prefixes + dts Makefile；`/chosen` 与 `fdt-handoff`（stock-compatible/model/bootargs） | `devices/check cezanne OBJDIR BASE`（含 dt-schema）通过；`devices/handoff/test` 三组断言通过 |
| D3–D4 | 参考 MT6877 移植 MT6885 clock（topckgen/apmixedsys/infracfg/peripheral gates）与 pinctrl（`pinctrl-mt6885`）数据/驱动/bindings；先只做 P0 必需控制器 | 单个驱动提交构建无新警告；`W=1` 检查该目录；`devices/check` 回归通过 |
| D5 | CPU 拓扑、GICv3、arch timer、PSCI、GCE/mailbox 基础节点；`mt6885.dtsi` 绑定覆盖 | `make dtbs_check`/dt-schema 无新增 finding；checkpatch 通过 |

## Week 2：P0 外设、显示路线与 Gate 1

| 天 | 工作项 | 验收/门禁 |
|---|---|---|
| D6 | pmdomain/scpsys 最小电源域表（GPU/MFG、DISP 等 P0 域）与 LVTS thermal（传感器/热区最小可用） | dt-schema、build、checkpatch 通过；提交按 SoC 主题拆分 |
| D7 | 显示路线决策：评估 Perpetua `mediatek-dpu` vs cezanne 参考经典 `mediatek-drm` cmd-mode，记录决策与风险；USB/TCPC/充电 P0 驱动仅做仓库已有可复用部分（MT6360 TCPC/charger、MTU3/T-PHY、MT6359 gauge）核对 | 决策文档/提交说明；确认哪些驱动可直接复用、哪些需移植 |
| D8 | 触摸 GT9896、Panfrost Mali-G77（复用 Valhall JM，补 compatible/binding）、UFS 控制器的最小 DT/绑定与配置 | 每个组件单独提交；构建/检查通过；不引入 vendor 栈 |
| D9 | 汇总功能矩阵（works/partly/not）、Step 0 `record.md`（恢复路径、分区备份、stock FDT、参考内核 pin），整理 PR 描述草稿；审核未 push 提交 | `devices/check`、`handoff/test`、checkpatch 全过；未 push 历史按 Denial 规范重写 |
| D10 | 缓冲/修复 Gate 1 残留；若获明确授权，按恢复方案进行首次原样 boot 验证（不预修，只记录现象） | Gate 1 全过；未获授权则停在离线验证并列出真机验证清单 |

## 明确不在本阶段范围

- P1：AFE 音频 + MT6359/CS35L41、mtk_ccci modem、NFC/IR、外设收尾。
- P2：Camera（ISP6S/seninf）、指纹/TEE、SCP、APU/vdec/venc、popup/LED。
- MT6635 Wi-Fi/BT（CONNAC2）无 in-tree 驱动，按规范为独立立项，不在 P0 内偷偷引入 vendor 栈。

## 关键风险

1. 显示架构差异（经典 cmd-mode mediatek-drm vs Perpetua DPU）是最大单项；D7 必须给出明确选择。
2. 参考补丁基于 Linux 7.3.1，需要按 7.4 API 重写，不能直接套用补丁。
3. `mt6885` 的 clock/pinctrl/pmdomain/LVTS/SVS 数据表体量大，D3–D6 仅覆盖 P0 必需部分，其余后置。
4. 无板载 UART，bring-up 依赖 framebuffer console/ramlog/pstore；真机测试前确认恢复路径与电池电量。
