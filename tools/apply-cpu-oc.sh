#!/bin/bash
#
# 给 arm-trusted-firmware-mediatek（BL2 / preloader）打 CPU 超频补丁
#
# 用法：CPU_OC_MHZ=1600 tools/apply-cpu-oc.sh <openwrt 源码根目录>
#       CPU_OC_MHZ=0    tools/apply-cpu-oc.sh <openwrt 源码根目录>   # 关闭超频
#
# 原理：MT7981 的 CPU 频率由 BL2（ATF）里的 mtk_pll_init() 设置 ARMPLL 决定，
#       内核起来之后没有任何 cpufreq 会再去改它（DTS 里没有 OPP 表），
#       所以想超频只能改 BL2。论坛里发的是改好的 preloader 二进制，
#       这里改成在编译期给 ATF 源码打补丁，产物就是超频版 preloader.bin。
#
# 频率计算（MT7981 ARMPLL，输入 40 MHz 晶振，25 位小数分频）：
#   Fout = PCW * 40MHz / 2^25 / postdiv
#   PCW  = Fout * postdiv * 2^25 / 40MHz
#   1.3GHz（原厂）：PCW = 65 * 2^25 = 0x82000000，postdiv = 2
#   1.5GHz        ：PCW = 75 * 2^25 = 0x4B000000，postdiv = 1
#   1.6GHz（默认） ：PCW = 80 * 2^25 = 0x50000000，postdiv = 1
#   1.65GHz       ：PCW = 41.25 * 2^25 = 0x52800000，postdiv = 1（小数分频）
#   1.7GHz        ：PCW = 85 * 2^25 = 0x55000000，postdiv = 1
#
set -e

ROOT="${1:-}"
[ -n "$ROOT" ] || { echo "用法: CPU_OC_MHZ=1600 $0 <openwrt 源码根目录>" >&2; exit 2; }

PKG="$ROOT/package/boot/arm-trusted-firmware-mediatek"
PATCH_DIR="$PKG/patches"
TARGET_PATCH="$PATCH_DIR/0099-mt7981-cpu-overclock.patch"
TEMPLATE="$(cd "$(dirname "$0")/.." && pwd)/patches/0099-mt7981-cpu-overclock.patch.in"

MHZ="${CPU_OC_MHZ:-}"

# 没设置：保持原厂频率
if [ -z "$MHZ" ]; then
	rm -f "$TARGET_PATCH"
	echo "CPU_OC_MHZ 未启用（空），BL2 保持原厂 1.3GHz"
	exit 0
fi

case "$MHZ" in
	*[!0-9]*)
		echo "ERROR: CPU_OC_MHZ 只能是不带单位的整数（单位 MHz），收到: $MHZ" >&2
		exit 1
		;;
esac

# 去掉前导 0，避免 C 里被当成八进制字面量（01600 会变成 896）
MHZ=$((10#$MHZ))

# 设为 0 或 1300：保持原厂频率
if [ "$MHZ" -eq 0 ] || [ "$MHZ" -eq 1300 ]; then
	rm -f "$TARGET_PATCH"
	echo "CPU_OC_MHZ=$MHZ 表示不超频，BL2 保持原厂 1.3GHz"
	exit 0
fi

# 低于 1.3G 没意义；高于 2.0G 基本不可能点亮（ARMPLL 上限 2.5GHz）
if [ "$MHZ" -lt 1300 ] || [ "$MHZ" -gt 2000 ]; then
	echo "ERROR: CPU_OC_MHZ=$MHZ 超出允许范围（1300-2000 MHz）" >&2
	exit 1
fi

[ -d "$PKG" ] || { echo "ERROR: 找不到 $PKG，OpenWrt 源码目录不对？" >&2; exit 1; }
[ -f "$TEMPLATE" ] || { echo "ERROR: 找不到补丁模板 $TEMPLATE" >&2; exit 1; }

# 补丁的上下文是针对 OpenWrt v25.12.6 里锁定的这个 ATF 版本生成的。
# 上游换版本时上下文可能仍能打上，所以只警告；真打不上会在编译时硬失败。
ATF_VER="$(sed -n 's/^PKG_SOURCE_VERSION:=//p' "$PKG/Makefile" | head -1)"
[ "$ATF_VER" = "78a0dfd927bb00ce973a1f8eb4079df0f755887a" ] || \
	echo "WARNING: ATF 版本已变为 ${ATF_VER:-未知}，超频补丁的上下文可能需要同步更新" >&2

# PCW = MHz * 2^25 / 40
PCW=$(( MHZ * 33554432 / 40 ))
PCW_HEX="$(printf '0x%08X' "$PCW")"

mkdir -p "$PATCH_DIR"
sed -e "s/@OC_MHZ@/$MHZ/" -e "s/@OC_PCW@/$PCW_HEX/" "$TEMPLATE" > "$TARGET_PATCH"

# 占位符必须全部替换掉，否则编出来的 BL2 是坏的
if grep -q '@OC_' "$TARGET_PATCH"; then
	echo "ERROR: 补丁模板里的占位符没有被替换干净" >&2
	exit 1
fi
grep -q "MT7981_ARM_OC_MHZ[[:space:]]*$MHZ" "$TARGET_PATCH" || {
	echo "ERROR: 生成的补丁里频率不是 $MHZ MHz" >&2
	exit 1
}

echo "CPU 超频补丁已生成: $TARGET_PATCH"
echo "  目标频率 : ${MHZ} MHz"
echo "  ARMPLL   : PCW=${PCW_HEX} (CON1)，postdiv=1 (CON0 0x104)"
echo "  1.3G 原厂: PCW=0x82000000，postdiv=2 (CON0 0x114)"
echo "  产物     : bin/targets/mediatek/filogic/*preloader*.bin（需单独刷入 BL2 分区）"
