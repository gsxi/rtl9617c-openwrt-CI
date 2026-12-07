# rtl9617c-openwrt-CI

Realtek RTL9617C 机型云编译仓库。本仓库只保存编译配置、补丁与 GitHub Actions 工作流；**编译时从云端拉取上游源码**，上游 OpenWrt 源码树结构保持不变。

- 可选上游源码（Run workflow 时选择）：
  - `lyq1996/rtl9617c-openwrt`，默认分支 `refactor`（OpenWrt）
  - `crysister/rtl9617c-immortalwrt`，默认分支 `master`（ImmortalWrt）
- 目标平台：`rtl9617c / generic`，内核 `6.18`
- 编译流程参考：<https://github.com/qwe-qaq/Actions-OpenWrt-AN758X/tree/main/.github/workflows>

## 支持机型

| 云编译选项 | Profile | 型号 | DTS |
| --- | --- | --- | --- |
| `tyfza1` | `tianyi_tyfza1_2p5g` | 天翼 TYFZA1 2.5G | `rtl9617c-tianyi-tyfza1-2p5g.dts` |
| `pt1500-h10` | `youhua_pt1500_h10_2p5g` | 优华 PT1500-H10 2.5G | `rtl9617c-pt1500-h10-2p5g.dts` |
| `pt1500-h01` | `youhua_pt1500_h01_2p5g` | 优华 PT1500-H01 2.5G | `rtl9617c-pt1500-h01-2p5g.dts` |
| `pt1570-h10-cu` | `youhua_pt1570_h10_cu_2p5g` | 优华 PT1570-H10-CU 2.5G | `rtl9617c-pt1570-h10-cu.dts` |
| `pt1570-r10` | `youhua_pt1570_r10_4ge` | 优华 PT1570-R10 4GE | `rtl9617c-pt1570-r10-4ge.dts` |
| `tyfza1-4ge` ※ | `tianyi_tyfza1_4ge` | 天翼 TYFZA1 4GE | `rtl9617c-tianyi-tyfza1-4ge.dts` |
| `tyfza1-2p5g-asic` ※ | `tianyi_tyfza1_2p5g_asic` | 天翼 TYFZA1 2.5G ASIC | `rtl9617c-tianyi-tyfza1-2p5g-asic.dts` |
| `tyfza1-4ge-asic` ※ | `tianyi_tyfza1_4ge_asic` | 天翼 TYFZA1 4GE ASIC | `rtl9617c-tianyi-tyfza1-4ge-asic.dts` |

※ 仅 `crysister/rtl9617c-immortalwrt` 源码提供；选错源码会直接报错提示。

## 仓库结构

```
.github/workflows/build.yml   # 云编译工作流
configs/common.config         # 通用配置
configs/<profile>.config      # 每个机型的 Target Profile 配置
patches/                      # 额外补丁，路径与上游源码树一致
scripts/build.sh              # 本地一键编译
scripts/prepare-config.sh     # 生成 .config + 应用补丁 + defconfig
scripts/defconfig.sh          # defconfig 后校验目标/机型
```

## 编译流程

参考库的做法，工作流按以下顺序执行：

1. `ubuntu-24.04`，清理runner预装大件，建 8G swap，安装编译依赖。
2. 源码克隆到 `/workdir/openwrt`（`--single-branch --depth=1`），工作区做软链。
3. 先按所选源码解析仓库地址与默认分支（`auto` 时 OpenWrt→`refactor`，ImmortalWrt→`master`）。缓存键 = `rtl9617c-<源码>-<分支>-<上游提交>`，两套源码互不串缓存；只缓存 `.ccache`、`staging_dir/host*`、`staging_dir/tool*`，**不缓存 target 产物**；`dl/` 单独按“年+周”缓存。
4. `feeds update/install` → 写入机型 `.config` → 只保留一个 Profile → **只执行一次 `make defconfig`** 并校验。
5. 缓存未命中时先 `make tools/download toolchain/download` 并校验工具链源码，再编 `tools/install`、`toolchain/install`，随后**立即存一次 early 缓存**（超时也不丢工具链）。
6. `make download` 下载包；随后按可用内存计算线程数编译，日志全程 `tee` 到 `build-logs/`；失败时从 `ERROR: xxx failed to build` 定位子目录单独 `V=s` 重跑，日志上传为 artifact。
7. 固件按上海时间打时间戳命名，重新生成 `sha256sums`，上传 Artifact；固定 tag `rtl9617c-<profile>-<分支>` 滚动发布 Release（附校验和与构建信息）。
8. 编译成功后清理 7 天前的旧 workflow run。

> 上游 rtl9617c 仍使用旧式 `CONFIG_TARGET_rtl9617c_generic_DEVICE_<profile>=y` 符号，因此没有照搬参考库新式 `CONFIG_TARGET_MULTI_PROFILE` / `CONFIG_TARGET_DEVICE_*` 写法。

## 云端编译

1. Actions → **Build RTL9617C Firmware** → **Run workflow**。
2. 先选**上游源码**，再选机型（`all` 全部）、上游分支（`auto` 自动）、构建范围（`toolchain-only` 仅预热缓存）、是否忽略缓存、是否发布 Release。
3. 每个机型独立并行编译。固件名为
   `openwrt-rtl9617c-generic-tianyi_tyfza1_2p5g-sysupgrade-2026-12-07_103000(Shanghai).itb`。
4. 定时：每周日 18:00 UTC（北京时间周一 02:00）编译全部机型并滚动发布 Release。

## 本地编译

Linux / WSL（区分大小写的文件系统）并安装 OpenWrt 编译依赖后：

```bash
# OpenWrt 源码
bash scripts/build.sh tianyi_tyfza1_2p5g refactor
# ImmortalWrt 源码（用 UPSTREAM_URL 指定）
UPSTREAM_URL=https://github.com/crysister/rtl9617c-immortalwrt.git \
  bash scripts/build.sh tianyi_tyfza1_4ge master
```

产物位于 `openwrt/bin/targets/rtl9617c/generic/`。

## 修改配置

- 增加软件包：编辑 `configs/common.config` 或对应机型的 `configs/<profile>.config`。
- 新增机型：在上游 `target/linux/rtl9617c/image/Makefile` 确认 Profile 名，新建同名 `.config`，并在 `build.yml` 矩阵中加入一项。
- 补丁：按上游相对路径放到 `patches/`，例如 `patches/target/linux/rtl9617c/patches-6.18/`。
