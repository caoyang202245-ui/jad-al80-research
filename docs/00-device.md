# 设备与固件事实

全部为实测值，非推断。

## 设备

| 项 | 值 |
|---|---|
| 型号 | `JAD-AL80`（P50 Pro，骁龙 888 / SD888，国行） |
| 系统 | HarmonyOS 4.2.0.211（`C00E182R5P7`），Android 12 / API 31 底座 |
| 内核 | `5.4.86-qgki-g25655b54fb05-dirty` |
| 内核 build | `#1 SMP PREEMPT Mon Sep 21 19:27:15 CST 2026`（clang r383902b） |
| 安全补丁级别 | 2023-01-05（固件层面报的值，不代表内核 build 时间） |
| BL 状态 | 锁（华为不提供官方解锁） |
| AVB | 开 |
| adb 身份 | `shell`（uid 2000），无 `CAP_SYS_NICE` |

## 内核镜像

| 项 | 值 |
|---|---|
| 来源 | 设备 `boot` 分区直接读出（**不是**网上固件包） |
| 大小 | 56,259,072 B |
| sha256 | `6bc8363df5b4b96fca8041826a1a2e1d617eebfccedb8c49af119e19b9cb1882` |
| 外层容器 | Android boot image（`boot.img`，100,663,296 B，sha256 `10329130dffd74482dd6bbbcb3c2e714388b92f1825a264c27a6f9dbdf55ed22`） |
| kernel 载荷 | gzip，位于 `boot.img` 偏移 `0x1000`，长 23,824,394 B |

## 可用的公开固件（`.183`）

| 项 | 值 |
|---|---|
| 包 | `JAD-LGRP7-CHN 104.2.0.183`（`update_full_base.zip`） |
| 大小 | 5,701,786,682 B |
| md5 | `76FC8DCB6CCA5E2C8FE4A788EE81E323`（与华为 CDN 公布值一致） |
| 内含 `UPDATE.APP` | 7,292,123,572 B，md5 `2f8fe5e4d7f38d662f56a1c2e3439424` |
| 内核 | `5.4.86-qgki-g11b39b691e79-dirty`，build 2025-06-26 |
| 结构 | 62 个条目；`BOOT`@826118660、`RAMDISK`@926831208、`SUPER`@979331164、`PATCH`@7287336760、`KPATCH`@7287927120 |

### 麒麟 / 骁龙共用内核（实测）

同一版本号 `.183` 的 `JAD-AL00`（Kirin 9000）与 `JAD-AL80`（SD888）内核镜像：

```
A = AL80 .183   220,616 symbols
B = AL00 .183   220,616 symbols
共有 220,611，地址完全相同 220,509（99%）
差异 102 个，全部是 .str.* 字符串常量（偏移 ≤ 0xAA）
关键函数：remove_waiter  SD888 0xffffffc01039086c / KIRIN 0xffffffc01039086c（相同）
```

结论：**同一 HS 版本的不同 SoC 变体共用同一份内核镜像**。这也是为什么 `.211` 的 JAD-AL00 target 偏移能直接用在 AL80 上（见 `docs/02`）。

## 降级闸门（实测，均为 2026-12-06 的结果）

工具：`Hisuite-For-Linux`（原生 Linux 移植，CLI `HiSuitePort.Cli`）

| 检查 | 结果 |
|---|---|
| `search JAD-AL80` | 华为 CDN 清单最高 **104.2.0.183**，无 `.211` |
| `ota <code> <zip> --rollback` | 包已完整推到 `/data/update/HiSuiteOUC/`，但授权步骤报 `Huawei returned an empty authorization envelope`，未安装 |
| `ota-target-check` | `status=1, offered components=0, authorization present=False` |
| `ota-recovery-check` | 授权条目**只有当前版本**：`104.2.0.211`、CUST `104.2.0.182`、PRELOAD `104.0.0.7` |
| `archive-search JAD-AL80 104.2.0.211` | "Model listed, but no base package matches" |
| `ota-custom-check`（`RequestType=2, Rollback=true`） | `Huawei authorized different firmware from the custom selection` |

`BASE_PACKAGE_INFO` 里 `BASE_VERLIST` 为 `JADQ-BASE 104.0.0.1 / 103.1.0.1 / 103.0.0.1`、`JAD-LGRP 102.0.1`——**没有 104.2 基线**，这解释了为什么 `.211 → .183` 被版本校验挡下。

**结论**：官方/免拆路线降级概率 0。华为只授权「重装当前版本」。

未测：SD 卡 `dload` 的**本地**校验（与服务器无关）。这是唯一便宜且还没验过的闸门——如果有人手上有卡，值得一试。
