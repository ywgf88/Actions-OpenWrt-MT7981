#!/bin/bash
#
# RAX3000M / 360T7 / CT3003 定制版 diy-part1.sh
# 作用：在更新 feeds 之前，把 feed 切到 ImmortalWrt（取 HomeProxy/sing-box）并引入 Vantage 主题
# 执行目录：OpenWrt 源码根目录
#
set -e

# 1. HomeProxy：sing-box 内核的透明代理（nftables TPROXY + TUN），取代此前的 Nikki(honK)
#    luci-app-homeproxy 在 immortalwrt/luci，sing-box 在 immortalwrt/packages，官方 openwrt 源里都没有。
#    ImmortalWrt 是 OpenWrt 的下游 fork，同名包版本一致，所以直接把 packages / luci 两条 feed
#    整条换成 immortalwrt 的 openwrt-25.12 分支（对应本仓库的 v25.12.6），避免两个源里同名包重复定义。
sed -i \
  -e 's|^src-git packages .*|src-git packages https://github.com/immortalwrt/packages.git;openwrt-25.12|' \
  -e 's|^src-git luci .*|src-git luci https://github.com/immortalwrt/luci.git;openwrt-25.12|' \
  feeds.conf.default

#    校验替换结果：feeds.conf.default 的写法随版本变过，替换不到就直接失败，
#    否则 CI 会静默用回官方源，编出来没有 homeproxy / sing-box。
grep -q '^src-git luci https://github.com/immortalwrt/luci.git;openwrt-25.12$' feeds.conf.default \
  || { echo "ERROR: luci feed 未切换到 ImmortalWrt openwrt-25.12" >&2; exit 1; }
grep -q '^src-git packages https://github.com/immortalwrt/packages.git;openwrt-25.12$' feeds.conf.default \
  || { echo "ERROR: packages feed 未切换到 ImmortalWrt openwrt-25.12" >&2; exit 1; }

# 2. 引入 Vantage 主题（LuCI 官方源没有这个主题，单独拉源码）
rm -rf /tmp/vantage-src
git clone --depth 1 https://github.com/anothaDev/luci-theme-vantage.git /tmp/vantage-src
rm -rf package/luci-theme-vantage package/luci-app-vantage
cp -rf /tmp/vantage-src/luci-theme-vantage package/
cp -rf /tmp/vantage-src/luci-app-vantage package/

# 3. 打印 feeds 列表，方便日志核对
cat feeds.conf.default
