#!/bin/bash
#
# RAX3000M / 360T7 / CT3003 定制版 diy-part1.sh
# 作用：在更新 feeds 之前，引入 Nikki（Mihomo 内核透明代理）与 Vantage 主题
# 执行目录：OpenWrt 源码根目录
#
set -e

# 1. Nikki：Mihomo 内核的透明代理（nftables TPROXY + TUN），取代此前的 honk（eBPF）
#    该源提供 nikki（服务/防火墙编排）、luci-app-nikki（LuCI 面板）、luci-i18n-nikki-zh-cn（中文）
#    与 mihomo-meta（Mihomo 内核，PROVIDES:=mihomo）
#    Geo 数据由 mihomo-meta 自带的 geox 生成，不再需要 passwall_packages 的 v2ray-geoip/geosite
#    要求 OpenWrt >= 24.10、内核 >= 5.13、firewall4，本仓库 v25.12.6（内核 6.12 + fw4）满足
# 临时：指向上游 PR #928 的分支做实测（feat/subscription-auto-update），验完改回 main
echo 'src-git nikki https://github.com/ywgf88/OpenWrt-nikki.git;feat/subscription-auto-update' >>feeds.conf.default

# 2. 引入 Vantage 主题（LuCI 官方源没有这个主题，单独拉源码）
rm -rf /tmp/vantage-src
git clone --depth 1 https://github.com/anothaDev/luci-theme-vantage.git /tmp/vantage-src
rm -rf package/luci-theme-vantage package/luci-app-vantage
cp -rf /tmp/vantage-src/luci-theme-vantage package/
cp -rf /tmp/vantage-src/luci-app-vantage package/

# 3. 打印 feeds 列表，方便日志核对
cat feeds.conf.default
