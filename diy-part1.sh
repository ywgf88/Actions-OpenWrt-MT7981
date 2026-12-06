#!/bin/bash
#
# RAX3000M / 360T7 / CT3003 定制版 diy-part1.sh
# 作用：在更新 feeds 之前，引入 honk（eBPF 透明代理）、Geo 数据源与 Vantage 主题
# 执行目录：OpenWrt 源码根目录
#
set -e

# 1. PassWall2 已移除，保留 openwrt-passwall-packages 仅作 Geo 数据源
#    honk 包依赖 v2ray-geoip / v2ray-geosite，这两份数据由该 feed 提供
#    注意：PassWall 项目已迁移到 Openwrt-Passwall 组织，xiaorouji/* 旧地址返回 Repository not found
echo 'src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git;main' >>feeds.conf.default

# 2. honk：基于 eBPF 的透明代理（honk-core + luci-app-honk + Doona 面板）
#    25.12 内核 6.12 对应其稳定版，官方按 CONFIG_USE_APK 发 .apk
echo 'src-git honk https://github.com/kenzok8/openwrt-honk.git' >>feeds.conf.default

# 3. 引入 Vantage 主题（LuCI 官方源没有这个主题，单独拉源码）
rm -rf /tmp/vantage-src
git clone --depth 1 https://github.com/anothaDev/luci-theme-vantage.git /tmp/vantage-src
rm -rf package/luci-theme-vantage package/luci-app-vantage
cp -rf /tmp/vantage-src/luci-theme-vantage package/
cp -rf /tmp/vantage-src/luci-app-vantage package/

# 4. 打印 feeds 列表，方便日志核对
cat feeds.conf.default