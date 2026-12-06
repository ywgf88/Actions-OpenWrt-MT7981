#!/bin/bash
#
# RAX3000M / 360T7 / CT3003 定制版 diy-part2.sh
# 作用：在 feeds 安装完成之后，修改源码默认值（主题、时区、IPv4 单栈）
#       以及 CT3003 的 ubootmod/FIT 设备定义与升级路径
# 执行目录：OpenWrt 源码根目录
#
# 1. 默认主题改为 Vantage（LuCI 集合包默认依赖 bootstrap，替换成 vantage）
find feeds/luci/collections -name Makefile -exec sed -i 's/luci-theme-bootstrap/luci-theme-vantage/g' {} \;
# 2. 时区改为中国标准时间（默认 GMT0，不装 zonename 会显示 UTC）
sed -i "s/timezone='GMT0'/timezone='CST-8'/" package/base-files/files/bin/config_generate
# 3. 默认局域网地址改 192.168.6.1（config_generate 里 lan 的默认 ipad 是 192.168.1.1）
sed -i 's/192.168.1.1/192.168.6.1/g' package/base-files/files/bin/config_generate
# 4. IPv4 单栈：让首次生成配置时完全不创建 IPv6 地址段与 wan6
#    （config_generate 里所有 IPv6 初始化都用 /proc/sys/net/ipv6 做判断，屏蔽掉即可）
sed -i 's|\[ -e /proc/sys/net/ipv6 \]|[ -e /proc/sys/net/ipv6-disabled ]|g' package/base-files/files/bin/config_generate

# 5. CT3003 改成 ubootmod（FIT / .itb）布局
#    目的：用户机器已刷只认 itb 的新 uboot，产物要与 rax3000m / 360t7 一样是 sysupgrade.itb
#    做法照 ImmortalWrt 的 cetron_ct3003-ubootmod：新增 ubootmod 专用 DTS（ubi 铺满 flash、内核放 fit 卷），
#    并在 filogic.mk 里加一个独立的设备定义（原 stock 定义保持不动，互不影响）
#    注意：这里刻意不生成 factory.bin。上游 cetron_ct3003 的 factory.bin 带 cetron-header(rd30) 头，
#    是给「原厂 U-Boot + stock 布局」刷入用的；本设备的 FIT + 128M ubi("fit") 布局与之不兼容，
#    把 sysupgrade.itb 包上 cetron 头虽然能通过 OEM 的头校验，但刷进去起不来，属危险产物。
BASE="$(cd "$(dirname "$0")" && pwd)"
DTS_DIR=target/linux/mediatek/dts
MK=target/linux/mediatek/image/filogic.mk

# 这两个 dts 是仓库自带的（上游只有 stock 的 mt7981b-cetron-ct3003.dts，没有同名 .dtsi），
# 属于新增文件而不是覆盖上游，所以不依赖上游是否存在；但若上游哪天也提供了同名 dtsi，
# 下面会留快照并把差异打进日志，避免"上游改了被静默盖掉"。
CT_DTSI="$DTS_DIR/mt7981b-cetron-ct3003.dtsi"
CT_MOD="$DTS_DIR/mt7981b-cetron-ct3003-ubootmod.dts"

for f in "$BASE/dts/mt7981b-cetron-ct3003.dtsi" "$BASE/dts/mt7981b-cetron-ct3003-ubootmod.dts"; do
  [ -f "$f" ] || { echo "ERROR: 仓库缺少 $f，中止" >&2; exit 1; }
done

UPSTREAM_SNAP=""
if [ -f "$CT_DTSI" ]; then
  cp "$CT_DTSI" /tmp/upstream-ct3003.dtsi
  UPSTREAM_SNAP=/tmp/upstream-ct3003.dtsi
fi

cp "$BASE/dts/mt7981b-cetron-ct3003.dtsi" "$CT_DTSI"
cp "$BASE/dts/mt7981b-cetron-ct3003-ubootmod.dts" "$CT_MOD"

if [ -n "$UPSTREAM_SNAP" ] && ! diff -q "$UPSTREAM_SNAP" "$CT_DTSI" >/dev/null 2>&1; then
  echo "NOTICE: 上游已有同名 $CT_DTSI，已被仓库版本覆盖，diff 如下："
  diff -u "$UPSTREAM_SNAP" "$CT_DTSI" | head -80 || true
fi

# 落盘后必须仍具备依赖的分区结构；BL2 刷写脚本靠它定位只读的 BL2 分区
for pat in 'label = "BL2"' 'label = "art"' 'label = "Factory"' 'label = "FIP"'; do
  grep -q "$pat" "$CT_DTSI" || { echo "ERROR: dtsi 缺少 $pat，BL2 分区结构不对" >&2; exit 1; }
done
grep -q 'label = "ubi"' "$CT_MOD" \
  || { echo "ERROR: ubootmod dts 缺少 ubi 分区" >&2; exit 1; }
grep -q 'rootdisk = <&ubi_rootdisk>' "$CT_MOD" \
  || { echo "ERROR: ubootmod dts 缺少 chosen/rootdisk 指向" >&2; exit 1; }
echo "CT3003 DTS 结构校验通过（BL2/art/Factory/FIP + ubootmod ubi/fit）"

if ! grep -q 'mt7981b-cetron-ct3003-ubootmod' "$MK"; then
  awk -v body="$BASE/dts/ct3003-ubootmod-body.mk" '
    /^define Device\/cetron_ct3003$/ {
      inblk = 1
      print "define Device/cetron_ct3003"
      while ((getline l < body) > 0) print l
      close(body)
      next
    }
    inblk && $0 == "endef" { inblk = 0; print "endef"; next }
    inblk { next }
    { print }
    END { if (inblk) exit 4 }
  ' "$MK" > "$MK.new" && mv "$MK.new" "$MK"
fi

grep -q 'mt7981b-cetron-ct3003-ubootmod' "$MK" || { echo "ERROR: filogic.mk 未切换到 ubootmod 定义"; exit 1; }
grep -q 'IMAGES := sysupgrade.itb' "$MK" || { echo "ERROR: ITB 规则未写入"; exit 1; }
echo "CT3003 已切换为 ubootmod/FIT(itb) 定义（设备名保持 cetron_ct3003）"

# 6. CT3003 升级路径修正
#    现象：在运行系统里 sysupgrade，新镜像写进去了，重启后版本却没变。
#    原因：本布局的 U-Boot（ubi_read_production=ubi read $loadaddr fit）和内核
#          （root=/dev/fit0）都只按卷名 "fit" 取镜像；而 nand.sh 第 7 行是
#          CI_KERNPART="${CI_KERNPART:-kernel}"，只有走 fit_do_upgrade 的设备才会
#          把真实卷名交上去。上游 platform.sh 的设备列表里没有
#          cetron,ct3003-ubootmod（这是我们自己加的），于是掉进末尾默认分支，
#          整个 FIT 被写进名为 kernel 的卷，引导根本不读它。
#          （上游的 cmcc,rax3000m、qihoo,360t7、qihoo,360t7-ubi 本来就在
#            fit_do_upgrade 那组里，所以它们从来没有这个毛病。）
#    做法：不复制任何升级逻辑，只把本设备并入上游那组 FIT 设备：
#          在 platform_do_upgrade 的 case 里加一条
#              cetron,ct3003-ubootmod)  fit_do_upgrade "$1"  ;;
#          上游 fit_do_upgrade（fitblk 包的 /lib/upgrade/fit.sh）自己会：
#            ① 读设备树 chosen/rootdisk 指向的 UBI 卷，把 volname（本设备为 fit）
#               导出成 CI_KERNPART —— 这两项在我们自己那份 DTS 里已经写好；
#            ② 先 fitblk /dev/fit0 释放块设备，再删卷（解决 Resource busy）；
#            ③ 删 fit 与 rootfs_data，按镜像实际长度重建 fit，剩余空间全给
#              rootfs_data，写入 FIT，恢复配置并重启。
#          镜像里已装 fitblk 包（/usr/sbin/fitblk + /lib/upgrade/fit.sh），
#          platform.sh 的 RAMFS_COPY_BIN 也带了 fitblk，无需额外改动。
UPG=target/linux/mediatek/filogic/base-files/lib/upgrade/platform.sh
# 上游一旦改路径（例如 25.12.7 / 26.x 调整 filogic 的 base-files 布局），补丁会被
# 静默跳过 —— 构建照样成功，固件却没有补丁，又回到"刷完版本不变"。这里改成硬失败。
[ -f "$UPG" ] || { echo "ERROR: 找不到 $UPG，platform.sh 路径可能已变动，升级补丁未应用" >&2; exit 1; }
if ! grep -q 'cetron,ct3003-ubootmod)' "$UPG"; then
  awk '
    /^platform_do_upgrade\(\) \{/ { in_func = 1 }
    in_func && !done && /^[[:blank:]]*case "\$board" in/ {
      print
      print "\tcetron,ct3003-ubootmod)"
      print "\t\tfit_do_upgrade \"$1\""
      print "\t\t;;"
      done = 1
      next
    }
    { print }
    END { if (!done) { print "ERROR: platform.sh 结构不符，未找到 case \"$board\" in" > "/dev/stderr"; exit 4 } }
  ' "$UPG" > "$UPG.new" && mv "$UPG.new" "$UPG" || exit 1
fi

grep -q 'cetron,ct3003-ubootmod)' "$UPG" || { echo "ERROR: platform.sh 改造失败（缺少 cetron 分支）"; exit 1; }
grep -A1 'cetron,ct3003-ubootmod)' "$UPG" | grep -q 'fit_do_upgrade' || { echo "ERROR: cetron 分支未指向 fit_do_upgrade"; exit 1; }
bash -n "$UPG" || { echo "ERROR: platform.sh 语法检查失败"; exit 1; }
echo "CT3003 升级路径已修正：并入上游 fit_do_upgrade 分支（自动取 fit 卷名并释放 fitblk）"

# 7. CPU 超频（可选）：给 arm-trusted-firmware-mediatek（BL2/preloader）打补丁
#    MT7981 的 CPU 频率在 BL2 里由 ARMPLL 决定，内核没有 cpufreq 会改它，
#    所以只能改 BL2；CPU_OC_MHZ 由工作流 env 传入，未设置/为 0 时保持原厂 1.3GHz。
#    产物是 *preloader.bin，必须单独刷到 BL2 分区（sysupgrade 不会更新它），
#    风险与刷写步骤见 README「CPU 超频到 1.6 GHz」一节。
bash "$BASE/tools/apply-cpu-oc.sh" "$PWD"

# 8. honk：关键符号校验 + 用自编 aarch64 核心覆盖 feed 的预编译核心
#    核心在 WSL 里交叉编译（aarch64-unknown-linux-musl，commit f7415d0，含 config-validate 补丁），
#    随仓库 honk-core/ 目录分发；这里只覆盖 feed Makefile 的下载地址与校验值，不改上游包。
#    构建口径见 docs/honk接入与自编核心.md。
grep -q '^CONFIG_PACKAGE_honk=y' .config || { echo "ERROR: honk 未进入 .config，检查 honk feed 是否添加成功" >&2; exit 1; }
# DEBUG_INFO_REDUCED 会与 BTF 冲突，kconfig 会把 BTF 静默关掉，这里兜底关掉
sed -i 's/^CONFIG_KERNEL_DEBUG_INFO_REDUCED=y/# CONFIG_KERNEL_DEBUG_INFO_REDUCED is not set/' .config
for opt in CONFIG_KERNEL_DEBUG_INFO_BTF CONFIG_KERNEL_FUNCTION_TRACER CONFIG_KERNEL_DYNAMIC_FTRACE CONFIG_KERNEL_KPROBES CONFIG_KERNEL_BPF_EVENTS CONFIG_PACKAGE_kmod-sched; do
  grep -q "^${opt}=y" .config || { echo "ERROR: ${opt} 未进入 .config，honk 会 kernel_requirements_unmet 或 UDP 探针不可用" >&2; exit 1; }
done
if [ -f feeds/honk/honk/Makefile ]; then
  cat > feeds/honk/honk/generated-stage.mk <<'HONKEOF'
# Generated by diy-part2.sh; do not commit.
HONK_SOURCE_TAG:=honk-core-f7415d0-aarch64
HONK_SOURCE_URL:=https://raw.githubusercontent.com/ywgf88/Actions-OpenWrt-MT7981/main/honk-core
HONK_ASSET_AARCH64:=honk-core-f7415d0ac505e330cf22bda562719d396e6b9a26-aarch64.tar.gz
HONK_HASH_AARCH64:=9798887fec41017ff7968a174f24ee49eaab5b076c67d118b5ac9d5b20709169
HONKEOF
  echo "honk: 已切换为仓库自编核心（feeds/honk/honk/generated-stage.mk）"
else
  echo "WARN: feeds/honk/honk/Makefile 缺失，跳过 honk 核心覆盖" >&2
fi

echo "diy-part2 done."
