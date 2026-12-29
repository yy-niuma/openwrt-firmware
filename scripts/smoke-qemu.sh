#!/usr/bin/env bash
# 阶段 4（可选）：把产物真的放进 QEMU 里跑一次，确认能启动、能识别 virtio 网卡、
# 并且注入的 uci-defaults 在真机首启时确实执行了。
#
# 说明：GitHub 托管 runner 没有 /dev/kvm，这里跑的是 TCG 纯软件模拟，慢但可用。
set -uo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/work}"
[ -f "$WORK_DIR/versions.env" ] && { set -a; . "$WORK_DIR/versions.env"; set +a; }
OUT_DIR="${OUT_DIR:-$WORK_DIR/out}"
BOOT_TIMEOUT="${BOOT_TIMEOUT:-420}"
QEMU="${QEMU:-qemu-system-x86_64}"
DISK="$WORK_DIR/smoke-disk.img"
LOG="$WORK_DIR/serial.log"

IMG_GZ="$(ls "$OUT_DIR"/*ext4-combined.img.gz 2>/dev/null | grep -v efi | head -1)"
[ -n "$IMG_GZ" ] || { echo "[smoke] 找不到 ext4-combined.img.gz" >&2; exit 1; }
command -v "$QEMU" >/dev/null || { echo "[smoke] 缺 $QEMU" >&2; exit 1; }

echo "[smoke] 解压 $IMG_GZ → $DISK"
gzip -dc "$IMG_GZ" > "$DISK"
ls -lh "$DISK"

# 与 QEMU 默认机型一致：i440fx + SeaBIOS 引导、virtio 磁盘 + virtio 网卡、串口输出
set +e
timeout "$BOOT_TIMEOUT" "$QEMU" \
  -m 512 -smp 2 \
  -drive file="$DISK",format=raw,if=virtio \
  -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
  -nographic -no-reboot > "$LOG" 2>&1
RC=$?
set -e
echo "[smoke] qemu 退出码 $RC（124 = 到时正常终止）"
echo "[smoke] 串口日志尾部："
tail -20 "$LOG" | sed 's/^/    /'

FAIL=0
chk() { if grep -qE "$1" "$LOG"; then printf '  ok   %s\n' "$2"; else printf '  FAIL %s\n' "$2"; FAIL=1; fi; }
echo "[smoke] 断言："
chk 'Linux version 6\.12\.'        '内核已启动（Linux 6.12）'
chk 'virtio_net|virtio-net'         '识别到 virtio 网卡驱动'
chk 'Please press Enter to activate this console' '用户态起来了（procd/console）'
chk 'openclash-build: custom defaults applied'    'uci-defaults 首启执行并留痕'

if [ "$FAIL" -ne 0 ]; then
  echo "[smoke] 结果：失败（完整日志见 $LOG）" >&2
  exit 1
fi
echo "[smoke] 结果：全部通过"
