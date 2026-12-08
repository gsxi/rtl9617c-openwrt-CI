#!/usr/bin/env bash
# Compose .config for one profile, apply patches, then run defconfig once.
# Must be called AFTER feeds update/install.
set -euo pipefail

PROFILE="${1:?Usage: prepare-config.sh <profile>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="${BUILD_DIR:-$ROOT/openwrt}"
COMMON="$ROOT/configs/common.config"
DEVICE="$ROOT/configs/${PROFILE}.config"

[ -f "$COMMON" ] || { echo "缺少 $COMMON" >&2; exit 1; }
[ -f "$DEVICE" ] || { echo "缺少 $DEVICE" >&2; exit 1; }

cat "$COMMON" "$DEVICE" > "$SRC/.config"

# Keep exactly one device profile selected
sed -i '/^CONFIG_TARGET_rtl9617c_generic_DEVICE_.*=/d' "$SRC/.config"
echo "CONFIG_TARGET_rtl9617c_generic_DEVICE_${PROFILE}=y" >> "$SRC/.config"

# Extra patches: relative paths under patches/ mirror the upstream source tree
if [ -d "$ROOT/patches" ]; then
  while IFS= read -r -d '' patch; do
    rel="${patch#"$ROOT/patches/"}"
    mkdir -p "$SRC/$(dirname "$rel")"
    cp "$patch" "$SRC/$rel"
    echo "应用补丁文件: $rel"
  done < <(find "$ROOT/patches" -type f ! -name 'README.md' -print0)
fi

# Copy optional files/ overlay from this repo (if present)
if [ -d "$ROOT/files" ]; then
  mkdir -p "$SRC/files"
  cp -r "$ROOT/files/." "$SRC/files/"
  echo "已复制 files/ 覆盖层"
fi

# --- PT1570 WiFi 面板灯 DTS 修复（仅 R10 / H10-CU，PT1500 不涉及） ---
# 上游 130-wifi-rtw89-ap-led 补丁为 DT 驱动：rtw89_ap_led_register() 只在
# wifi 节点下有 `leds` 子节点时才注册 LED，官方 DTS 缺该节点 → 2.4G/5G 灯不亮。
# 这里给两个 wifi 节点补 leds 子节点（GPIO8 active-low, phy0=2.4G/phy1=5G）。
# 脚本幂等，上游若已自行补节点会跳过；openwrt/immortalwrt 的 DTS 路径一致。
case "$PROFILE" in
  youhua_pt1570_r10_4ge|youhua_pt1570_h10_cu_2p5g)
    case "$PROFILE" in
      youhua_pt1570_r10_4ge)     DTS_NAME="rtl9617c-pt1570-r10-4ge.dts" ;;
      youhua_pt1570_h10_cu_2p5g) DTS_NAME="rtl9617c-pt1570-h10-cu.dts" ;;
    esac
    # 不同源码的内核版本目录可能不同（6.12 / 6.18），自动探测
    DTS_REL=""
    for kdir in "$SRC"/target/linux/rtl9617c/dts "$SRC"/target/linux/rtl9617c/files-*/dts; do
      [ -f "$kdir/$DTS_NAME" ] && { DTS_REL="${kdir#$SRC/}/$DTS_NAME"; break; }
    done
    if [ -n "$DTS_REL" ] && [ -f "$ROOT/scripts/patch-wifi-led-gpios.py" ]; then
      python3 "$ROOT/scripts/patch-wifi-led-gpios.py" "$SRC" "$DTS_REL" \
        || echo "::warning::WiFi LED DTS 补丁失败，面板灯可能不亮（不影响启动）"
    else
      echo "::warning::未找到 $DTS_NAME 或补丁脚本，跳过 WiFi LED DTS 修复"
    fi
    ;;
esac

# NOTE: defconfig is NOT run here. diy-part2.sh runs after this step,
# then scripts/defconfig.sh expands .config exactly once.
