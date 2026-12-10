# 下一步：在 5.4.86 上找一条「免竞态」的确定性原语

## 为什么是这个方向

- `CVE-2026-43499` 在这台设备上**成立**，但每次都要赢一个 50µs 竞态，而 shell 拿不到 RT → 命中率 ≈ 0。
- TimerRoot 系列已经证明：**确定性（不需要竞态）**的原语在 6.1/6.6 上可以做到「10 秒一键 root」，而且移植成本 = 只补 per-build 常量。
- 我们的 build 日期是 **2026-09-21**。此后修复的、适用 5.4 的内核 CVE，理论上都还在这份镜像里。

**我们的优势**：手里有设备**真实**内核镜像 + 219,449 个符号，可以在**指令级**判定某个 CVE 在不在，不用像搬运那样「试到崩溃才知道」。

## 判定流程（可复用）

```
1. 拿到 CVE 的修复 commit（git.kernel.org / linux-cve-announce）
2. 判断该 commit 是否 backport 到 5.4.y，且修复时间 > 本镜像 build 时间
3. 在 vmlinux_211.elf 里定位相关函数，反汇编看「修复后的形态」是否已经存在
      修复前 → 候选（继续）
      已修复 → 划掉（把证据写进 docs/04）
4. 看可达性：从 shell（uid 2000）能否触达该代码路径
      syscall / socket / ioctl / procfs 可达 → 继续
      需要 HAL / 特定硬件 / CAP_* → 划掉
5. 看是否需要竞态：
      确定性（单线程单次必中、失败不 panic）→ 最优
      需要竞态 → 除非能同时解决调度问题，否则和 43499 一样的死法
6. 查是否自带 KASLR 泄露；没有的话能不能配我们已有的读原语（boot_id ctl_table）
```

## 候选清单

| CVE | 机制 | 判定 | 状态 |
|---|---|---|---|
| **CVE-2026-98432** | `ireq_opt`（`struct ip_options_rcu`）UAF：子 socket 销毁时 `inet_sock_destruct()` 裸 `kfree()`；24 字节 `IP_OPTIONS` 作喷射载体填满 `kmalloc-96`，可控内容；`ip_options_build()` 把可控字节搬进 SYNACK 选项区 → **自带 KASLR 泄露** | 符号在：`inet_sock_destruct @0xffffffc011926154`、`ip_options_build @0xffffffc0118dc678`。**待查**：5.4 的 `inet_sock_destruct` 是否已是 RCU 形态（`ip_options_rcu_free` 符号表里没有 → 可能内联，需要 objdump） | 🔍 **最优候选** |
| CVE-2026-98260 | posix timer exec UAF | **不在**（见 docs/04） | ❌ |
| CVE-2026-99491 | HID wacom UAF | 未编译进内核，且无硬件 | ❌ |
| CVE-2026-43500 / 46300 | rxrpc / xfrm | config 未开 / 需 `CAP_NET_ADMIN` | ❌ |
| 2026-09 之后其他 net / binder / futex 类 | — | 待筛查 | 🔍 |

### 为什么 98432 值得先看

1. **完全从 shell 可达**：`socket()` + `setsockopt(IP_OPTIONS)` + `connect()`，不需要任何权限。
2. **不需要竞态**：已有的公开笔记把它写成「网络侧输入 → 本地提权」的确定性链路（针对 5.10 GKI）。
3. **自带 KASLR 泄露**：读取 `ip_options_build` 复制进 SYNACK 的残留堆内容，直接换算 `_text`。
4. **喷射载体是自己造的 socket**：不依赖 slab 编排的运气（比 98260 的「trigger 确定、利用看运气」强）。

### 5.4 上的关键未知

`ip_options_rcu` 这套结构在 4.19/5.x 就存在，但 `inet_sock_destruct()` 里对 `inet_opt` 的释放**在什么年代**从裸 `kfree()` 变成 `kfree_rcu()` / RCU 延迟释放，需要看 5.4.86 的实际机器码：

```bash
objdump -d --start-address=0xffffffc011926154 --stop-address=0xffffffc011926400 vmlinux_211.elf
# 看 inet_opt 释放路径：是 kfree 还是 kfree_rcu / call_rcu
```

如果 5.4.86 已经是 RCU 释放形态 → 这条也划掉，继续筛下一条。

## 想请人帮忙的两件事

1. **有 5.4.y 分支经验的人**：2026-09 之后进 5.4.y 的本地提权 CVE 里，哪些是**确定性**的？给个 CVE 号就够，判定我们自己做。
2. **能跑 objdump 的人**：`inet_sock_destruct` 在 5.4.86 的释放形态（裸 `kfree` / `kfree_rcu` / `call_rcu` + 回调）。如果你手上有同 build 的镜像，直接贴反汇编片段。

## 一旦确定候选，移植路径

```
1. 在 Image_211 上定位：目标对象 kmem_cache / 喷射对象大小 / 写原语落点
2. 生成 target 常量（复用 GhostLock 的 targets/<name>/target.h 约定）
3. tools/check_target.py 校验（fail 必须为 0）
4. 先跑「只读」验证（本仓库 docs/02 的 --verify-read 路线），再跑写
5. 全程不改任何分区；panic 只重启
```
