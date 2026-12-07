# rtl9617c-openwrt-CI

Realtek RTL9617C 机型云编译仓库。本仓库只保存编译配置、补丁与 GitHub Actions 工作流；**编译时从云端拉取上游源码**，上游 OpenWrt 源码树结构保持不变。

- 上游源码：<https://github.com/lyq1996/rtl9617c-openwrt>
- 上游默认分支：`refactor`
- 目标平台：`rtl9617c / generic`，内核 `6.18`

## 支持机型

| 云编译选项 | Profile | 型号 | DTS |
| --- | --- | --- | --- |
| `tyfza1` | `tianyi_tyfza1_2p5g` | 天翼 TYFZA1 2.5G | `rtl9617c-tianyi-tyfza1-2p5g.dts` |
| `pt1500-h10` | `youhua_pt1500_h10_2p5g` | 优华 PT1500-H10 2.5G | `rtl9617c-pt1500-h10-2p5g.dts` |
| `pt1500-h01` | `youhua_pt1500_h01_2p5g` | 优华 PT1500-H01 2.5G | `rtl9617c-pt1500-h01-2p5g.dts` |
| `pt1570-h10-cu` | `youhua_pt1570_h10_cu_2p5g` | 优华 PT1570-H10-CU 2.5G | `rtl9617c-pt1570-h10-cu.dts` |
| `pt1570-r10` | `youhua_pt1570_r10_4ge` | 优华 PT1570-R10 4GE | `rtl9617c-pt1570-r10-4ge.dts` |

## 仓库结构

```
.github/workflows/build.yml   # 云编译工作流（手动 / 定时 / 配置变更触发）
configs/common.seed           # 所有机型通用配置
configs/devices/*.seed        # 每个机型的 Target Profile 配置
patches/                      # 额外补丁，路径与上游源码树一致
scripts/build.sh              # 拉取上游 + 生成 .config + 编译
```

## 云端编译

1. 打开仓库的 **Actions** → **Build RTL9617C Firmware** → **Run workflow**。
2. 选择机型（`all` 表示全部）、上游分支/标签、是否发布 Release。
3. 每个机型独立并行编译，完成后固件会出现在本次运行的 Artifacts 中，文件名形如
   `TYFZA1-2.5G_20261207_openwrt-rtl9617c-generic-tianyi_tyfza1_2p5g-sysupgrade.itb`。
4. 勾选发布 Release 或定时运行时，固件会上传为 Release 附件。

定时运行：每周日 18:00 UTC（北京时间周一 02:00）自动编译全部机型并发布 Release。

## 本地编译

需要 Linux / WSL（区分大小写的文件系统）及 OpenWrt 编译依赖，然后：

```bash
bash scripts/build.sh tianyi_tyfza1_2p5g refactor
```

产物位于 `openwrt/bin/targets/rtl9617c/generic/`。

## 修改配置

- 增加软件包：编辑 `configs/common.seed`，或编辑对应机型的 `configs/devices/*.seed`。
- 新增机型：在上游 `target/linux/rtl9617c/image/Makefile` 确认 Profile 名，新建同名 `.seed` 文件，并在 `build.yml` 的矩阵中加入一项。
- 补丁：按上游相对路径放到 `patches/`，例如 `patches/target/linux/rtl9617c/patches-6.18/`。
