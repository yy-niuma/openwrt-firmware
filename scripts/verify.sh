#!/usr/bin/env bash
# 阶段 3：断言产物真的符合预期（包集合 / 注入文件 / 校验和），任一不过就退出非 0
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; . "$ROOT_DIR/config/build.env"; set +a
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
[ -f "$WORK_DIR/versions.env" ] && { set -a; . "$WORK_DIR/versions.env"; set +a; }
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"

FAIL=0
ok()   { printf '  ok   %s\n' "$*"; }
bad()  { printf '  FAIL %s\n' "$*"; FAIL=1; }

MANIFEST="$(ls "$OUT_DIR"/*.manifest 2>/dev/null | head -1)"
ROOTFS_TAR="$(ls "$OUT_DIR"/*rootfs.tar.gz 2>/dev/null | grep -v targz | head -1)"
IMG="$(ls "$OUT_DIR"/*ext4-combined.img.gz 2>/dev/null | grep -v efi | head -1)"

echo "[verify] manifest = ${MANIFEST:-MISSING}"
echo "[verify] rootfs   = ${ROOTFS_TAR:-MISSING}"
echo "[verify] image    = ${IMG:-MISSING}"
[ -n "$MANIFEST" ] && [ -n "$ROOTFS_TAR" ] && [ -n "$IMG" ] || { echo "[verify] 产物不全" >&2; exit 1; }

echo "[verify] 1) 包清单断言（config/verify-manifest.txt）"
SECTION=""
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in
    '[required]')  SECTION=required;  continue ;;
    '[forbidden]') SECTION=forbidden; continue ;;
    '')            continue ;;
    '#'*)          continue ;;
  esac
  pkg="${line%%[[:space:]]*}"
  [ -n "$pkg" ] || continue
  if [ "$SECTION" = required ]; then
    if grep -qE "^${pkg}([[:space:]]|$)" "$MANIFEST"; then ok "必需包 $pkg 在镜像里"; else bad "必需包 $pkg 不在镜像里"; fi
  else
    if grep -qE "^${pkg}([[:space:]]|$)" "$MANIFEST"; then bad "禁用包 $pkg 竟然在镜像里"; else ok "禁用包 $pkg 不在镜像里"; fi
  fi
done < "$ROOT_DIR/config/verify-manifest.txt"

echo "[verify] 2) 注入文件断言（files/ 是否真的进了 rootfs）"
# 先把 rootfs 清单落到文件再 grep —— 直接 `tar -tzf | grep -q` 会在 pipefail 下被 grep 提前退出引发的 SIGPIPE 误判
ROOTFS_LIST="$WORK_DIR/rootfs.list"
tar -tzf "$ROOTFS_TAR" > "$ROOTFS_LIST"
for p in './etc/uci-defaults/99-custom-defaults' './etc/init.d/openclash' './etc/openclash/Country.mmdb' './etc/config/openclash' './usr/share/openclash/openclash.sh'; do
  if grep -qxF "$p" "$ROOTFS_LIST"; then ok "rootfs 内含 $p"; else bad "rootfs 缺 $p"; fi
done
# 第三方主题：静态资源目录 + 各自的 uci-defaults 注册脚本（注册进 luci.themes，才能在下拉框里选）
for t in argon aurora vantage; do
  if grep -q "^\./www/luci-static/$t/" "$ROOTFS_LIST"; then ok "主题静态资源 /www/luci-static/$t 在 rootfs 里"; else bad "rootfs 缺 /www/luci-static/$t"; fi
  if grep -qxF "./etc/uci-defaults/30_luci-theme-$t" "$ROOTFS_LIST"; then ok "主题注册脚本 30_luci-theme-$t 在 rootfs 里"; else bad "rootfs 缺 30_luci-theme-$t"; fi
done
tar -xzOf "$ROOTFS_TAR" ./etc/banner > "$WORK_DIR/banner.txt" 2>/dev/null || true
if grep -q '云编译' "$WORK_DIR/banner.txt"; then
  ok "/etc/banner 已替换为自定义版本"
else
  bad "/etc/banner 未注入"
fi
tar -xzOf "$ROOTFS_TAR" ./etc/uci-defaults/99-custom-defaults > "$WORK_DIR/uci-defaults.txt" 2>/dev/null || true
if grep -q 'openclash-build' "$WORK_DIR/uci-defaults.txt"; then
  ok "uci-defaults 冒烟标记存在"
else
  bad "uci-defaults 内容不对"
fi

echo "[verify] 3) 校验和断言（sha256sums）"
if [ -f "$OUT_DIR/sha256sums" ]; then
  if ( cd "$OUT_DIR" && sha256sum -c sha256sums >/dev/null 2>&1 ); then ok "sha256sums 全部匹配"; else bad "sha256sums 校验失败"; fi
else
  bad "缺 sha256sums"
fi

echo "[verify] 4) 产物清单"
ls -lh "$OUT_DIR" | sed 's/^/    /'
echo "[verify] 已装包数：$(wc -l < "$MANIFEST")"

if [ "$FAIL" -ne 0 ]; then
  echo "[verify] 结果：失败" >&2
  exit 1
fi
echo "[verify] 结果：全部通过"
