#!/bin/bash
# ================================================================
# diy-part2.sh —— 默认值定制
#   1) 时区 CST-8 / Asia/Shanghai（含升级保留配置的 uci-defaults）
#   2) 5G WiFi：CN / auto / HE160（不支持 160MHz 时回落）
#   3) 固件版本追加作者与构建时间
#   4) LuCI 默认语言 zh_cn（翻译包只注册语言选项，不会自动切换）
#   5) PT1570 R10/H10-CU 的 WiFi 面板灯 trigger 兜底（2c 段）
#   6) PT1570-H10-CU 物理按钮固化：无线按钮切 WiFi，指示灯按钮短按切灯（2d 段）
#
# 运行目录：上游源码根目录；时机：.config 已写入、make defconfig 之前。
# 写入 .config 的 CONFIG_PACKAGE_* 会由随后的 defconfig 展开。
# ================================================================

set -euo pipefail

WIFI_5G_COUNTRY="${WIFI_5G_COUNTRY:-CN}"
WIFI_5G_CHANNEL="${WIFI_5G_CHANNEL:-auto}"
WIFI_5G_HTMODE="${WIFI_5G_HTMODE:-HE160}"
WIFI_5G_FALLBACK="${WIFI_5G_FALLBACK:-HE80}"
FW_AUTHOR="${FW_AUTHOR:-lu-1991}"
FW_BUILD_TIME="${FW_BUILD_TIME:-}"
FW_DESC_SUFFIX="${FW_DESC_SUFFIX:-}"

echo "=========================================="
echo "默认值定制 (diy-part2.sh)"
echo "5G: country=$WIFI_5G_COUNTRY channel=$WIFI_5G_CHANNEL htmode=$WIFI_5G_HTMODE fallback=$WIFI_5G_FALLBACK"
echo "作者: $FW_AUTHOR"
echo "=========================================="

# 1. 首次开机生成的 /etc/config/system
CFG="package/base-files/files/bin/config_generate"
if [ -f "$CFG" ]; then
  sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
  sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
  echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
else
  echo "::warning::未找到 $CFG，跳过"
fi

mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-timezone-cn <<'EOF'
#!/bin/sh
uci -q batch <<'UCI'
set system.@system[0].zonename='Asia/Shanghai'
set system.@system[0].timezone='CST-8'
commit system
UCI
exit 0
EOF
chmod +x files/etc/uci-defaults/99-timezone-cn
echo "✅ uci-defaults 时区脚本已写入"

# 1b. LuCI 默认语言：翻译包安装后只在语言下拉框注册 zh_cn，不会自动切换。
#     仅在未设置或 auto 时写入 zh_cn，不覆盖用户已手动选好的语言。
cat > files/etc/uci-defaults/98-luci-lang-cn <<'EOF'
#!/bin/sh
lang="$(uci -q get luci.main.lang)"
case "$lang" in
  ''|auto)
    uci -q set luci.main.lang='zh_cn'
    uci -q commit luci
    ;;
esac
exit 0
EOF
chmod +x files/etc/uci-defaults/98-luci-lang-cn
echo "✅ uci-defaults LuCI 默认语言 -> zh_cn"

# 1c. Argon 主题：argon 自带的 30_luci-theme-argon 只在首次安装时设默认主题，
#     保留配置升级（PKG_UPGRADE=1）会跳过。这里兜底：仅当未注册 argon 主题时设置，
#     不覆盖用户手动选过的主题。
cat > files/etc/uci-defaults/97-luci-theme-argon <<'EOF'
#!/bin/sh
uci -q get luci.themes.Argon >/dev/null 2>&1 && exit 0
uci -q get luci.main.mediaurlbase 2>/dev/null | grep -q '/luci-static/' && exit 0
uci -q batch <<'UCI'
set luci.themes.Argon=/luci-static/argon
set luci.main.mediaurlbase=/luci-static/argon
commit luci
UCI
exit 0
EOF
chmod +x files/etc/uci-defaults/97-luci-theme-argon
echo "✅ uci-defaults Argon 默认主题兜底"

# 时区数据库与无线工具（供 LuCI 与运行期能力检测使用）
if [ -f .config ]; then
  for pkg in zoneinfo-asia iw; do
    sed -i "/^CONFIG_PACKAGE_${pkg}=/d; /^# CONFIG_PACKAGE_${pkg} is not set/d" .config
    echo "CONFIG_PACKAGE_${pkg}=y" >> .config
    echo "✅ $pkg 已加入 .config"
  done
fi

# 2a. 编译期：把无线 detect 脚本的 5G 默认信道改为 auto（best effort）
DETECT_SCRIPT=""
for cand in \
  "package/kernel/mac80211/files/lib/wifi/mac80211.sh" \
  "package/kernel/mac80211/files/lib/wifi/mac80211.uc" \
  "package/network/services/hostapd/files/lib/wifi/mac80211.sh"; do
  [ -f "$cand" ] && { DETECT_SCRIPT="$cand"; break; }
done
if [ -n "$DETECT_SCRIPT" ]; then
  sed -i "s/option channel '36'/option channel 'auto'/g; s/option channel='36'/option channel='auto'/g" "$DETECT_SCRIPT"
  echo "✅ detect 脚本 5G 默认信道 -> auto ($DETECT_SCRIPT)"
else
  echo "::warning::未找到无线 detect 脚本，由 uci-defaults 兜底"
fi

# 2b. 运行期：首启强制刷 5G 国家码/信道/频宽，保留配置升级也生效
cat > files/etc/uci-defaults/96-wifi-5g-cn <<UCEOF
#!/bin/sh
COUNTRY='$WIFI_5G_COUNTRY'
CHANNEL='$WIFI_5G_CHANNEL'
HTMODE='$WIFI_5G_HTMODE'
FALLBACK='$WIFI_5G_FALLBACK'

log() { logger -t wifi-5g "\$@"; }

[ -f /etc/config/wireless ] || { command -v wifi >/dev/null 2>&1 && wifi config >/dev/null 2>&1; }
[ -f /etc/config/wireless ] || { log "未找到 /etc/config/wireless，跳过"; exit 0; }

support_160() {
  local phy="\$1"
  [ -z "\$phy" ] && return 1
  command -v iw >/dev/null 2>&1 || return 1
  iw phy "\$phy" info 2>/dev/null | grep -qE '160 MHz|80\+80 MHz' || return 1
  return 0
}

changed=0
for dev in \$(uci -q show wireless 2>/dev/null | grep -F '=wifi-device' | cut -d. -f2 | cut -d= -f1); do
  band=\$(uci -q get wireless.\$dev.band 2>/dev/null)
  hwmode=\$(uci -q get wireless.\$dev.hwmode 2>/dev/null)
  if [ "\$band" != "5g" ]; then
    [ -z "\$band" ] && [ "\$hwmode" = "11a" ] || continue
  fi

  ht="\$HTMODE"
  phy=\$(uci -q get wireless.\$dev.phy 2>/dev/null)
  if [ -n "\$phy" ] && ! support_160 "\$phy"; then
    ht="\$FALLBACK"
    log "\$dev：不支持 160MHz，回落为 \$ht"
  fi

  uci -q set wireless.\$dev.country="\$COUNTRY"
  uci -q set wireless.\$dev.country_ie='1'
  uci -q set wireless.\$dev.channel="\$CHANNEL"
  uci -q set wireless.\$dev.htmode="\$ht"
  log "\$dev：country=\$COUNTRY channel=\$CHANNEL htmode=\$ht"
  changed=1
done

if [ "\$changed" = "1" ]; then
  uci -q commit wireless
  command -v wifi >/dev/null 2>&1 && wifi reload >/dev/null 2>&1 || true
fi
exit 0
UCEOF
chmod +x files/etc/uci-defaults/96-wifi-5g-cn
echo "✅ uci-defaults 5G WiFi 脚本已写入"

if grep -qE '^CONFIG_PACKAGE_(wpad-basic|hostapd-basic)=y' .config 2>/dev/null; then
  echo "::warning::检测到精简版 wpad/hostapd-basic，160MHz 可能不支持"
fi

# 2c. PT1570 WiFi 面板灯 trigger 兜底（仅 R10 / H10-CU）。
#     DTS 的 leds 子节点已由 prepare-config.sh 补入，内核注册灯时按
#     default-trigger 绑定。这里只兜底：若 sysfs 节点已注册但 trigger 仍是
#     none（保留配置升级、或 LED 服务在 rtw89 probe 前 reload），直接写 sysfs
#     补绑。不写 uci、不 reload led，避免覆盖用户个性化 LED 配置。
case "${PROFILE:-}" in
  youhua_pt1570_r10_4ge|youhua_pt1570_h10_cu_2p5g)
    mkdir -p files/etc/init.d
    cat > files/etc/init.d/pt1570-wifi-leds <<'WLEOF'
#!/bin/sh /etc/rc.common
# SPDX-License-Identifier: GPL-2.0-only
# PT1570-R10 / PT1570-H10-CU WiFi 面板灯 trigger 兜底绑定。
# 实测映射（iw dev）：phy0 = 2.4G (Youku)，phy1 = 5G (Youku_5G)。

START=96
USE_PROCD=1

EXTRA_COMMANDS="apply"
EXTRA_HELP="	apply	Bind WiFi LEDs to radio triggers (waits for rtw89 probe)"

start_service() {
	procd_open_instance
	procd_set_param command "$0" apply
	procd_set_param oneshot
	procd_set_param stdout 1
	procd_set_param stderr 1
	procd_close_instance
}

apply() {
	local i=0 d cur name trg
	local bn=""

	[ -x /usr/bin/board_name ] && bn=$(board_name 2>/dev/null)
	[ -z "$bn" ] && bn=$(tr '\0' ' ' < /proc/device-tree/compatible 2>/dev/null)
	case "$bn" in
		*youhua,pt1570-r10*|*youhua,pt1570-h10-cu*) : ;;
		*) exit 0 ;;
	esac

	# 等 rtw89 AP LED 注册（PCIe probe + AP firmware 加载，boot 后数秒）
	while [ "$i" -lt 45 ]; do
		[ -f /sys/class/leds/LED_WLAN_5G/trigger ] && \
		[ -f /sys/class/leds/LED_WLAN_2G/trigger ] && break
		i=$((i + 1))
		sleep 1
	done

	for pair in "LED_WLAN_5G phy1radio" "LED_WLAN_2G phy0radio"; do
		set -- $pair
		name="$1"; trg="$2"
		d="/sys/class/leds/$name/trigger"
		[ -f "$d" ] || { logger -t pt1570-wifi-leds "$name sysfs not found; skip"; continue; }
		cur=$(cat "$d" 2>/dev/null)
		case "$cur" in
			*"[$trg]"*) continue ;;
		esac
		if echo "$trg" > "$d" 2>/dev/null; then
			logger -t pt1570-wifi-leds "bound $name -> $trg"
		else
			logger -t pt1570-wifi-leds "failed to bind $name -> $trg (trigger unavailable?)"
		fi
	done
	exit 0
}
WLEOF
    chmod +x files/etc/init.d/pt1570-wifi-leds
    echo "✅ pt1570-wifi-leds trigger 兜底脚本已注入 ($PROFILE)"
    ;;
esac

# 2d. PT1570-H10-CU 物理按钮固化（无线 / 指示灯）。
#     硬件映射：gpio3:3 KEY_WLAN -> BUTTON=wlan；gpio3:7 KEY_WPS_BUTTON -> BUTTON=wps。
#     固件 rc.button 缺 wlan 脚本，事件被丢弃；wps 又只做 WPS、不切面板灯。
#     这里把现场已验证的脚本写进 files/ 覆盖层，重刷即固化，无需再接 TTL 现场改。
#     仅对 H10-CU 生效；R10 按钮映射未经实测，不改动。
case "${PROFILE:-}" in
  youhua_pt1570_h10_cu_2p5g)
    mkdir -p files/etc/rc.button

    # 无线按钮：驱动发的事件名是 wlan（不是 wifi / rfkill），转给固件原版 rfkill。
    # 指向 /etc/rc.button/rfkill（固件自带），不依赖调试期临时备份的 rfkill.orig。
    cat > files/etc/rc.button/wlan <<'WLANEOF'
#!/bin/sh
# KEY_WLAN -> driver emits BUTTON=wlan -> forward to stock rfkill toggle
exec /etc/rc.button/rfkill "$@"
WLANEOF
    chmod +x files/etc/rc.button/wlan

    # 指示灯按钮：保留原版 wps 为 wps.bak，便于现场回滚。
    cat > files/etc/rc.button/wps.bak <<'WPSBAKEOF'
#!/bin/sh
[ "$ACTION" = "pressed" ] && exit 5
for script in /etc/rc.wps/*; do
	[ -x "$script" ] || continue
	"$script" && break
done
WPSBAKEOF
    chmod +x files/etc/rc.button/wps.bak

    # 短按(<3s)切面板灯；长按(>=3s)仍走固件 WPS 流程。
    cat > files/etc/rc.button/wps <<'WPSEOF'
#!/bin/sh
# gpio3:7 button: short press (<3s) toggles panel LEDs, long press (>=3s) keeps WPS
[ "$ACTION" = "pressed" ] && exit 5
if [ "${SEEN:-0}" -lt 3 ]; then
    exec /etc/rc.button/lights_toggle "$@"
fi
for script in /etc/rc.wps/*; do
	[ -x "$script" ] || continue
	"$script" && break
done
WPSEOF
    chmod +x files/etc/rc.button/wps

    echo "✅ PT1570-H10-CU 按钮修复已固化 (wlan->rfkill, wps 短按切灯/长按 WPS)"
    ;;
esac

# 3. 固件版本信息：作者 + 构建时间
[ -z "$FW_BUILD_TIME" ] && FW_BUILD_TIME="$(TZ="${TZ:-Asia/Shanghai}" date '+%Y-%m-%d %H:%M')"
VER_CODE="$(sed -n 's/^CONFIG_VERSION_CODE="\(.*\)"$/\1/p' .config 2>/dev/null || true)"
if [ -n "$VER_CODE" ]; then
  DESC_BODY='%D %V %C'
else
  DESC_BODY='%D %V'
fi
[ -z "$FW_DESC_SUFFIX" ] && FW_DESC_SUFFIX="· ${FW_AUTHOR} · ${FW_BUILD_TIME}"

FW_DESC_LINE="DISTRIB_DESCRIPTION='${DESC_BODY} ${FW_DESC_SUFFIX}'"
OSREL_LINE="OPENWRT_RELEASE=\"${DESC_BODY} ${FW_DESC_SUFFIX}\""
export FW_DESC_LINE OSREL_LINE

RELEASE_TPL="package/base-files/files/etc/openwrt_release"
OSREL_TPL="package/base-files/files/usr/lib/os-release"
# 用环境变量传文本：作者名带 / | # & 也不会破坏语法（sed 会炸）。
# 优先 perl（GitHub runner 自带），本地无 perl 时用 python3 兜底。
replace_line() {
  local file="$1" pattern="$2" value="$3"
  if command -v perl >/dev/null 2>&1; then
    REPLACE_FILE="$file" REPLACE_PATTERN="$pattern" REPLACE_VALUE="$value" \
      perl -i -pe 's/$ENV{REPLACE_PATTERN}/$ENV{REPLACE_VALUE}/' "$file"
  else
    REPLACE_FILE="$file" REPLACE_PATTERN="$pattern" REPLACE_VALUE="$value" \
      python3 -c 'import os,re
p=os.environ["REPLACE_FILE"]
s=open(p,encoding="utf-8").read()
s=re.sub(os.environ["REPLACE_PATTERN"],lambda m:os.environ["REPLACE_VALUE"],s,flags=re.M)
open(p,"w",encoding="utf-8").write(s)'
  fi
}

if [ -f "$RELEASE_TPL" ]; then
  replace_line "$RELEASE_TPL" '^DISTRIB_DESCRIPTION=.*' "$FW_DESC_LINE"
  echo "✅ 固件版本 -> $FW_DESC_LINE"
else
  echo "::warning::未找到 $RELEASE_TPL，固件版本不带构建信息"
fi
if [ -f "$OSREL_TPL" ]; then
  replace_line "$OSREL_TPL" '^OPENWRT_RELEASE=.*' "$OSREL_LINE"
  echo "✅ os-release 已同步"
fi

echo "🎉 diy-part2.sh 完成 (author=$FW_AUTHOR)"
