# honk 接入与自编核心（MT7981 三机型）

本文记录把 PassWall2 整体替换为 honk（eBPF 透明代理）的过程：feed 与内核依赖、自编 aarch64 核心的构建口径、刷机与恢复清单、管理面端口收敛，以及踩过的坑。

适用：CT3003（`cetron_ct3003` / ubootmod）、360T7（`qihoo_360t7`）、RAX3000M（`cmcc_rax3000m`）。三者同为 `aarch64_cortex-a53`。

## 一、接入方式

| 位置 | 改动 |
| --- | --- |
| `diy-part1.sh` | 加 `src-git honk https://github.com/kenzok8/openwrt-honk.git`；删除 PassWall2 的 feed，保留 `passwall_packages` 仅作 Geo 数据源 |
| `.config` | `CONFIG_PACKAGE_honk=y`、`CONFIG_PACKAGE_luci-app-honk=y`、`CONFIG_PACKAGE_v2ray-geoip=y`、`CONFIG_PACKAGE_v2ray-geosite=y`；删除全部 `luci-app-passwall2*` 选项 |
| `.config`（内核） | `CONFIG_KERNEL_DEBUG_INFO=y`、`CONFIG_KERNEL_DEBUG_INFO_BTF=y`、`CONFIG_KERNEL_FTRACE=y`、`CONFIG_KERNEL_FUNCTION_TRACER=y`、`CONFIG_KERNEL_DYNAMIC_FTRACE=y`、`CONFIG_KERNEL_KPROBES=y`、`CONFIG_KERNEL_BPF_EVENTS=y` |
| `.config`（kmod） | `kmod-sched`（提供 `sch_fq`）、`kmod-sched-bpf`、`kmod-veth`、`kmod-nft-queue` |
| `diy-part2.sh` 末尾 | 校验上述符号是否真进了 `.config`（缺一个就 `exit 1`），并写 `feeds/honk/honk/generated-stage.mk` 指向自编核心 |

几个容易静默失效的点，都做成了硬失败：

- `CONFIG_KERNEL_DEBUG_INFO_REDUCED=y` 与 BTF 冲突，kconfig 会把 BTF 关掉 → 脚本里先 `sed` 关掉它，再断言 `DEBUG_INFO_BTF=y`
- honk 的 UDP 接收探针用 fentry/fexit 挂 `__skb_recv_udp`，缺 `FUNCTION_TRACER`/`DYNAMIC_FTRACE`/`KPROBES`/`BPF_EVENTS` 会报 `UDP trace attach unavailable(EINVAL)`，TCP 照常但 UDP 流不可见
- honk 与 PassWall2 不能共存：两边都会抢透明转发，PassWall2 的 feed 和插件必须一起删掉，不是只关 `.config` 开关

## 二、自编核心

feed 的 `honk/Makefile` 不做源码编译：它按 `CORE_COMMIT`（本版 `f7415d0ac505e330cf22bda562719d396e6b9a26`）去 release 下载 `honk-core-<commit>-aarch64.tar.gz` 并校验 sha256，同时 `-include $(CURDIR)/generated-stage.mk` 允许覆盖。所以"用自己的核心"= 自编二进制 + 覆盖下载地址与哈希。

构建环境（WSL Ubuntu 26.04，x86_64 主机交叉到 aarch64-musl）：

- rust `1.100.0` + nightly `2026-10-20`（带 `rust-src`、`llvm-tools`）
- musl 交叉工具链 `aarch64-linux-musl-cross`（musl.cc）
- `bpf-linker 0.11.0`（官方 x86_64-musl 预编译包）
- 口径对齐 kenzok8 的 `ci/build-core.sh`：`--no-default-features --features "clash-api,ebpf,rprx,native-api"`，先编 eBPF（`bpfel-unknown-none`，产物要能 `readelf | grep .BTF`），再编核心；`GITHUB_REF=refs/tags/v0.1.0-beta.7` 让版本串一致
- 必须打 feed 的 `ci/patches/honk-core-config-validate.patch`：它补 `config validate` 子命令、把 `-c` 改成全局参数、并在启动后写 `/var/run/honk/core-ready-<token>`；漏了它 LuCI 校验会直接失败

两个真实踩过的坑：

1. `bpf-linker` 解压后二进制在 `tools/` 下，PATH 要指向 `tools` 而不是 `tools/bin`
2. `boring-sys` 的 bindgen 会拿宿主机 glibc 头文件，报 `__float128 is not supported on this target`。解决：`BINDGEN_EXTRA_CLANG_ARGS_aarch64_unknown_linux_musl="--target=aarch64-linux-musl --sysroot=<musl sysroot> -isystem <sysroot>/include"`，并给 cmake 传 musl toolchain 文件

产物：`honk-core` 静态 aarch64，27,895,904 字节，sha256 `2a7296e96d6417a82fada7cfd1dce0bab92b8d9d83b57b480e010338a41f8374`，版本串 `v0.1.0-beta.7`。

## 三、核心随仓库分发

- 打包：按 feed 期望的目录结构打包成 `honk-core-f7415d0ac505e330cf22bda562719d396e6b9a26-aarch64.tar.gz`（含 `honk-core` / `LICENSE` / `README.md`），12,575,156 字节，sha256 `9798887fec41017ff7968a174f24ee49eaab5b076c67d118b5ac9d5b20709169`
- 分发：放在本仓库 `honk-core/` 下，用 `raw.githubusercontent.com` 下载；没有走 GitHub Release 资产
- 覆盖：`diy-part2.sh` 写 `feeds/honk/honk/generated-stage.mk`：

```make
HONK_SOURCE_TAG:=honk-core-f7415d0-aarch64
HONK_SOURCE_URL:=https://raw.githubusercontent.com/ywgf88/Actions-OpenWrt-MT7981/main/honk-core
HONK_ASSET_AARCH64:=honk-core-f7415d0ac505e330cf22bda562719d396e6b9a26-aarch64.tar.gz
HONK_HASH_AARCH64:=9798887fec41017ff7968a174f24ee49eaab5b076c67d118b5ac9d5b20709169
```

feed 里这三个变量都是 `?=`，`generated-stage.mk` 在其后 include，因此能覆盖；下载仍按 `PKG_HASH` 校验，哈希对不上会直接编译失败。

已知隐患：

- 下载 URL 指向 `main` 分支，若将来 rebase/改分支名，CI 会 404。更稳的做法是给该 commit 打 tag，把 URL 换成 tag
- 仓库因此多了 12 MB 二进制；换核心时文件名与 sha256 三处要同步改（`diy-part2.sh`、本文、必要时旧文档）

## 四、刷机与恢复（这份清单是补齐后的）

`-n` 会清空 `/etc`，所以备份不能只备 honk。**完整清单**：

```sh
tar -czf /tmp/bk.tar.gz -C / \
  etc/honk etc/config/honk etc/config/wireless etc/config/firewall \
  etc/config/network etc/config/dhcp etc/config/dropbear etc/config/uhttpd \
  etc/config/ttyd etc/sysctl.conf etc/rc.local \
  usr/share/v2ray/geoip.dat usr/share/v2ray/geosite.dat
```

> 上一轮只备了 honk 与 geodata，漏了 `wireless`，结果刷完 WiFi 退回镜像默认的**开放网络**（`encryption='none'`）。这几份网络栈配置必须一起备。

刷写：

```sh
pscp -hostkey <hk> -pw <pw> <itb> root@192.168.6.1:/tmp/fw.itb
# 设备上先 sha256sum 复核
sysupgrade -F -n /tmp/fw.itb
```

- 本仓库产物没有 fwtool 元数据，`sysupgrade -v` 会报 `Image metadata not present` + `Invalid image type.`，只能 `-F -n`
- 看到 `upgrade: Commencing upgrade. Closing all shell sessions.` 后 ubus 调用报 `Connection failed` 是正常现象（连接被主动断开）
- `-n` 之后 SSH host key 一定变，脚本里写死的 `-hostkey` 要换；`honk.main.enabled` 会变回 0，必须 `uci set honk.main.enabled=1 && uci commit honk`，否则服务拒绝启动

恢复：

```sh
pscp ... bk.tar.gz root@<ip>:/tmp/bk.tar.gz
tar -xzf /tmp/bk.tar.gz -C /
chmod 600 /etc/honk/system.dae /etc/honk/secrets.dae
chmod 700 /etc/honk/state
uci set honk.main.enabled=1 && uci commit honk
sysctl -p
/etc/init.d/honk restart
```

## 五、管理面端口收敛

镜像默认 uhttpd 与 honk native API 都监听 `0.0.0.0`。wan 区 `input=REJECT` 能兜住，但没必要暴露到所有网卡。默认 LAN 是 `192.168.6.1`：

```sh
uci delete uhttpd.main.listen_http
uci add_list uhttpd.main.listen_http=192.168.6.1:80
uci commit uhttpd && /etc/init.d/uhttpd restart

sed -i "s|0.0.0.0:9527|192.168.6.1:9527|" /etc/honk/config.dae
/etc/init.d/honk restart
```

`netstat -lntp` 应只剩 `192.168.6.1:80`、`192.168.6.1:9527`、`192.168.6.1:7681`（ttyd 本来就是 `@lan`）。

注意：`honk.main.system_managed=1`，在 LuCI 的 Honk 页面保存配置时 `listen` 可能被生成逻辑写回 `0.0.0.0:9527`，改完要复查 `grep -n listen /etc/honk/config.dae`。

## 六、验证清单

- `honk-core --version` → `honk-core v0.1.0-beta.7`
- `honk-core -c /etc/honk/config.dae --data-dir /etc/honk config validate` → `configuration_valid`，rc=0
- `logread | grep honk` 里应有 `Loaded 32 nodes, 5 groups, 18 routing rules`、`Router ready with 18 compiled routes`、`Registered 30/32 nodes`、`honk-core is running`
- `cat /proc/sys/net/core/default_qdisc` = `fq`；`cat /proc/sys/net/ipv4/tcp_congestion_control` = `bbr`；`/lib/modules/$(uname -r)/` 下有 `sch_fq.ko`、`tcp_bbr.ko`
- `logread | grep -c "UDP receive trace unavailable"` 应为 0
- 客户端实测 chatgpt / youtube / tiktok / google / baidu 均通

## 七、其它已知问题

- 固件 overlay 只有约 55 MB，MetaCubeX 完整 geodata（geoip 16.7 MB + geosite 4.2 MB）会吃掉 21 MB，装大包前先看 `df -h /`
- `imagebuilder-fast.yml` 是"试机镜像"，包只来自官方 release 源，里面没有 honk，验证 honk 必须用正式构建
- honk 要求内核 6.12（本分支满足）与 BTF；`CONFIG_USE_APK=y` 下 feed 发的是 `.apk`
- 刷机前把 `-n` 的备份清单写进自己的脚本，不要临时想