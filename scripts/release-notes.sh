#!/usr/bin/env bash
# 生成 Release 说明（精简版 —— 详细安装流程放 docs/INSTALL.md，这里只留刷机必读）
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; . "$ROOT_DIR/config/build.env"; set +a
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
set -a; . "$WORK_DIR/versions.env"; set +a

OUT="$WORK_DIR/release-notes.md"
GIT_SHA_SHORT="${GITHUB_SHA:-local}"; GIT_SHA_SHORT="${GIT_SHA_SHORT:0:8}"
REPO_SLUG="${GITHUB_REPOSITORY:-yy-niuma/openwrt-firmware}"
IMG="openwrt-${OWRT_VERSION}-${EXTRA_IMAGE_NAME}-x86-64-generic-ext4-combined.img"

cat > "$OUT" <<EOF
**刷写**：下载 \`${IMG}.gz\`（BIOS 引导）或 \`...-efi.img.gz\`（UEFI 引导），先 \`sha256sum -c sha256sums\` 校验，再整盘写入：

\`\`\`bash
gunzip ${IMG}.gz && sudo dd if=${IMG} of=/dev/sdX bs=4M conv=fsync
\`\`\`

- 首次启动：LAN \`192.168.1.1\`，**root 无口令** → 登录后立刻 \`passwd\`
- 主机名 \`owrt-gw\`、时区 HKT-8；OpenClash 与主题 Argon / Aurora / Vantage（默认 Argon）已内置，无需再装包
- 安装细节（PVE / QEMU / ESXi 导入、sysupgrade 升级、恢复出厂、常见问题）：[docs/INSTALL.md](https://github.com/${REPO_SLUG}/blob/main/docs/INSTALL.md)
- 包版本清单见附件 \`*.manifest\`；SBOM、kernel.bin、rootfs.tar.gz 等中间产物在本次 Actions 的 Artifacts（保留 30 天）
- 构建信息：根分区 ${ROOTFS_PARTSIZE} MB，commit \`${GIT_SHA_SHORT}\`
EOF

echo "$OUT"
wc -l < "$OUT"
