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
configs/common.config         # 通用配置（含可选插件开关示例）
configs/<profile>.config      # 每个机型的 Target Profile 配置
diy-part1.sh                  # 拉取可选插件到 package/custom
diy-part2.sh                  # 时区 / 5G WiFi / 固件版本定制
files/                        # 可选：自定义覆盖层（可选则创建）
patches/                      # 额外补丁，路径与上游源码树一致
scripts/build.sh              # 本地一键编译
scripts/prepare-config.sh     # 生成 .config + 应用补丁 + 复制 files/
scripts/defconfig.sh          # 唯一一次 defconfig，并校验目标/机型
```

## 修改配置

- 增加软件包：编辑 `configs/common.config` 或对应机型的 `configs/<profile>.config`。
- 新增机型：在上游 `target/linux/rtl9617c/image/Makefile` 确认 Profile 名，新建同名 `.config`，并在 `build.yml` 矩阵中加入一项。
- 补丁：按上游相对路径放到 `patches/`，例如 `patches/target/linux/rtl9617c/patches-6.18/`。

## DIY 定制

`diy-part1.sh` / `diy-part2.sh` 已按参考库适配，去掉了 AN758X / FTTR 专用逻辑：

- `diy-part1.sh`：`plugins=common` 拉 passwall / smartdns / mosdns / taskplan / poweroffdevice；`all` 拉全部 13 个插件；也可填空格分隔的包名。拉取到 `package/custom/`，源码树已有同名包会跳过，拉取失败只告警不中断编译。
- **拉了包不等于会编译**：还要在 `configs/common.config` 里取消对应 `CONFIG_PACKAGE_xxx=y` 的注释。
- `diy-part2.sh`：默认时区 `CST-8 / Asia/Shanghai`（含升级保留配置的 uci-defaults）、5G WiFi 国家码 CN / 信道 auto / HE160（检测不支持 160MHz 时回落 HE80）、固件版本追加作者与构建时间。WiFi 参数可用环境变量 `WIFI_5G_COUNTRY` / `WIFI_5G_CHANNEL` / `WIFI_5G_HTMODE` / `WIFI_5G_FALLBACK` 覆盖。
- 需要额外开机文件可在本仓库创建 `files/`，`prepare-config.sh` 会复制到上游源码根目录。
