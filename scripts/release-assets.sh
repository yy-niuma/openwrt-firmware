#!/usr/bin/env bash
# 生成 Release 附件清单 + 只覆盖随附文件的校验和
# 产物：$WORK_DIR/release-assets.list（每行一个附件绝对路径）
#       $WORK_DIR/release/sha256sums（Release 里就叫 sha256sums，只列随附文件，
#                                     这样解压后 `sha256sum -c sha256sums` 不会报缺文件）
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
[ -f "$WORK_DIR/versions.env" ] && { set -a; . "$WORK_DIR/versions.env"; set +a; }
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"

RELEASE_DIR="$WORK_DIR/release"
LIST="$WORK_DIR/release-assets.list"
rm -rf "$RELEASE_DIR"; mkdir -p "$RELEASE_DIR"

shopt -s nullglob
IMGS=( "$OUT_DIR"/*.img.gz )
MANS=( "$OUT_DIR"/*.manifest )
MANIFEST="$(ls "$OUT_DIR"/*.manifest 2>/dev/null | head -1 || true)"
[ "${#IMGS[@]}" -gt 0 ] || { echo "[release-assets] 没有 *.img.gz" >&2; exit 1; }
[ -n "$MANIFEST" ] || { echo "[release-assets] 没有 *.manifest" >&2; exit 1; }

# 校验和只覆盖随附文件（镜像 + manifest）
( cd "$OUT_DIR" && sha256sum "${IMGS[@]##*/}" "${MANS[@]##*/}" ) > "$RELEASE_DIR/sha256sums"

: > "$LIST"
for f in "${IMGS[@]}" "${MANS[@]}" "$RELEASE_DIR/sha256sums" "$ROOT_DIR/config/packages.txt"; do
  printf '%s\n' "$f" >> "$LIST"
done

echo "[release-assets] 附件 $(wc -l < "$LIST") 个："
sed 's#.*/#  #' "$LIST"
