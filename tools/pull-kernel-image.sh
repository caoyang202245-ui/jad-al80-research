#!/usr/bin/env bash
# 从设备直接读出运行中的内核镜像（不需要 root）。
# 用法: bash tools/pull-kernel-image.sh [输出目录]
set -euo pipefail

OUT="${1:-.}"
mkdir -p "$OUT"

echo "[1/4] 确认 build"
adb shell uname -r
adb shell getprop ro.build.display.id

echo "[2/4] 读 boot 分区"
if ! adb shell 'ls -l /dev/block/by-name/boot' 2>/dev/null; then
  echo "找不到 /dev/block/by-name/boot，试 by-name 其它路径：" >&2
  adb shell 'ls -l /dev/block/by-name/ | head -40' >&2
  exit 1
fi

adb exec-out 'dd if=/dev/block/by-name/boot bs=1M 2>/dev/null' > "$OUT/boot.img"
ls -l "$OUT/boot.img"
sha256sum "$OUT/boot.img"

echo "[3/4] 解出 gzip 内核 -> $OUT/Image"
python3 - "$OUT" <<'EOF'
import gzip, sys, pathlib
out = pathlib.Path(sys.argv[1])
d = (out / "boot.img").read_bytes()
i = d.find(b"ANDROID!")
if i < 0:
    raise SystemExit("boot.img 里没有 ANDROID! 魔数")
ks = int.from_bytes(d[i + 8:i + 12], "little")
raw = d[i + 0x1000:i + 0x1000 + ks]
img = gzip.decompress(raw)
(out / "Image").write_bytes(img)
j = img.find(b"Linux version")
print("kernel_size", ks, "Image", len(img))
print(img[j:j + 90].decode("latin1", "ignore"))
EOF
sha256sum "$OUT/Image"

echo "[4/4] 还原符号表（需要 vmlinux-to-elf）"
if command -v vmlinux-to-elf >/dev/null; then
  vmlinux-to-elf "$OUT/Image" "$OUT/vmlinux.elf"
  nm "$OUT/vmlinux.elf" > "$OUT/syms.txt"
  echo "符号数: $(wc -l < "$OUT/syms.txt")"
  echo "校验 target: python3 tools/check_target.py targets/jad-JAD-AL80_4.2.0.211/target.h $OUT/syms.txt"
else
  echo "缺 vmlinux-to-elf: uv tool install vmlinux-to-elf  或  pip install vmlinux-to-elf"
fi
