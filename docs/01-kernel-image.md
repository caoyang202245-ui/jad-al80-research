# 从设备取出真实内核镜像并还原符号表

不需要 root，不需要降级，不需要固件包。只要 `adb shell` 能用。

## 1. 确认 build

```bash
adb shell uname -r
# 5.4.86-qgki-g25655b54fb05-dirty
adb shell getprop ro.build.display.id
# 应含 104.2.0.211
```

如果不一致，本仓库的 target 偏移**不能**用。

## 2. 读 boot 分区

```bash
adb shell su -c id 2>/dev/null      # 无 root 时跳过
adb shell 'ls -l /dev/block/by-name/boot'
```

shell 用户对 `boot` 分区通常可读（`brw-r----- root:disk`，shell 属 `disk` 组时能读；不能读时见下方 fallback）。

```bash
adb exec-out 'dd if=/dev/block/by-name/boot bs=1M 2>/dev/null' > boot.img
sha256sum boot.img
```

本机实测值（用于自检）：

```
boot.img   100,663,296 B   sha256 10329130dffd74482dd6bbbcb3c2e714388b92f1825a264c27a6f9dbdf55ed22
```

### fallback（读不到分区时）

1. 用 `HiSuite-For-Linux` 的 `ota` 命令把 `.183` 包推到 `/data/update/HiSuiteOUC/`（会成功，只是不安装），
   里面带 `boot.img`——但那是 `.183` 的，不是 `.211` 的。
2. 或者等设备 OTA 缓存里出现完整包。

## 3. 从 boot.img 里取 gzip 内核

`boot.img` 是标准 Android boot image：`ANDROID!` 魔数 + `kernel_size`（`+8`，4 字节 LE）+ 载荷从 `+0x1000` 开始。

```bash
python3 - <<'EOF'
d = open('boot.img','rb').read()
i = d.find(b'ANDROID!')
ks = int.from_bytes(d[i+8:i+12],'little')
raw = d[i+0x1000:i+0x1000+ks]
import gzip
img = gzip.decompress(raw)
open('Image_211','wb').write(img)
print('kernel_size', ks, 'Image', len(img))
EOF
sha256sum Image_211
```

本机实测：

```
kernel_size 23,824,394   Image 56,259,072
sha256 6bc8363df5b4b96fca8041826a1a2e1d617eebfccedb8c49af119e19b9cb1882
```

## 4. 还原符号表

```bash
uv tool install vmlinux-to-elf        # 或 pip install vmlinux-to-elf
vmlinux-to-elf Image_211 vmlinux_211.elf      # 约 3m40s
nm vmlinux_211.elf > syms_211.txt
wc -l syms_211.txt                             # 219,449（去重后 225,174 行含 cfi_jt 别名）
```

产物：

| 文件 | 大小 | 用途 |
|---|---|---|
| `Image_211` | 56,259,072 B | 裸内核 Image，可直接反汇编 |
| `vmlinux_211.elf` | 69,488,503 B | 带符号的 ELF，`objdump -d` 可查任意函数 |
| `syms_211.txt` | 12 MB | 地址 → 符号，`check_target.py` 的输入 |

## 5. 为什么要自己取

网上所有 `JAD-AL80` 公开固件最高只到 `104.0.0.118`（HarmonyOS 4.0.0），**4.2 全版本没有公开包**。
设备自身就是我们唯一能拿到的 `.211` 真身——而且这一份是**跑着的那一份**，不是「应该是这样」。
