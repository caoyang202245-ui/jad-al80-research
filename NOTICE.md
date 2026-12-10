# NOTICE — 溯源与边界

## 这份研究做了什么

2026-12-05 夜 → 2026-12-06 凌晨，在一台自有的 HUAWEI JAD-AL80（P50 Pro / SD888 / HarmonyOS 4.2.0.211）上，
尝试在**不申请 BL 解锁、不降级、不拆机**的前提下取得临时 root。结果是：
漏洞成立、偏移全对、路径走完，**卡在调度优先级**这一层（详见 README 与 docs/03）。

仓库的目的是把已验证的事实和已排除的路线公开，减少重复劳动。

## 数据来源

| 内容 | 来源 |
|---|---|
| 内核地址与符号 | 设备 `boot` 分区读出的 `Image`，经 `vmlinux-to-elf` 还原（GPL 内核，地址属于事实性数据） |
| target 常量布局 | 沿用 [YuKongA/ghostlock-app](https://github.com/YuKongA/ghostlock-app) 的 `targets/<name>/target.h` 约定；数值全部用本机符号表重新核对 |
| 固件指纹（尺寸 / md5 / sha256） | 华为 CDN 下载的公开包，仅用于自检比对 |
| 98260 判定 | 参考 [NanoTurtle1145/cve-2026-98260-uaf](https://github.com/NanoTurtle1145/cve-2026-98260-uaf) 的机制说明，结论来自本机镜像的反汇编 |

## 许可

- `docs/`、`README.md`：CC BY 4.0
- `tools/`：MIT
- `targets/`：事实性数据（内核地址），随仓库以 MIT 提供；如与上游许可冲突，以上游为准

## 不含什么（有意为之）

- ❌ 固件包 / `UPDATE.APP` / `boot.img` / 内核镜像 / 符号表转储
  这些是华为的版权材料或体积过大，**不要提交进来**。需要时用 `tools/pull-kernel-image.sh` 从自有设备生成。
- ❌ 设备序列号、IMEI、账号信息、内网地址：已清理。
- ❌ 任何「一键工具」形态的发布包：本仓库只有研究材料与校验脚本。

## 风险声明

这类工作的失败模式是 **kernel panic / 自动重启**，不写任何分区，重启后恢复。
但**不要**把它和刷机搞混：任何涉及 `boot` / `init_boot` / `vbmeta` / `super` 的写入，在 BL 锁 + AVB 下都是硬砖路径，本仓库不涉及。

## 致谢

- `ghostlock` 上游作者与各移植作者（TimerRoot / SamTimer / 各机型 port）
- 反汇编判定所用的 `vmlinux-to-elf`、`capstone`
