#!/bin/sh
#
# 在路由器上把超频版 preloader.bin 写进 BL2 分区
#
#   sh /tmp/flash-bl2.sh /tmp/preloader.bin             # 正常刷写
#   sh /tmp/flash-bl2.sh /tmp/preloader.bin --dry-run   # 只检查，不写
#   sh /tmp/flash-bl2.sh /tmp/preloader.bin --force     # 文件里没有超频标记也照刷
#
# 做的事：校验机型 → 定位 BL2 分区 → 备份原 BL2 到 /root → 加载 mtd-rw 解锁 →
#         mtd write → mtd verify（失败自动写回备份）→ 提示重启。
#
# 注意：
#   * BL2 刷坏 = 不开机，只能用 mtk_uartboot + USB-TTL 救砖，刷之前先确认自己有救砖手段；
#   * RAX3000M 必须按内存类型选对 nand-ddr3 / nand-ddr4 的 preloader，选错必砖；
#   * sysupgrade 不会更新 BL2，这个脚本只刷 BL2，不动固件和配置。
#
set -e

IMG=""
FORCE=0
DRY=0

die() { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }

for arg in "$@"; do
	case "$arg" in
		--force)   FORCE=1 ;;
		--dry-run) DRY=1 ;;
		-*)        die "未知参数: $arg" ;;
		*)         [ -z "$IMG" ] && IMG="$arg" || die "多余的参数: $arg" ;;
	esac
done

[ -n "$IMG" ] || die "用法: sh $0 <preloader.bin> [--dry-run] [--force]"
[ -f "$IMG" ] || die "找不到文件: $IMG"

# ---- 机型白名单 ----------------------------------------------------------
BOARD="$(cat /tmp/sysinfo/board_name 2>/dev/null || true)"
case "$BOARD" in
	cmcc,rax3000m|qihoo,360t7|qihoo,360t7-ubi|cetron,ct3003|cetron,ct3003-ubootmod)
		info "机型: $BOARD" ;;
	"")
		die "读不到 /tmp/sysinfo/board_name，无法确认机型" ;;
	*)
		die "未支持的机型: $BOARD（本脚本只针对 RAX3000M / 360T7 / CT3003）" ;;
esac

# ---- 定位 BL2 分区（不同机型大小写不同：bl2 / BL2）----------------------
MTD=""
for d in /sys/class/mtd/mtd*; do
	[ -e "$d/name" ] || continue
	name="$(cat "$d/name")"
	lower="$(echo "$name" | tr 'A-Z' 'a-z')"
	if [ "$lower" = "bl2" ]; then
		MTD="/dev/$(basename "$d")"
	fi
done
[ -n "$MTD" ] || die "找不到名为 bl2/BL2 的 MTD 分区"

SYS="/sys/class/mtd/$(basename "$MTD")"
PART_SIZE="$(cat "$SYS/size")"
IMG_SIZE="$(wc -c < "$IMG" | tr -d ' ')"

info "BL2 分区: $MTD（$(basename "$SYS")，$PART_SIZE 字节）"
info "待刷镜像: $IMG（$IMG_SIZE 字节）"
[ "$IMG_SIZE" -gt 65536 ] || die "镜像太小（$IMG_SIZE 字节），不像 preloader.bin"
[ "$IMG_SIZE" -le "$PART_SIZE" ] || die "镜像比 BL2 分区还大，肯定不是这个机型的 BL2"

# ---- 超频标记检查 --------------------------------------------------------
if grep -aq "MT7981 CPU overclock" "$IMG"; then
	info "镜像里带 MT7981 超频标记"
elif [ "$FORCE" = "1" ]; then
	info "镜像里没有超频标记，--force 继续"
else
	echo "WARNING: 这个文件里没有 'MT7981 CPU overclock' 标记，可能是原厂 1.3GHz 的 BL2。"
	printf "仍然继续？输入 yes 确认: "
	read -r ans
	[ "$ans" = "yes" ] || die "已取消"
fi

if [ "$DRY" = "1" ]; then
	info "--dry-run：检查全部通过，未写入任何内容"
	exit 0
fi

# ---- 备份原 BL2 ----------------------------------------------------------
BAK="/root/bl2-backup-$(echo "$BOARD" | tr ',/' '__')-$(date +%Y%m%d-%H%M%S).bin"
info "备份当前 BL2 -> $BAK"
dd if="$MTD" of="$BAK" bs=64k 2>/dev/null
[ "$(wc -c < "$BAK" | tr -d ' ')" -eq "$PART_SIZE" ] || die "备份大小不对，停止"
sync
info "备份完成（刷坏时用同一个脚本刷回这个文件即可）"

# ---- 解锁 + 写入 + 校验 --------------------------------------------------
if ! lsmod 2>/dev/null | grep -q '^mtd_rw'; then
	insmod mtd-rw i_want_a_brick=1 2>/dev/null || modprobe mtd-rw i_want_a_brick=1 \
		|| die "加载 mtd-rw 失败（固件里没有 kmod-mtd-rw？）"
fi

info "写入中，期间不要断电……"
mtd write "$IMG" "$MTD"
sync

if mtd verify "$IMG" "$MTD"; then
	info "校验通过"
else
	echo "ERROR: 校验失败，正在写回备份 $BAK" >&2
	mtd write "$BAK" "$MTD" || echo "!!! 写回备份也失败了，不要重启，准备 UART 救砖 !!!" >&2
	sync
	die "校验失败，已尝试恢复原 BL2；请勿断电，先用 UART 确认能引导"
fi

cat <<EOF

完成。现在可以重启：
    reboot

重启后如果起不来（串口无输出 / 反复重启），用 USB-TTL + mtk_uartboot 救砖，
或者进 U-Boot 恢复模式刷回：
    $BAK

验证是否生效（有串口看 BL2 日志最直接）：
    开机会打印: MT7981 CPU overclock: <你设置的频率> MHz (ARMPLL_CON1=0x...)
                CPU: MT7981 (<频率>MHz)
    没有串口就看 BogoMIPS，应比刷之前高 20%~30%（1.3G→1.6G 约 +23%）：
    grep BogoMIPS /proc/cpuinfo
EOF
