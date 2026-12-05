#!/bin/bash
#
# RAX3000M / 360T7 / CT3003 定制版 diy-part1.sh
# 作用：在更新 feeds 之前，引入 Vantage 主题与 honk（含本地 feed 与构建工具链）
# 执行目录：OpenWrt 源码根目录
#
set -e

# 1. 移除历史构建中可能残留的 PassWall2 feed 条目（代理已改用 honk）
#    全新 CI 检出里本就没有这些行；本地复用源码目录时做一次清理，避免 feeds update 仍拉取旧源
sed -i '/passwall/I d' feeds.conf.default
# 2. 引入 Vantage 主题（LuCI 官方源没有这个主题，单独拉源码）
rm -rf /tmp/vantage-src
git clone --depth 1 https://github.com/anothaDev/luci-theme-vantage.git /tmp/vantage-src
rm -rf package/luci-theme-vantage package/luci-app-vantage
cp -rf /tmp/vantage-src/luci-theme-vantage package/
cp -rf /tmp/vantage-src/luci-app-vantage package/

# 3. 引入 honk（daeuniverse feed）
#    用 src-link 指向本地目录：feeds update 不会覆盖它，honk/src 能在 feeds install 之后保留，
#    供 Build/Prepare 使用；若用 src-git，更新 feed 时会把检出的 src 一起冲掉。
HONK_FEED_DIR="${HONK_FEED_DIR:-/workdir/daeuniverse-feed}"
rm -rf "$HONK_FEED_DIR"
git clone --depth 1 https://github.com/daeuniverse/openwrt-packages.git "$HONK_FEED_DIR"
git clone --depth 1 --branch v0.1.0-beta.7 https://github.com/daeuniverse/honk.git "$HONK_FEED_DIR/honk/src"
echo "src-link daeuniverse $HONK_FEED_DIR" >>feeds.conf.default

# 4. 安装 honk 构建所需的宿主工具链
#    honk/build.sh 需要 rustup 的固定 stable/nightly 工具链与 bpf-linker；bindgen 需要 libclang
sudo -E apt-get -qq update
sudo -E apt-get -qq install -y --no-install-recommends clang llvm libclang-dev zstd
if ! command -v rustup >/dev/null 2>&1; then
  curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs -o /tmp/rustup-init.sh
  sh /tmp/rustup-init.sh -y --profile minimal --default-toolchain none
fi
if [ -f "$HOME/.cargo/env" ]; then
  # shellcheck disable=SC1091
  . "$HOME/.cargo/env"
fi
rustup toolchain install 1.100.0 --profile minimal --component rustfmt --component clippy
rustup toolchain install nightly-2026-10-20 --profile minimal --component rust-src --component llvm-tools
BPF_LINKER_VERSION=0.11.0
BPF_LINKER_SHA256=10f62ba9ab7e544d538370552660efcb4f1a19153d5752bbf0f6b51f3bada450
curl -fsSL --retry 5 --retry-all-errors -o /tmp/bpf-linker.tar.zst \
  "https://github.com/aya-rs/bpf-linker/releases/download/v${BPF_LINKER_VERSION}/bpf-linker-x86_64-unknown-linux-musl.tar.zst"
echo "$BPF_LINKER_SHA256  /tmp/bpf-linker.tar.zst" | sha256sum -c -
mkdir -p "$HOME/.cargo/bin"
zstd -dc /tmp/bpf-linker.tar.zst | tar -xf - -C "$HOME/.cargo/bin"
chmod +x "$HOME/.cargo/bin/bpf-linker"
bpf-linker --version
# 让后续步骤（Compile the firmware）也能找到 cargo / rustc / bpf-linker
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"
fi

# 5. 打印 feeds 列表，方便日志核对
cat feeds.conf.default
