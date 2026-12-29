#!/usr/bin/env bash
# 阶段 1：解析版本 → 下载并校验 ImageBuilder 与 OpenClash 安装包 → 解包 → 写出 work/versions.env
#
# 可用环境变量覆盖：
#   INPUT_OPENWRT_VERSION / INPUT_OPENCLASH_VERSION / INPUT_ROOTFS_PARTSIZE  （workflow_dispatch 输入）
#   EVENT_NAME=schedule   → 版本号自动解析为 latest
#   WORK_DIR               → 工作目录，默认 <repo>/work
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
set -a; . "$ROOT_DIR/config/build.env"; set +a

WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
mkdir -p "$WORK_DIR"

log() { printf '[prepare] %s\n' "$*" >&2; }
die() { printf '[prepare] ERROR: %s\n' "$*" >&2; exit 1; }
# 有 GITHUB_TOKEN 就带上（提高 API 限额），没有就匿名请求
api() { if [ -n "${GITHUB_TOKEN:-}" ]; then curl -fsSL -H "Authorization: Bearer $GITHUB_TOKEN" "$1"; else curl -fsSL "$1"; fi; }

# ---------------- 1. 版本决议 ----------------
OWRT_VER="${INPUT_OPENWRT_VERSION:-}"
OC_VER="${INPUT_OPENCLASH_VERSION:-}"
if [ -z "$OWRT_VER" ]; then
  if [ "${EVENT_NAME:-}" = "schedule" ]; then OWRT_VER="latest"; else OWRT_VER="$OPENWRT_VERSION"; fi
fi
if [ -z "$OC_VER" ]; then
  if [ "${EVENT_NAME:-}" = "schedule" ]; then OC_VER="latest"; else OC_VER="$OPENCLASH_VERSION"; fi
fi
if [ -n "${INPUT_ROOTFS_PARTSIZE:-}" ]; then ROOTFS_PARTSIZE="$INPUT_ROOTFS_PARTSIZE"; fi

if [ "$OWRT_VER" = "latest" ]; then
  OWRT_VER="$(curl -fsSL https://downloads.openwrt.org/releases/ \
    | grep -oE '[0-9]+\.[0-9]+\.[0-9]+/' | tr -d '/' | sort -V | tail -1)"
  log "上游最新 OpenWrt → $OWRT_VER"
fi
[ -n "$OWRT_VER" ] || die "无法确定 OpenWrt 版本"

# ---------------- 2. ImageBuilder ----------------
TARGET_DASH="${TARGET//\//-}"
IB_BASE="https://downloads.openwrt.org/releases/${OWRT_VER}/targets/${TARGET}"
IB_FILE="openwrt-imagebuilder-${OWRT_VER}-${TARGET_DASH}.Linux-x86_64.tar.zst"
IB_DIR="$WORK_DIR/openwrt-imagebuilder-${OWRT_VER}-${TARGET_DASH}.Linux-x86_64"

if [ -f "$WORK_DIR/$IB_FILE" ]; then
  log "复用已下载的 $IB_FILE"
else
  log "下载 $IB_FILE"
  curl -fL --retry 3 -m 600 -o "$WORK_DIR/$IB_FILE" "$IB_BASE/$IB_FILE" || die "ImageBuilder 下载失败"
fi

log "校验 ImageBuilder sha256（对照官方 sha256sums）"
curl -fsSL -o "$WORK_DIR/sha256sums" "$IB_BASE/sha256sums" || die "取 sha256sums 失败"
( cd "$WORK_DIR" && grep -F " *$IB_FILE" sha256sums > ib.sha256 && [ -s ib.sha256 ] && sha256sum -c ib.sha256 ) \
  || die "ImageBuilder 校验失败 —— 下载损坏或上游校验和变动"

if [ ! -d "$IB_DIR" ]; then
  log "解包 ImageBuilder"
  tar --use-compress-program=unzstd -xf "$WORK_DIR/$IB_FILE" -C "$WORK_DIR"
fi
mkdir -p "$IB_DIR/tmp"   # tarball 不自带 tmp/，make 需要可写

# ---------------- 3. OpenClash apk ----------------
if [ "$OC_VER" = "latest" ]; then
  OC_VER="$(api https://api.github.com/repos/vernesong/OpenClash/releases/latest \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["tag_name"].lstrip("v"))')"
  log "上游最新 OpenClash → $OC_VER"
fi
[ -n "$OC_VER" ] || die "无法确定 OpenClash 版本"

APK_NAME="luci-app-openclash-${OC_VER}.apk"
APK_PATH="$WORK_DIR/$APK_NAME"
if [ -f "$APK_PATH" ]; then
  log "复用已下载的 $APK_NAME"
else
  log "下载 $APK_NAME"
  curl -fL --retry 3 -m 600 -o "$APK_PATH" \
    "https://github.com/vernesong/OpenClash/releases/download/v${OC_VER}/${APK_NAME}" \
    || die "OpenClash ${OC_VER} 下载失败（该版本不存在？）"
fi
APK_SHA="$(sha256sum "$APK_PATH" | awk '{print $1}')"

UPSTREAM_SHA="$(api "https://api.github.com/repos/vernesong/OpenClash/releases/tags/v${OC_VER}" \
  | python3 -c 'import json,sys
d = json.load(sys.stdin); name = sys.argv[1]
for a in d.get("assets", []):
    if a.get("name") == name:
        print((a.get("digest") or "").replace("sha256:", "")); break
' "$APK_NAME" 2>/dev/null || true)"
if [ -n "$UPSTREAM_SHA" ] && [ "$UPSTREAM_SHA" != "$APK_SHA" ]; then
  die "OpenClash 包哈希与 GitHub 上报的 digest 不一致（$APK_SHA vs $UPSTREAM_SHA）"
fi

# 只有在「按 config 钉住版本」时才强制比对 pin；latest / 手动指定其它版本跳过
if [ "$OC_VER" = "$OPENCLASH_VERSION" ] && [ -n "${OPENCLASH_SHA256:-}" ]; then
  [ "$OPENCLASH_SHA256" = "$APK_SHA" ] \
    || die "OpenClash 包哈希与 config/build.env 的 OPENCLASH_SHA256 不一致 —— 上游可能重新发包，需人工确认"
fi
log "OpenClash apk sha256 = $APK_SHA"

cp -f "$APK_PATH" "$IB_DIR/packages/$APK_NAME"

# ---------------- 3b. 第三方 LuCI 主题 apk ----------------
# 清单在 config/theme-apks.txt（文件名|URL|sha256），哈希写死，对不上直接失败
THEME_LIST="$ROOT_DIR/config/theme-apks.txt"
THEME_DIR="$WORK_DIR/theme-apks"
mkdir -p "$THEME_DIR"
THEME_APKS=""
while IFS= read -r line || [ -n "$line" ]; do
  case "$line" in ''|'#'*) continue ;; esac
  IFS='|' read -r tf_name tf_url tf_sha <<< "$line"
  [ -n "$tf_name" ] && [ -n "$tf_url" ] && [ -n "$tf_sha" ] || die "theme-apks.txt 行格式不对: $line"
  if [ -f "$THEME_DIR/$tf_name" ]; then
    log "复用已下载的 $tf_name"
  else
    log "下载 $tf_name"
    curl -fL --retry 3 -m 300 -o "$THEME_DIR/$tf_name" "$tf_url" || die "主题包 $tf_name 下载失败"
  fi
  echo "$tf_sha  $tf_name" | ( cd "$THEME_DIR" && sha256sum -c - ) >/dev/null 2>&1 \
    || die "主题包 $tf_name 哈希不匹配（上游重新发包？确认后更新 config/theme-apks.txt）"
  cp -f "$THEME_DIR/$tf_name" "$IB_DIR/packages/$tf_name"
  THEME_APKS="$THEME_APKS $tf_name"
done < "$THEME_LIST"
THEME_APKS="${THEME_APKS# }"
[ -n "$THEME_APKS" ] || die "config/theme-apks.txt 没有解析出任何主题包"
log "主题包：$THEME_APKS"

# ---------------- 4. 落盘 versions.env ----------------
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
cat > "$WORK_DIR/versions.env" <<EOF
OWRT_VERSION=${OWRT_VER}
OC_VERSION=${OC_VER}
OC_APK=${APK_NAME}
OC_SHA256=${APK_SHA}
THEME_APKS='${THEME_APKS}'
IB_DIR=${IB_DIR}
OUT_DIR=${OUT_DIR}
ROOTFS_PARTSIZE=${ROOTFS_PARTSIZE}
EXTRA_IMAGE_NAME=${EXTRA_IMAGE_NAME}
TAG_BASE=v${OWRT_VER}-oc${OC_VER}
EOF

log "---------- versions.env ----------"
cat "$WORK_DIR/versions.env" >&2
if [ -n "${GITHUB_ENV:-}" ]; then cat "$WORK_DIR/versions.env" >> "$GITHUB_ENV"; fi
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  # 步骤输出（workflow 里 steps.<id>.outputs.* 用得到）
  {
    echo "owrt_version=${OWRT_VER}"
    echo "oc_version=${OC_VER}"
    echo "oc_sha256=${APK_SHA}"
    echo "tag_base=v${OWRT_VER}-oc${OC_VER}"
  } >> "$GITHUB_OUTPUT"
fi
log "prepare 完成"
