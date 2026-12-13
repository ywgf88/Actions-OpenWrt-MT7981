# Actions-OpenWrt-MT7981

基于 **GitHub Actions** 自动编译的 OpenWrt 固件，面向 MT7981B（MediaTek Filogic）平台的三款运营商 / 品牌定制路由器：

**CMCC RAX3000M**、**Qihoo 360T7** 与 **Cetron CT3003**

固件源码为 OpenWrt 官方仓库，分支 **v25.12.6**；预置 HomeProxy（sing-box 内核透明代理）与 Vantage 主题，IPv4 单栈，默认启用 **BBR** 拥塞控制。

---

## 设备与固件分支

| 项目 | 内容 |
| --- | --- |
| 固件版本 | OpenWrt **v25.12.6**（官方源码 `openwrt/openwrt`，分支 `v25.12.6`） |
| 芯片平台 | MediaTek Filogic **MT7981B**（`mediatek/filogic`） |
| 设备 1 | **CMCC RAX3000M**（中国移动 RAX3000M，目标名 `cmcc_rax3000m`） |
| 设备 2 | **Qihoo 360T7**（奇虎 360 T7，目标名 `qihoo_360t7`） |
| 设备 3 | **Cetron CT3003**（目标名 `cetron_ct3003`，DTS `mt7981b-cetron-ct3003-ubootmod`，OpenWrt U-Boot / FIT 布局，产物为 `.itb`） |
| 编译方式 | 一次构建同时产出三款设备的固件（`CONFIG_TARGET_MULTI_PROFILE=y`） |
| 运行环境 | GitHub Actions `ubuntu-22.04`，单次构建超时上限 360 分钟 |

> 目标名以 OpenWrt 官方设备定义为准。刷机前请核对自己的硬件版本与目标名是否一致，尤其同型号存在不同存储版本时。

---

## 预置插件

**基础与界面**

- `luci` —— LuCI Web 管理界面
- `luci-app-firewall` —— 防火墙配置界面
- `luci-lib-jsonc` —— LuCI JSON 解析库
- `luci-theme-vantage` —— 默认主题（Vantage，源码取自 `anothaDev/luci-theme-vantage`）
- 界面语言：简体中文（`CONFIG_LUCI_LANG_zh_Hans=y`）

**代理工具（HomeProxy）**

- `luci-app-homeproxy` —— HomeProxy 的 LuCI 管理面板（节点、订阅、分流规则都在这里）
  - 代理核心：**sing-box**（`sing-box` 包，全量版；与 `sing-box-tiny` 互斥，已显式排除 tiny）
  - 转发方式：**nftables TPROXY + TUN**，只需 `firewall4` + `nftables` + `kmod-nft-tproxy`
  - 插件源：`immortalwrt/luci` 与 `immortalwrt/packages` 的 **`openwrt-25.12` 分支**（官方 openwrt 源里没有 homeproxy 和 sing-box，因此 `diy-part1.sh` 把 `luci` / `packages` 两条 feed 整条替换成 ImmortalWrt）
  - 依赖：包定义已声明 `+sing-box +firewall4 +kmod-nft-tproxy +ucode-mod-digest`，另在 `.config` 点名 `kmod-nft-socket`、`kmod-tun`、`kmod-netlink-diag`，避免 defconfig 漏拉
  - 中文界面：`luci-i18n-homeproxy-zh-cn`
  - **Nikki / Mihomo 已整体移除**：`nikki` feed、`luci-app-nikki`、`mihomo-meta`、`kmod-dummy` 都不再引入
  - **注意**：HomeProxy 与 Nikki 都是 TPROXY + TUN，同一台机器上不能共存（会互抢防火墙规则与路由表），换装时请 `sysupgrade -n` 干净刷入

**家庭场景工具**

| 插件 | 作用 | 默认状态 |
| --- | --- | --- |
| `luci-app-sqm` | 智能限速排队（SQM/cake），防止单台设备占满带宽 | 编译进固件 |
| `luci-app-ddns` | 动态域名解析，宽带无固定公网 IP 时远程回家的前提 | 编译进固件 |
| `luci-app-wol` | 网络唤醒，远程开启 NAS 或台式机 | 编译进固件 |
| `luci-app-nlbwmon` | 按设备/IP 统计流量，定位谁在占用带宽 | 编译进固件 |
| `luci-app-upnp` | UPnP / NAT-PMP 端口自动映射，BT 与联机游戏用 | 编译进固件 |
| `luci-proto-wireguard` | WireGuard 远程接入，内核态实现，比 tailscale 更轻更快 | 编译进固件 |
| `luci-app-commands` | 网页中执行自定义命令，调试与脚本入口 | 编译进固件 |
| `luci-app-ttyd` | 网页终端（内置 ttyd，走 WebSocket），改配置看日志不用另开 SSH 工具 | 编译进固件 |
| `luci-app-dawn` | 802.11k/v/r 快速漫游，多 AP 组网时终端不来回断线 | 编译进固件 |
| `luci-app-wifischedule` | 按时间段开关 Wi-Fi 射频（夜间关闭 Wi-Fi） | 编译进固件 |
| `zerotier` | ZeroTier 组网，无公网 IP 也能远程回家；官方无 LuCI 界面，用 `zerotier-cli` / `uci` 配置 | 编译进固件 |

以上插件连同各自的中文语言包一并编入镜像。若嫌固件变大，把 `.config` 里对应 `CONFIG_PACKAGE_*` 行删掉或改成 `is not set` 即可。

**网络加速**

- `kmod-tcp-bbr` —— **BBR 拥塞控制**（内核模块，无 LuCI 图形界面）。模块安装时自动写入 `/etc/sysctl.d/12-tcp-bbr.conf`（`net.ipv4.tcp_congestion_control=bbr`），开机即默认启用。
  - 与 SQM（cake）互补：SQM 管下行排队与缓冲膨胀，BBR 管 TCP 发送速率探测，两者不冲突（本仓库基于官方 OpenWrt，无 HNAT 硬件卸载，不存在"SQM 与硬件卸载二选一"的问题）。
  - 对代理链路（常伴随高延迟与丢包）收益较明显。
  - 验证：刷机后执行 `sysctl net.ipv4.tcp_congestion_control`，返回 `bbr` 即生效。

**未包含（为控制体积刻意裁掉）**

- `luci-app-vantage` —— Vantage 主题的配套设置面板（仅编译主题本体）
- 全部 IPv6 组件：`odhcp6c`、`odhcpd-ipv6only`、`luci-proto-ipv6`、`ipv6helper`、`6in4`、`6to4`

---

## HomeProxy 透明代理

- 透明转发走 **nftables TPROXY/TUN**（sing-box 内核），面板入口是 LuCI「HomeProxy」，节点、订阅、规则组、连接与日志都在这里
- 内核是 `sing-box`（全量版，`xray-core` 未引入），源码编译 —— `diy-part2.sh` 只做选包校验，不写 `generated-stage.mk`
- HomeProxy 的运行配置在 `/etc/config/homeproxy`（UCI）与 `/var/run/homeproxy/sing-box-c.json`（渲染出的 sing-box 配置）；改完规则用 `/etc/init.d/homeproxy reload`，改动 UCI 后才需要 `restart`
- 订阅地址被服务商整批换 IP 时，节点会全部超时：先 `sh /etc/homeproxy/scripts/update_subscriptions.sh` 强制拉一次订阅再试
- 第一次编译会比不带代理内核时慢：Go 工具链 + sing-box 源码要拉要编，多十几分钟属正常
- 三机型（CT3003 / 360T7 / RAX3000M）都是 aarch64，共用同一条流水线
- 旧方案（honk + 自编核心、Nikki + Mihomo）留档在 [docs/honk接入与自编核心.md](docs/honk接入与自编核心.md)，仅在需要回滚时参考
- **从 Nikki / honk 固件升到 HomeProxy 固件**：`/etc/config/nikki`、`/etc/nikki/*`、`/etc/config/honk`、`/etc/honk/*` 都不会被读；两套 TPROXY 规则还会互抢，建议 `sysupgrade -n` 不保留配置刷入，进系统后重新在 LuCI → HomeProxy 导入订阅

---
## 默认配置

| 项目 | 默认值 |
| --- | --- |
| **默认 IP 地址** | **`192.168.6.1`**（由 `diy-part2.sh` 改写 `config_generate` 得到，DHCP 网段同源，LAN 网关） |
| 默认登录 | 用户名 `root`，密码为空（首次登录请立即设置） |
| **默认主题** | **Vantage**（已剔除 `luci-theme-bootstrap` 依赖） |
| 界面语言 | 简体中文 |
| 时区 | `CST-8`（China Standard Time，UTC+8） |
| 网络栈 | IPv4 单栈，不生成任何 IPv6 地址段与 `wan6` 接口 |
| TCP 拥塞控制 | **BBR**（`kmod-tcp-bbr`，安装后由 `/etc/sysctl.d/12-tcp-bbr.conf` 默认启用） |

**想把默认 IP 改成别的网段**（例如 `192.168.100.1`）：

编辑 `diy-part2.sh` 第 3 条即可——它现在已经把 `config_generate` 里的 `192.168.1.1` 全局替换成 `192.168.6.1`，把这行的两个数字改成你要的网段，重新触发构建：

```bash
sed -i 's/192.168.1.1/192.168.100.1/g' package/base-files/files/bin/config_generate
```

---

## 构建方式

仅支持**手动触发**：

1. 打开仓库 **Actions** 页面，选择工作流 **OpenWrt Builder**；
2. 点击 **Run workflow**，选择 `main` 分支后确认；
3. 等待构建完成（首次全量编译耗时较长，通常在 1～3 小时）。

构建流程依次为：检出配置 → 拉取 OpenWrt 源码（`v25.12.6`）→ 载入自定义 feeds → `feeds update -a` → `feeds install -a` → 载入 `.config` 并执行 `diy-part2.sh`（含给 BL2 打 CPU 超频补丁）→ **校验目标设备是否被正确选中** → 下载软件包 → 编译 → **校验 preloader 里有没有超频标记** → 上传产物。

其中 `Validate target config` 一步做几组硬校验：

1. **目标设备**：会强制检查三款设备是否都出现在最终 `.config` 中；若某一款被 `make defconfig` 丢弃，构建会立即失败并在日志中提示，避免产出缺设备的"半成品"。为防这种静默丢弃，该步骤会先把 `.config` 的换行符统一为 LF，执行一次 `make defconfig`，然后检查三款设备的 `DEVICE_` 符号，发现哪个被丢弃就直接补写回 `.config`，再重新 `make defconfig` 解析一次，最后用 grep 硬校验。
2. **HomeProxy 选包**：检查 `luci-app-homeproxy` / `sing-box` 是否都被真正解析进 `.config`（并确认 `sing-box-tiny` 未被同时选中），防止因为 feed 没切到 ImmortalWrt 或包名写错，编出没有代理的固件。
3. **BBR 模块**：检查 `CONFIG_PACKAGE_kmod-tcp-bbr=y` 是否存在，防止 `make defconfig` 静默丢弃该符号导致固件没有 BBR。
4. **mtd-rw 模块**：检查 `CONFIG_PACKAGE_kmod-mtd-rw=y`，刷超频 BL2 时要靠它解锁只读的 BL2 分区。

> 旧教程里的 `./scripts/config -e` 在 v25.12.2 上不可用：`scripts/config` 已经是目录而不是可执行脚本，调用会报 `Is a directory` / exit 126。

---

## CPU 超频到 1.6 GHz（BL2 / preloader）

### 先说结论

- 能超。本仓库默认把 **1.6 GHz** 做成构建选项（工作流 env `CPU_OC_MHZ: '1600'`），编译完产物里会有超频版 `*preloader.bin`（CT3003 的 BL2 产物是这次新加的）。想再高，把 `CPU_OC_MHZ` 改成 `'1650'` / `'1700'` 即可。
- 但**超频不在固件里**：`sysupgrade.itb` 刷进去只是换系统，CPU 还是原频率；必须把 `preloader.bin` 单独刷到 **BL2 分区**，重启后才生效。
- 刷 BL2 是**有砖风险**的操作：刷错 DDR 变体、刷写中途断电都会导致不开机，只能 USB-TTL + `mtk_uartboot` 救砖。没有救砖手段就别刷。

### 为什么必须在 BL2 里改

MT7981 的启动链是 `BL1 (BootROM) → BL2 → BL31 → U-Boot → Linux`。CPU 时钟由 BL2 里的 `mtk_pll_init()` 配置 ARMPLL 决定（ATF 源码 `plat/mediatek/mt7981/drivers/pll/pll.c`），BL2 之后没有任何环节会再改它：

- 主线 OpenWrt 的 MT7981 设备树里**没有 CPU OPP 表，也没有可用的 cpufreq 去改 ARMPLL**（`mt7981b.dtsi` 的 `cpu@0` 节点连调频相关属性都没有），内核不会去动 CPU 频率；
- 所以改 DTS、改 rootfs、装调频插件都没用——内核手里没有可以调的时钟。

论坛帖（[MT798X CPU超频1.65G](https://www.right.com.cn/forum/thread-8387979-1-1.html)）发的是**改好的 BL2 二进制**，按 DDR3/DDR4、NAND/eMMC 分了好几个包，刷错就砖。本仓库不搬二进制，改成在编译期给 ATF 源码打补丁，超频 BL2 和固件一起产出。

### 频率是怎么算出来的

MT7981 的 ARMPLL 输入 40 MHz 晶振，PCW 是 32 位定点数（7 位整数 + 25 位小数）：

```
Fout = PCW × 40MHz / 2^25 / postdiv
PCW  = Fout × postdiv × 2^25 / 40MHz
```

| 目标频率 | PCW | ARMPLL_CON1 | postdiv | ARMPLL_CON0 |
| --- | --- | --- | --- | --- |
| 1300 MHz（原厂） | 65 × 2^25 | `0x82000000` | 2 | `0x114` |
| 1500 MHz | 75 × 2^25 | `0x4B000000` | 1 | `0x104` |
| **1600 MHz（默认）** | 80 × 2^25 | **`0x50000000`** | 1 | `0x104` |
| 1650 MHz | 41.25 × 2^25 | `0x52800000` | 1 | `0x104` |
| 1700 MHz | 85 × 2^25 | `0x55000000` | 1 | `0x104` |

**1.6 GHz 是整数档**（80 × 20 MHz），PCW 正好落在 `0x50000000`，不依赖小数分频，所以默认选它最保险。1.65 GHz 要落到 82.5 这种半档，得靠那 25 位小数分频（`0x800000` = 0.25），能跑但多一层不确定性；1.7 GHz 又是整数档（85）。表里 1500/1600/1700 与社区常见做法一致，可以互相印证。

### 本仓库改了哪里

| 文件 | 作用 |
| --- | --- |
| `.github/workflows/openwrt-builder.yml` | env `CPU_OC_MHZ: '1600'`；编译后多一步 `Verify CPU overclock BL2`，产物里没有超频标记就直接失败 |
| `diy-part2.sh` 第 7 条 | 调 `tools/apply-cpu-oc.sh` |
| `tools/apply-cpu-oc.sh` | 按 `CPU_OC_MHZ` 算 PCW，把补丁模板填好放进 ATF 包的 `patches/` |
| `patches/0099-mt7981-cpu-overclock.patch.in` | 补丁模板（占位符 `@OC_MHZ@` / `@OC_PCW@`） |
| `dts/ct3003-ubootmod-body.mk` | 给 CT3003 补上 `preloader.bin` 产物（原来只产 `.itb`） |

补丁做三件事：

1. `mtk_pll_init()` 里把 `ARMPLL_CON1` 改成算出来的 PCW，`ARMPLL_CON0` 的分频位 `[6:4]` 从 `001`（÷2）改成 `000`（÷1）；
2. `_mtk_get_cpu_freq()` 测频失败时也把时钟监视寄存器恢复原值（原代码直接 `return 0`，会把 `BUS_PLL_DIVIDER` 留在测频用的值上）；
3. 测频时多试一个"超频后的期望值"，串口日志因此能直接打印实测频率，而不是 0 MHz。

### 产物对照：刷哪个文件

| 设备 | 产物 | 说明 |
| --- | --- | --- |
| RAX3000M（NAND，DDR3） | `*-cmcc_rax3000m-nand-ddr3-preloader.bin` | 最常见 |
| RAX3000M（NAND，DDR4） | `*-cmcc_rax3000m-nand-ddr4-preloader.bin` | 与 DDR3 版文件名相似，选错必砖 |
| RAX3000M（eMMC） | `*-emmc-*preloader.bin` | 构建脚本会删掉，不提供 |
| 360T7 | `*-qihoo_360t7-preloader.bin` | SPI-NAND + DDR3 1866 |
| CT3003 | `*-cetron_ct3003-preloader.bin` | 与 360T7 是同一个 ATF 变体（`spim-nand-ddr3-1866`），字节完全相同 |

**怎么确认 RAX3000M 是 DDR3 还是 DDR4**：你当初刷 ubootmod 时刷的那份 preloader 是哪个，这次就还用哪个；不确定就拆机看内存颗粒丝印，或先只刷 `sysupgrade.itb`（不碰 BL2），从串口日志看 U-Boot 的 DDR 初始化信息。

### 刷写（在路由器上，一条命令）

把对应机型的 `preloader.bin` 传到 `/tmp`，然后：

```sh
sh /tmp/flash-bl2.sh /tmp/preloader.bin
```

脚本会：校验机型 → 找 `bl2`/`BL2` 分区 → **比对当前 BL2 与待刷镜像的 DDR/介质变体（`nand`|`emmc` + `ddr3`|`ddr4`）** → 备份原 BL2 到 `/root/bl2-backup-*.bin` → 加载 `mtd-rw` 解锁只读分区 → `mtd write` + `mtd verify`（校验失败自动写回备份）→ 提示 `reboot`。

变体信息取自 BL2 自带的版本横幅（如 `(mt7981-spim-nand-ddr4)`）；横幅里没有时退化为看文件名（`*-nand-ddr4-preloader.bin`）。某一侧识别不出来时脚本不会自动放行，会要求手工输入 `yes` 确认——这是刻意的：RAX3000M 的 DDR3/DDR4 BL2 字节数完全一样，刷错就是黑砖。确知自己在干什么时可用 `--force` 跳过。

手工等价命令（不想用脚本时）：

```sh
dd if=/dev/mtd0 of=/root/bl2-stock.bin bs=64k          # 备份
insmod mtd-rw i_want_a_brick=1                          # BL2 分区在 DTS 里是 read-only
mtd write /tmp/preloader.bin bl2                        # 分区名按 /proc/mtd 实际大小写填
mtd verify /tmp/preloader.bin bl2
sync && reboot
```

### 验证

- **串口（最直接）**：BL2 会打印

  ```
  MT7981 CPU overclock: 1600 MHz (ARMPLL_CON1=0x50000000)
  CPU: MT7981 (1600MHz)
  ```

  第二行是频率计实测值；如果显示 `measure value is unexpected` + `0MHz`，说明测频档位没覆盖到，但超频本身仍然生效（第一行一定有）。
- **没串口**：对比刷前刷后的 `grep BogoMIPS /proc/cpuinfo`，应高约 23%；或跑一次 `openssl speed -evp aes-128-cbc` 看吞吐变化。

### 回滚 / 关闭超频

- **刷回原 BL2**：脚本把备份放在 `/root/bl2-backup-*.bin`，用同一个脚本刷回去即可：

  ```sh
  sh /tmp/flash-bl2.sh /root/bl2-backup-xxx.bin --force
  ```

- **重新编原厂 BL2**：把工作流 env 里的 `CPU_OC_MHZ: '1600'` 改成 `'0'`，重跑构建，产物里的 `preloader.bin` 就是 1.3 GHz 原厂频率（补丁不会打）。
- `sysupgrade` 不碰 BL2，所以**超频会一直保留**，以后换固件不用重刷。

### 风险与稳定性

- 1.6 GHz 是社区里比较稳的档（WuSiYu 实测 1.3→1.6 GHz 的 CoreMark 从 4400 涨到 5400），但**超频没有原厂保证**，个体差异依然存在；论坛作者也提示 RAX3000M eMMC 版本 CPU 供电偏弱，可能跑不稳。
- 想再往上，把 `CPU_OC_MHZ` 改成 `'1650'`（PCW `0x52800000`，小数分频）或 `'1700'`（`0x55000000`）自己试：1.7 GHz 有人稳跑，1.76 GHz 无线高负载会崩，1.8 GHz 开不了机。点不亮就退回 1.6 GHz，或试 1.64 GHz（`'1640'`，`0x52000000`）判断是不是这颗 U 上不去。
- 超频会让 CPU 功耗和温度上升，长期高温会缩短寿命，且机器没保修。
- 真正危险的是**刷错 BL2 变体**（DDR3/DDR4、NAND/eMMC 选错）和**刷写中途断电**，这两种是直接砖。刷之前先确认自己有 USB-TTL + `mtk_uartboot` 的救砖能力。

### 附：帖子里「一键改无线最大功率」为什么不搬过来

论坛帖还有一半内容是提无线功率：往 `Factory` 分区（或 `/lib/firmware/MT7981_iPAiLNA_EEPROM.bin`）的 `0x445` 偏移写 20 个 `0x2B`，再配合闭源驱动显示到 24–25 dBm。

- 那是给**闭源 MTK 无线驱动**（`mt76` 之外的 `mt_wifi`）的改法，功率显示口径也不同（闭源驱动会扣掉部分损耗，不能和开源驱动直接比）；
- 本仓库用的是 OpenWrt 主线的开源 `mt76` 驱动，功率上限还受 regdb（国家码）和驱动自身 EEPROM 解析的约束，照抄这 20 个字节不保证生效；
- `Factory` 是无线校准数据，**写坏不可逆**，写之前必须整块备份。

所以本仓库默认不动无线功率。真要试，先 `dd` 备份 `Factory` 分区，再按帖子里的命令改，改完重启看 `iw phy` 的实际限制。

---

## 产物与 Release

- **固件位置**：`bin/targets/mediatek/filogic/`
- **文件名**：`*squashfs-sysupgrade.itb`（三款设备统一为 FIT 打包，不再有 `.bin`；RAX3000M 的 eMMC 变体产物会被构建脚本剔除）
- **BL2 产物**：`*preloader.bin` 是 CPU 超频 `1600 MHz` 的引导块（BL2），**不是固件**，要用 `tools/flash-bl2.sh` 单独刷到 BL2 分区；RAX3000M 必须按内存类型选 `nand-ddr3` / `nand-ddr4`。详见上文「CPU 超频到 1.6 GHz」。
- **CT3003 不产出 `factory.bin`**：上游 `cetron_ct3003` 定义里的 `factory.bin`（`cetron-header rd30 CT3003` 头）是给**原厂 U-Boot + stock 分区布局**用的，本仓库把该设备整块替换成了 OpenWrt U-Boot / FIT 布局（128 MB `ubi` 卷 `fit`、`root=/dev/fit0`），与 OEM 恢复流程写入的 stock 布局不兼容。把 `.itb` 包上 cetron 头虽然能通过 OEM 的头校验，但刷进去起不来，属危险产物，因此不生成。
- **Release 命名**：`年.月.日-时分`（例：`2026.11.08-1530`）
- **Release 保留策略**：只保留最新 **3** 个，更早的 tag 与附件自动删除
- **Artifacts**：同时上传完整固件目录，便于不发布 Release 时也能下载

构建成功后，请到 **Releases** 页面下载对应自己设备的 `sysupgrade.itb`；CT3003 需先由 OpenWrt U-Boot（ubootmod）写入该 `.itb`，本仓库不提供原厂固件首刷包。

---

## CT3003 升级（UBI 卷名陷阱）

CT3003 的 DTS（`mt7981b-cetron-ct3003-ubootmod`）把 128 MB 的 `ubi` 分区拆成下列卷，**U-Boot 与内核都按"卷名"取镜像**：

| 卷名 | 作用 |
| --- | --- |
| `fit` | 生产镜像 —— U-Boot 的 `ubi_read_production=ubi read $loadaddr fit` 和内核 `root=/dev/fit0` 都读它 |
| `recovery` | 恢复用 initramfs，生产镜像引导失败时自动兜底（`boot_ubi=run boot_production ; run boot_recovery ; ...`） |
| `ubootenv` / `ubootenv2` | U-Boot 环境变量双备份 |
| `rootfs_data` | overlay（squashfs 之外的持久化层） |

### 坑在哪

在运行系统里直接 `sysupgrade`，由于本设备不在上游 `platform.sh` 的任何设备列表里、掉进末尾的默认分支，而 `nand.sh` 的 `CI_KERNPART` 默认值是 `kernel` —— 整个 FIT 会被写进一个**名为 `kernel` 的卷**，引导只读 `fit`，于是**刷完重启，版本一点没变**，`/etc/openwrt_release` 和 `uname -a` 还是旧的。

（对照：上游的 `cmcc,rax3000m`、`qihoo,360t7`、`qihoo,360t7-ubi` 走的是 `fit_do_upgrade`，卷名由设备树里的 `chosen/rootdisk` 决定，所以 RAX3000M 与 360T7 从来没有这个毛病。根因与修法见下面「以后升级」一节。）

同时，若 `fit` 卷偏小（首次实测为 214 LEBs = 25.9 MiB，而 v25.12.6 镜像 30.0 MiB），卷容量也塞不下，且**无法在运行系统里扩容**：`fit` 被 ubiblock 映射挂载为 `/rom`、`rootfs_data` 正在作 overlay，对它们执行 `ubirsvol` 一律返回 `error 16 (Resource busy)`；`available LEBs = 0` 也没有空隙可分。

**升级后版本没变时，先定位镜像落在哪个卷里**：

```sh
ubinfo -a                                     # 看每个卷的 ID / 名称 / LEB 数
dd if=/dev/ubi0_0 of=/tmp/k.bin bs=1M count=2 2>/dev/null
strings /tmp/k.bin | grep -m1 -i 'Linux-6\.'   # 该卷里是哪一版内核
```

逐个卷读一遍即可看出：新镜像躺在哪个卷、名为 `fit` 的卷里是不是还装着旧镜像。

### 正确做法一（标准）：交给 U-Boot 自己写

U-Boot 环境变量里已有正确流程，它会"删旧卷 → 按镜像实际大小重建 → 写入"，天生不会容量不足：

```
bootmenu_4            = Load production system via TFTP then write to NAND
ubi_write_production  = ubi check fit && ubi remove fit ; run ubi_remove_rootfs ;
                        ubi create fit $filesize dynamic && ubi write $loadaddr fit $filesize
```

操作步骤：

1. 串口（USB-TTL，3.3V）接板子，开机进 U-Boot `bootmenu`，选第 **4** 项；
2. PC 网卡临时设为 `192.168.1.254`（U-Boot 里 `serverip=192.168.1.254`，`ipaddr=192.168.1.1`），起一个 TFTP 服务；
3. TFTP 目录里放改名后的镜像：`immortalwrt-mediatek-filogic-cetron_ct3003-ubootmod-squashfs-sysupgrade.itb`（这是环境变量 `bootfile_upg` 期望的文件名，把本仓库产出的 `.itb` 改个名即可）。

### 正确做法二（救急）：互换卷名

新镜像其实已经写进某个卷、只是卷名不对时，用 `ubirename` 原子互换两个卷名即可，**数据一个字节都不动**：

```sh
ubirename /dev/ubi0 fit kernel kernel fit
```

要点：

- 执行前后都用 `ubinfo -a` 确认：**名为 `fit` 的那个卷必须是 248 LEBs（装着新镜像的那个）**；
- 旧镜像完整留在另一个卷里 —— 想回滚，把同一条命令**再执行一次**即可（互换语义，执行两次等于没换）；
- 当前系统正在跑的 `/rom` 是 ubiblock 按**卷 ID** 绑定的，换名不影响当次运行，重启后才按新名字找镜像；
- 换名后不再需要那个 `kernel` 卷，确认新固件稳定后可回收空间：`ubirmvol /dev/ubi0 -N kernel`（约 25.9 MiB）。

### 以后升级：LuCI 里点一下（依赖 `diy-part2.sh` 第 6 条补丁）

`diy-part2.sh` 第 6 条只做一件事：在源码 `target/linux/mediatek/filogic/base-files/lib/upgrade/platform.sh` 的 `platform_do_upgrade` 里，把 `cetron,ct3003-ubootmod` 归入上游那组 FIT 设备（`fit_do_upgrade "$1"`）。上游这个函数（来自 `fitblk` 包的 `/lib/upgrade/fit.sh`）会：

1. 读设备树 `chosen/rootdisk` 指向的 UBI 卷，把它的 `volname`（本设备是 `fit`）导出成 `CI_KERNPART`；
2. 先 `fitblk /dev/fit0` 释放块设备，让该卷可以被删掉、重建；
3. 删掉 `fit` 与 `rootfs_data`，按新镜像实际长度重建 `fit`、剩余空间全部留给 `rootfs_data`，写入 FIT，恢复配置并重启。

所以升级回到标准动作，**不需要 `kernel` 卷、也不需要 `ubirename`**。上游的 `cmcc,rax3000m`、`qihoo,360t7`、`qihoo,360t7-ubi` 本来就在这个列表里——RAX3000M 和 360T7 从来没有这个毛病。

**LuCI**：系统 → 备份/刷机固件 → 选 `...-squashfs-sysupgrade.itb` → 勾选「保留配置并保留当前配置」、取消勾选「强制刷写」→ 刷写 → 自动重启一次，直接进新版本。

**SSH**（等价，一条命令）：

```sh
sysupgrade /tmp/openwrt-25.12.x-mediatek-filogic-cetron_ct3003-squashfs-sysupgrade.itb
```

| LuCI 选项 | 怎么选 | 对应参数 |
| --- | --- | --- |
| 「保留配置并保留当前配置」 | **勾上** | 勾上不加 `-n`；默认未勾，等于 `-n`（清空配置） |
| 「强制刷写」 | **取消勾选** | `--force`；只在校验失败且确认镜像对版时才勾 |
| 固件文件 | 只能选 `...-squashfs-sysupgrade.itb` | 别选 `...-initramfs-recovery.itb` |

补丁生效的前提是**设备上跑的是带该补丁的固件**：`platform.sh` 属于运行系统的一部分，所以当前这台（用旧逻辑刷进来的）下次仍要走上面的做法一或做法二；等装上带补丁的那一版之后，才变成"点一下就完"。

四点提醒：

1. 升级前先 `sysupgrade -b /tmp/cfg.tar.gz` 备份配置（补丁已在实机跑过完整升级，但每次都会重建 `rootfs_data`，备份是唯一兜底）；
2. 任何一次 `sysupgrade` 都会重建 `rootfs_data`，配置靠 `/tmp/sysupgrade.tgz` 恢复；真出问题会由 `recovery` 卷自动兜底引导，不会变砖；
3. 若日后 `DEVICE_COMPAT_VERSION` 变化，LuCI 会禁用「保留配置」并提示布局变化，那一次只能用 `-n`；
4. 设备上如果还留着上次救急用的 `kernel` 卷（214 LEBs，装着 25.12.2 旧镜像），确认新固件稳定后可回收空间：`ubirmvol /dev/ubi0 -N kernel`（约 25.9 MiB）；不删也能用，只是白占。

### 装好之后的验收清单

带补丁的这一版刷进去后（第一次仍要 `sysupgrade` + `ubirename`，见上），逐条核对：

| # | 命令 | 期望 |
| --- | --- | --- |
| 1 | `cat /etc/openwrt_release` | `DISTRIB_RELEASE='25.12.6'`、`DISTRIB_REVISION='r33311-981c978eff'` |
| 2 | `grep -c 'cetron,ct3003-ubootmod)' /lib/upgrade/platform.sh` | `1` —— 补丁确实在固件里 |
| 3 | `ls /sys/firmware/devicetree/base/chosen/rootdisk` | 文件存在 |
| 4 | `ubinfo -a` | `fit` 卷为 248 LEBs |
| 5 | 下面的"取卷名预演"脚本 | `volname=fit ubipart=ubi method=ubi` |

第 2 条是唯一能区分新旧固件的判据 —— 两个镜像的内核号都是 6.12.112，`uname -a` 看不出来。

第 5 条最关键：它复刻 `fit_do_upgrade` 内部 `export_fitblk_bootdev()` 的查找过程，输出正确就说明下次一键升级能拿到对卷名。

```sh
sh -c '
rootdisk="$(cat /sys/firmware/devicetree/base/chosen/rootdisk)"
for h in /sys/class/mtd/mtd*/of_node/volumes/*/phandle; do
  [ -e "$h" ] || continue
  if [ "$rootdisk" = "$(cat "$h")" ]; then
    echo "volname=$(cat "${h%/phandle}/volname") ubipart=$(cat "${h%%/of_node*}/name") method=ubi"
    exit 0
  fi
done
echo "no match"'
```

然后补一条配置，把运行系统的布局版本记成 1.2：

```sh
uci set system.@system[0].compat_version='1.2'
uci commit system
```

> **为什么必须记**：`/lib/upgrade/fwtool.sh` 做题图比较时读的是 `uci get system.@system[0].compat_version`，读不到就按 **1.0** 算；而新镜像带的是 `DEVICE_COMPAT_VERSION := 1.2`（`dts/ct3003-ubootmod-body.mk`）。大版本相同、只差次版本时，sysupgrade 只允许"不保留配置"刷，表现就是：
>
> ```
> The device is supported, but the config is incompatible to the new image (1.0->1.2).
> Please upgrade without keeping config (sysupgrade -n).
> Flash layout changes require bootloader update
> Image check failed.
> ```
>
> 首次刷带补丁的固件时一定会遇到（因为旧固件从不写这个字段）。两种处理方式：
>
> - **保留配置**（推荐，布局其实没变）：`sysupgrade --ignore-minor-compat-version /tmp/xxx.itb`。v25.12.6 起的 `sysupgrade` 自带该开关，只跳过次版本检查，大版本不同仍会拦；
> - **干净刷**：`sysupgrade -n /tmp/xxx.itb`。配置会清空，先把备份拉到电脑上 —— `/tmp` 是内存，重启即失：`scp root@192.168.6.1:/tmp/cfg-ct3003.tar.gz .`
>
> 记下 `compat_version=1.2` 之后，后续升级直接勾「保留配置」就不会再被拦。

最后：确认新固件稳定几天后回收旧卷，把空间还给 overlay：

```sh
ubirmvol /dev/ubi0 -N kernel     # 约 30 MiB（248 LEBs）
```

### 实机验证记录

| 项目 | 值 |
| --- | --- |
| 设备 | Cetron CT3003（`cetron_ct3003`，自建 ubootmod） |
| 升级路径 | 25.12.2（`r32802-f505120278` / 6.12.74）→ **25.12.6（`r33311-981c978eff` / 6.12.112）** |
| 完成方式 | `sysupgrade -n` 写入后镜像落在 `kernel` 卷，通过 `ubirename` 互换卷名完成引导 |
| `fit` 卷 | 248 LEBs（31 490 048 B），容纳 31 429 203 B 的镜像 |
| 验证项 | ttyd 1.7.7 / dawn 2025.11.07 / wifischedule 1.1.0 / zerotier 1.16.2 均已安装；radio0（2.4G HE20）与 radio1（5G HE80）正常 up |
| 升级补丁 | `diy-part2.sh` 第 6 条：把 `cetron,ct3003-ubootmod` 并入上游 `fit_do_upgrade` 列表（只加 3 行） |
| 补丁版固件 | Release `2026.11.16-0054`（commit `926de3a`）；`sysupgrade --ignore-minor-compat-version` 后 `ubirename` 换名，引导成功 |
| 取卷名预演 | `volname=fit ubipart=ubi method=ubi`，与 `fit_do_upgrade` 内部 `export_fitblk_bootdev()` 的解析结果一致 |
| `compat_version` | 运行系统已写入 `1.2`，后续 LuCI 勾「保留配置」不再被次版本校验拦截 |
| 一键升级实测 | 2026-11-16 在 LuCI 里勾「保留配置」刷同一份 `2026.11.16-0054`：**只重启一次**，`REVISION` 不变（同一镜像），`compat_version=1.2` 原样保留 |
| 卷重建证据 | `rootfs_data` 从 `/dev/ubi0_5` 变为 `/dev/ubi0_1`（说明该卷被删除重建），overlay 由 35.2M 涨到 62.9M（回收出的 248 LEBs 空池全并入） |
| 空间回收 | `ubirmvol /dev/ubi0 -N kernel` 后卷数 6→5、available 回到 0、无 `kernel` 卷残留 |

---

## 快速试机构建（ImageBuilder，几分钟一版）

`imagebuilder-fast.yml` 用官方 ImageBuilder 拼镜像：**不编内核、不编软件包**，只做"解包 → 装已编好的二进制包 → 叠加 `files/` 覆盖层 → 打包"，一版几分钟（大头是下载 550 MB 的 imagebuilder 包）。

> 这条路径**不产 BL2**，也就没有 CPU 超频；要超频只能走正式构建（源码编译 ATF）。

| 项目 | 说明 |
| --- | --- |
| 入口 | Actions → **ImageBuilder 快速试机** → Run workflow |
| 可选 profile | `cmcc_rax3000m`、`qihoo_360t7`、`qihoo_360t7-ubi` |
| 额外包 | `extra_packages` 输入框，空格分隔，例 `luci-app-sqm luci-i18n-sqm-zh-cn` |
| 产物 | workflow artifact（`.itb` + 引导工件，保留 14 天），同时打印 SHA256 |
| 默认值 | `imagebuilder/files/etc/uci-defaults/99-aom-defaults.sh`：时区 `CST-8`、LAN 改 `192.168.6.1`、IPv4 单栈 |
| 默认包集 | luci + 中文语言包、ttyd、dawn、zerotier、wifischedule、openssh-sftp-server（25.12 的 luci 源里已没有 `luci-app-zerotier`，只装 `zerotier` 本体） |

**它做不到的事**（所以 CT3003 不能走这条）：

- 动不了 DTS、内核配置、`base-files`、`platform.sh` —— 布局和升级逻辑都在源码层，ImageBuilder 里根本没有；
- 版本固定在 25.12.6，上游发新版要同时改 `TARGET_URL` 和 `IB_TARBALL` 两处；
- 只能用官方仓库里已编好的包，自定义内核模块编不了；
- 包只能来自 25.12.6 官方 release 源（`targets/.../kmods` + `base`/`luci`/`packages`/`routing`/`telephony`/`video` 六个 feed）。第三方包（homeproxy、argon 主题、OAF 等）不在里面，写进 `extra_packages` 会在组装步骤直接报 `unable to select packages: xxx (no such package)` 并失败（首跑失败就是这个原因：`luci-app-zerotier` 在 25.12 源里已不存在）。

**什么时候用它**：想试"某个插件装上能不能跑"，或给 RAX3000M / 360T7 快速出一版先验证；确认好用后再改 `.config` 走正式构建（那套要 1.5 小时）。CT3003 永远走正式构建。

刷之前先确认 profile 与设备布局一致，刷错会起不来：

```sh
cat /tmp/sysinfo/board_name     # cmcc,rax3000m / qihoo,360t7 / qihoo,360t7-ubi
```

进 Recovery 的依据：产物里必须有 `<profile>-squashfs-sysupgrade.itb`（RAX3000M 约 15 MB、360T7 约 14 MB），外加 `bl31-uboot.fip` / `preloader.bin`（RAX3000M 还多一套 emmc/nand 变体和 `gpt.bin`）。ImageBuilder 本来就不产 `-initramfs-recovery.itb`，没有它不是打包失败；缺 `sysupgrade.itb` 或体积明显偏小才算失败，别刷。

---

## 仓库结构

```
├── .github/workflows/
│   ├── openwrt-builder.yml   # 正式构建：源码编译 + 发布 Release
│   └── imagebuilder-fast.yml # 快速试机：只组装已有二进制，几分钟一版（CT3003 不适用）
├── .config                    # 编译配置：目标设备、插件、主题、版本信息
├── diy-part1.sh               # feeds 更新前执行：feed 切到 ImmortalWrt（HomeProxy）+ 引入 Vantage 源
├── diy-part2.sh               # feeds 安装后执行：改主题/时区/IPv4、CT3003 升级路径、CPU 超频、HomeProxy 选包校验
├── patches/                   # 源码补丁模板（ATF/BL2 的 ARMPLL 超频）
├── tools/
│   ├── apply-cpu-oc.sh        # 按 CPU_OC_MHZ 生成并放置 ATF 超频补丁
│   └── flash-bl2.sh           # 在路由器上刷 BL2（备份/解锁/写入/校验/回滚）
├── docs/                      # 专项记录（honk 时代留档、刷机、端口收敛）
├── imagebuilder/files/        # 试机镜像的 files 覆盖层（uci-defaults 脚本）
└── README.md
```

两个 diy 脚本的分工很关键：

- **diy-part1.sh**（`feeds update/install` 之前）：把 `feeds.conf.default` 里的 `packages` / `luci` 两条整条替换成 ImmortalWrt 的 `openwrt-25.12` 分支（`immortalwrt/packages`、`immortalwrt/luci`，homeproxy 与 sing-box 只在这个源里），并 grep 硬校验替换结果，防止静默回落到官方源；PassWall2 / `passwall_packages` / `nikki` 源都已移除；同时把 Vantage 主题源码直接 `clone` 进 `package/`。
- **diy-part2.sh**（`feeds install` 之后）：把 LuCI 集合包里的 `luci-theme-bootstrap` 依赖替换成 `luci-theme-vantage`；把默认时区从 `GMT0` 改成 `CST-8`；通过屏蔽 `/proc/sys/net/ipv6` 判断让 `config_generate` 完全不生成 IPv6 配置；把 CT3003 换成 ubootmod/FIT 设备定义；改写 `platform.sh` 修正 CT3003 的升级路径（详见「CT3003 升级」一节）；末尾校验 HomeProxy 选包（`luci-app-homeproxy` / `sing-box` / `kmod-nft-tproxy` / `ucode-mod-digest`）是否真进了 `.config`。

---

## 常见改动

| 需求 | 改哪里 |
| --- | --- |
| 换默认 IP 网段 | `diy-part2.sh` 第 3 条 `sed` |
| 换默认主题 | `.config` 里 `CONFIG_PACKAGE_luci-theme-*` + `diy-part2.sh` 第 1 条替换串 |
| 增加/删除插件 | `.config` 中增删 `CONFIG_PACKAGE_xxx=y` / `not set` |
| 关闭 BBR | `.config` 中把 `CONFIG_PACKAGE_kmod-tcp-bbr=y` 改为 `not set`，并删除工作流里的 BBR 校验段 |
| 改源码分支 | 工作流 `env.REPO_BRANCH` |
| 换代理节点 / 分流 | 在 LuCI → HomeProxy 里导入订阅、改规则组；改完 `/etc/init.d/homeproxy restart`；配置在 `/etc/config/homeproxy`，渲染结果在 `/var/run/homeproxy/sing-box-c.json` |
| 保留更多旧 Release | 工作流 `keep_latest` |
| 改 CPU 超频频率 | 工作流 env `CPU_OC_MHZ`（`'1600'` 更稳，`'0'` = 原厂 1.3 GHz） |
| 刷超频 BL2 | `tools/flash-bl2.sh /tmp/preloader.bin`，见「CPU 超频到 1.6 GHz」 |

---

## 刷机提示

- 本仓库只负责**编译**固件，不提供刷机包适配与救砖服务，刷机有风险。
- 升级建议走 LuCI 的「系统 → 备份与升级」，用 `sysupgrade` 文件，**不要**保留旧配置跨大版本升级（尤其是从带 IPv6 的固件切到本 IPv4 单栈固件）。
- **CT3003** 已是 OpenWrt U-Boot / FIT 布局，但**不要直接在 LuCI 里 `sysupgrade`**：镜像会写进错误的 UBI 卷，导致"刷完版本一点没变"，原因与正确做法见上文「CT3003 升级（UBI 卷名陷阱）」。本仓库不产出原厂固件首刷用的 `factory.bin`。
- 首次进入系统后请立刻到「系统 → 管理权」设置 root 密码，并在 LuCI → HomeProxy 里导入订阅、选好代理组。
- **别把 `preloader.bin` 当固件刷**：它是 BL2（引导块），只能写 BL2 分区，`sysupgrade` 不认；RAX3000M 刷错 DDR3/DDR4 变体会直接不开机。详见「CPU 超频到 1.6 GHz」。
- 验证 BBR：执行 `sysctl net.ipv4.tcp_congestion_control`，应返回 `bbr`（固件已内置 `tcp_bbr.ko` 与 `/etc/sysctl.d/12-tcp-bbr.conf`，开机自动加载；2026-12-01 构建已通过产物级验证）。

---

## 参考来源

- OpenWrt 官方源码：<https://github.com/openwrt/openwrt>
- HomeProxy 插件源：<https://github.com/immortalwrt/luci>（`openwrt-25.12` 分支，`applications/luci-app-homeproxy`）
- sing-box 内核：<https://github.com/immortalwrt/packages>（`openwrt-25.12` 分支，`net/sing-box`）/ 上游 <https://github.com/SagerNet/sing-box>
- 旧方案（honk，已弃用）：<https://github.com/kenzok8/openwrt-honk>
- Vantage 主题：<https://github.com/anothaDev/luci-theme-vantage>
