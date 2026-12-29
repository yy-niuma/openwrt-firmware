#!/usr/bin/env bash
# 生成 Release 说明（调用方：gh release create --notes-file "$WORK_DIR/release-notes.md"）
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; . "$ROOT_DIR/config/build.env"; set +a
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
set -a; . "$WORK_DIR/versions.env"; set +a

OUT="$WORK_DIR/release-notes.md"
GIT_SHA_SHORT="${GITHUB_SHA:-local}"; GIT_SHA_SHORT="${GIT_SHA_SHORT:0:8}"
RUN_NUM="${GITHUB_RUN_NUMBER:-local}"

cat > "$OUT" <<EOF
## OpenWrt ${OWRT_VERSION} + OpenClash ${OC_VERSION} — x86/64 (generic)

| 项 | 值 |
| --- | --- |
| 目标平台 | \`x86/64\` / \`generic\` |
| 根分区 | ${ROOTFS_PARTSIZE} MB |
| OpenClash | \`${OC_VERSION}\`（\`${OC_APK}\`） |
| OpenClash sha256 | \`${OC_SHA256}\` |
| LuCI 主题 | \`argon\` / \`aurora\` / \`vantage\`（默认 argon，可在 系统→系统→语言和界面→设计 里切换） |
| 构建批次 | 第 ${RUN_NUM} 次运行，commit \`${GIT_SHA_SHORT}\` |

### 刷写

下载需要的镜像（传统 BIOS 引导用 \`*-ext4-combined.img.gz\`，UEFI 用 \`*-combined-efi.img.gz\`），解压后整盘写入：

\`\`\`bash
gunzip openwrt-${OWRT_VERSION}-${EXTRA_IMAGE_NAME}-x86-64-generic-ext4-combined.img.gz
# 虚拟化平台导入磁盘，或 dd if=<img> of=/dev/sdX bs=4M
\`\`\`

首次启动**没有 root 口令**，请登录后立刻 \`passwd\`。

### 校验

\`\`\`bash
sha256sum -c sha256sums
\`\`\`

### 附件说明

| 附件 | 用途 |
| --- | --- |
| \`*.img.gz\` | 固件镜像（ext4/squashfs、BIOS/EFI 全套） |
| \`*.manifest\` | 实际入镜像的完整包清单（含版本） |
| \`*.bom.cdx.json\` | SBOM（CycloneDX） |
| \`sha256sums\` | 全部产物的 sha256 |
| \`${OC_APK}\` | OpenClash 原始安装包（离线重装/对齐版本用） |
| \`luci-theme-*.apk\` | 第三方主题原始安装包（argon / aurora / vantage，离线重装用） |
| \`packages.txt\` | 本次构建的包清单输入 |

### 包清单（构建输入）

\`\`\`
$(grep -vE '^\s*(#|$)' "$ROOT_DIR/config/packages.txt" | tr '\n' ' ')
\`\`\`
EOF

echo "$OUT"
wc -l < "$OUT"
