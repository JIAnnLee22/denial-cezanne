# A1.4 G77 Mesa 基线构建状态

时间：2026-12-25
状态：**已解决（Arch sysroot 离线构建成功；尚未真机图形验证）**；源码与补丁基线已锁定并验证可应用。

> 2026-12-25 更新：已用 Arch Linux ARM aarch64 rootfs 作为 sysroot 交叉构建 Mesa 26.2.6 + 补丁 0001–0018，产物安装进 rootfs 并归档；详见 `docs/a3-arch-rootfs.md`。以下为原阻塞记录，保留作历史依据。

## 锁定基线

- 来源：`src/cezanne-linux-port/software-patches/mesa/README.md`（G77 / PanVK v9 JM，补丁 0001–0018）
- Mesa 上游源码：`https://archive.mesa3d.org/mesa-26.2.6.tar.xz`
  - SHA-256：`b9436b3e1a8be76fbd4823dc884f90596ab7c6ac5e1867a305e66ffccfb31a92`
  - Nix SRI：`sha256-uUNrPhqL52+9SCPciE+QWWq3xqxeGGejBeZv/M+zGpI=`
- 补丁：`software-patches/mesa/0001-*.patch` 至 `0018-*.patch`（共 18 个）
- 应用验证：在临时解压的 `mesa-26.2.6` 源码树上按序 `patch -Np1` 全部成功（18/18 OK，无 fuzz 失败）。证据日志见 `logs/mesa-patch-test.log`。

## 环境约束与已尝试方案

需求方案第 6 节建议主机为 Arch Linux x86-64；本机为 **NixOS 27.05 x86_64**，没有 Arch/dpkg 的 `arch-meson`、ALARM `mesa` PKGBUILD 依赖的 aarch64 用户空间包与 chroot。

已尝试方案（离线交叉构建，不接触手机）：
1. **Nixpkgs cross Mesa（`build/mesa-cezanne.nix`）**：固定 Mesa 26.2.6 + 0001–0018 补丁，限制驱动为 panfrost/llvmpipe/softpipe/zink + panfrost/swrast Vulkan。依赖闭包可替换（222 个路径），但需要从源码构建 `gcc-16.2.0-aarch64-unknown-linux-gnu`（x86_64→aarch64 交叉 GCC）。该构建在 libgomp `target.c` 的 `snprintf` 上因 `-Werror=format-truncation` 失败（GCC 16 + glibc 2.44 fortify 组合；完整日志 `logs/gcc-cross-build.log`、`logs/mesa-build.log`）。因此 Mesa 派生未进入编译。
2. NixOS 26.05 / 25.11 nixpkgs 交叉路径：`nix build --dry-run` 显示需从源码构建 134–136 个跨平台依赖（无二进制缓存），同样依赖交叉 GCC，成本与风险不可接受且未完成验证。
3. 未运行 Arch Linux ARM qemu/proot 用户空间构建（本机无现成 Arch 环境；避免在未准备隔离 chroot 时引入不稳定因素）。

## 结论与后续

- A1.4 的源码/补丁基线已锁定且补丁全部可应用（可复现输入已备齐）；
- aarch64 Mesa `.pkg.tar.xz` 构建被 NixOS 主机交叉工具链问题阻塞，未产出软件包；
- 后续在 Arch Linux x86-64 主机（或 Arch ARM chroot + qemu-user）按 `software-patches/mesa/upstream` + `cezanne.sh` 规则执行 ALARM `mesa` overlay（`pkgrel=upstream.5`），或修复/替换交叉 GCC 后重试 `build/mesa-cezanne.nix`；在 A2 真机验证前不得宣称 Mesa/G77 已通过。
