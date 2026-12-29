#!/usr/bin/env bash
# 阶段 2：用 ImageBuilder 组装镜像（ext4/squashfs × BIOS/EFI 全套产物）
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; . "$ROOT_DIR/config/build.env"; set +a

WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
[ -f "$WORK_DIR/versions.env" ] || { echo "[build] 缺 $WORK_DIR/versions.env，先跑 scripts/prepare.sh" >&2; exit 1; }
# versions.env 覆盖 build.env 里的同名变量（版本、分区大小等）
set -a; . "$WORK_DIR/versions.env"; set +a

mkdir -p "$OUT_DIR"

# 读取包清单：去注释、去空行、去行尾空白
mapfile -t PKGS < <(sed -e 's/#.*$//' -e 's/[[:space:]]*$//' -e '/^$/d' "$ROOT_DIR/config/packages.txt")
[ "${#PKGS[@]}" -gt 0 ] || { echo "[build] config/packages.txt 是空的" >&2; exit 1; }
PACKAGES_STR="${PKGS[*]}"

echo "[build] PROFILE=$PROFILE TARGET=$TARGET ROOTFS_PARTSIZE=$ROOTFS_PARTSIZE EXTRA_IMAGE_NAME=$EXTRA_IMAGE_NAME"
echo "[build] PACKAGES=$PACKAGES_STR"
echo "[build] IB_DIR=$IB_DIR"
echo "[build] IB packages/ 内自带包 + 外部包："
ls -l "$IB_DIR/packages"/*.apk

export TMPDIR="$IB_DIR/tmp"
START=$(date +%s)

# 注意：FILES 必须传绝对路径；BIN_DIR 指向输出目录
make -C "$IB_DIR" image \
  PROFILE="$PROFILE" \
  FILES="$ROOT_DIR/files" \
  PACKAGES="$PACKAGES_STR" \
  ROOTFS_PARTSIZE="$ROOTFS_PARTSIZE" \
  EXTRA_IMAGE_NAME="$EXTRA_IMAGE_NAME" \
  BIN_DIR="$OUT_DIR"

echo "[build] 构建耗时 $(( $(date +%s) - START ))s"
echo "[build] 产物："
ls -lh "$OUT_DIR"
