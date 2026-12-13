# JAD-AL80 (P50 Pro / SD888) HarmonyOS 4.2.0.211 — 免 BL 锁临时 root 研究

**一句话**：内核 `5.4.86-qgki-g25655b54fb05-dirty` 上的 `CVE-2026-43499`（`rt_mutex` waiter UAF）本身**还在**，target 偏移也**全部对得上**，卡点只有一个——**抢那个 50µs 窗口需要 `SCHED_FIFO/99`，而 shell 域拿不到 `CAP_SYS_NICE`**。

> English summary: [README.en.md](README.en.md)

本仓库的目的不是发工具，是把已经验证过的事实、踩死的路、和缺的那一块摊开，让有对应条件的人能直接接手，不用重踩。

## 状态

| 项 | 状态 | 证据 |
|---|---|---|
| 设备真实内核镜像 | ✅ 已取得 | 从 boot 分区读出，`5.4.86-qgki-g25655b54fb05-dirty`，build `2026-09-21 19:27:15`，[docs/01](docs/01-kernel-image.md) |
| kallsyms / 符号表 | ✅ 219,449 个 | `vmlinux-to-elf`，[docs/01](docs/01-kernel-image.md) |
| `CVE-2026-43499` 是否在 | ✅ 在 | `remove_waiter` 机器码逐条核对，[docs/03](docs/03-43499-rt-wall.md) |
| 4.2.0.211 target 偏移 | ✅ 29/29 全部吻合 | `tools/check_target.py`，[docs/02](docs/02-target-profile.md) |
| 读 / 写原语 | ✅ 设计上成立 | `boot_id` ctl_table 指针重定向 + leaf 零写 |
| `--verify-all` 真机验证 | ⚠️ 未完成 | 需要有人复现，[docs/03](docs/03-43499-rt-wall.md) |
| 命中（拿到 uid 0） | ❌ 0 / 50+ | CFS 回退下 `fired=1` 全超时 |
| 官方降级到 `.183` | ❌ 闸门关闭 | ARB 只授权重装当前版本，[docs/00](docs/00-device.md) |
| 替代原语（免竞态） | 🔍 筛选中 | 98260 已排除，98432 待验，[docs/05](docs/05-next-candidates.md) |

## 唯一的墙

该 CVE 的利用要求 **waiter 线程以 `SCHED_FIFO/99` 在微秒级抢占 rt_mutex 持有者**，那 50µs 的窗口才有意义。

```
adb shell  →  uid 2000 (shell)，无 CAP_SYS_NICE
            →  sched_setscheduler(SCHED_FIFO) 必失败，只能 CFS 回退
            →  CFS 调度抖动毫秒级，比需要的窗口大两个数量级
```

而「先命中一次拿到 root，再把优先级开到 RT」是**循环依赖**：第一次命中本身就需要 RT。

实测（同一台设备、同一份 `.211` target）：

| 测试 | 尝试 | 命中 |
|---|---|---|
| `esc.log`（原版时序） | 20 | **0** |
| `esc3.log`（等满 602 秒） | 20 | **0** |
| `n19`（owner nice=19） | 9 | **0** |
| 零散轮次 | 十余次 | **0** |

**每一次都是 `fired=1` → 超时**：触发器打出去了，内核那边的 walk 挂住，不是「差一点」。

## 已经死掉的路（别再试）

| 路线 | 死因 |
|---|---|
| `CVE-2026-98260`（POSIX CPU timer UAF，即 TimerRoot 系列用的） | 5.4 用 **task 引用计数**而不是 `it_pid` + `pid_task()` 反查，节点不会悬空；`flush_old_exec` 里 `exit_itimers` 也排在可失败操作之前——**这个内核里没有这个 bug**。指令级证据见 [docs/04](docs/04-negative-results.md) |
| `CVE-2026-43500`（RxRPC 页缓存写） | 内核未编译 `CONFIG_AF_RXRPC` |
| `CVE-2026-46300`（Fragnesia / xfrm ESP-in-TCP） | 需 `CAP_NET_ADMIN`，SELinux 拒绝 |
| HiSuite 代理进程 | `userId=10032`，普通 app，非共享 system uid，拿不到第一个特权执行点 |
| 官方 / 服务器降级到 `.183` | ARB 闸门：服务端只授权「重装 104.2.0.211」，`ota-target-check` 返回 `offered components=0` |
| EDL 9008（拆机短接） | 需要华为签名的 firehose，无公开渠道 |

## 需要什么（这才是重点）

1. **一台能拿到 `CAP_SYS_NICE` 的执行环境**：`audioserver`(1041) / `surfaceflinger`(1000) 这类持 `CAP_SYS_NICE` 的进程，能让代码在它们里面跑（任意一个注入面 / 协议面）。有了这一步，`CVE-2026-43499` 直接成立。
2. **`5.4.86` 上还活着的「免竞态」确定性原语**：2026-09-21 之后修的、适用 5.4 的本地提权 CVE。`CVE-2026-98432`（`ireq_opt` UAF + kmalloc 喷射 + KASLR 泄露）是最优候选，需要有人一起做可达性判断——见 [docs/05](docs/05-next-candidates.md)。
3. **复现 `--verify-all`**：不需要 root，只需要一台 JAD-AL80 `.211`。四条原语（指针写 / leaf 零写 / 读 / restore）跑通，就能确认我们的 target 没问题、问题只在竞态。**崩溃会重启，不会砖。**

## 复现

```bash
# 0. 前提：设备是 JAD-AL80 / HarmonyOS 4.2.0.211 / 内核 5.4.86-qgki-g25655b54fb05-dirty
adb shell uname -r

# 1. 取设备真实内核镜像（不需要 root）
bash tools/pull-kernel-image.sh            # -> Image_211, sha256 见 docs/01

# 2. 校验 target 偏移是否属于这个 build
pip install vmlinux-to-elf                  # 或 uv tool install
vmlinux-to-elf Image_211 vmlinux_211.elf
nm vmlinux_211.elf > syms_211.txt
python3 tools/check_target.py targets/jad-JAD-AL80_4.2.0.211/target.h syms_211.txt
#    -> addresses: 29  exact=21  sym+off=8  fail=0

# 3. 跑原语验证（需要把 target.h 放进 GhostLock 的 exploit 树里编译）
adb push exploit /data/local/tmp/e && adb shell chmod 755 /data/local/tmp/e
adb shell /data/local/tmp/e --verify-all -l /data/local/tmp/e.log
```

## 二进制固件：[Releases](../../releases/tag/fw-4.2.0.211)

内核镜像和符号表**不进 git 历史**（单文件 100 MiB 硬限 + 会永久撑大每次 clone），改放 Release 资产，共 575 MiB：

| 文件 | 大小 | 说明 |
|---|---|---|
| `Image_211` | 53.6 MiB | **4.2.0.211 内核**，从设备 boot 分区直接读出 |
| `Image_183` / `al00_kernel.Image` | 53.6 MiB | 4.2.0.183（AL80 / AL00 麒麟版） |
| `vmlinux_211.elf` / `_183.elf` / `al00_kernel.elf` | 66.2 MiB | `vmlinux-to-elf` 还原，含符号 |
| `syms_211.txt` / `syms_183.txt` | 11.6 MiB | `nm -n` 导出，219k 行 |
| `boot.img` / `boot_183.img` | 96 MiB | 包内 boot 分区，**Huawei 封装**：`ANDROID!` 在偏移 938,598，直接用会被判成非法 boot image |

每个文件的 sha256 见该 release 的说明页。下载后先校验，再跑 `tools/check_target.py`。

## 本仓库不含什么

- ❌ 固件整包（`UPDATE.APP` 6.8 GiB、`update_full_base.zip` 5.3 GiB，华为版权）——超过 Release 2 GiB 单文件上限，只给 md5/sha256 和提取脚本
- ❌ 任何设备序列号、账号、内网地址（已清理）

## 上游对接（新）

上游 `ghostlock-app` 已改名 [LSPosed/LSPrivilege](https://github.com/LSPosed/LSPrivilege) 并改为 profile 驱动，其 middleware 里有一条 **`multicast_waiter`——不需要 RT 的载体**，正是本仓库卡点的可能解法。用上游 extractor 跑过本机镜像的结果、缺口和计划见 [docs/06](docs/06-upstream-integration.md)。

## 上游与致谢

- [YuKongA/ghostlock-app](https://github.com/YuKongA/ghostlock-app) — `CVE-2026-43499` 的 exploit 主体与 target 目录约定
- [NanoTurtle1145/cve-2026-98260-uaf](https://github.com/NanoTurtle1145/cve-2026-98260-uaf) — 98260 的触发/利用边界说明（我们据此判定 5.4 不受影响）
- [rachamchen/cve-2026-99491-iqoo12-10.5-port](https://github.com/rachamchen/cve-2026-99491-iqoo12-10.5-port) — 「换 build 只需补常量」的移植范式
- TimerRoot 系列（酷安 @Lefteris / `VinSon326`）— 免 BL 锁 + KernelSU late-load 的形态参考
