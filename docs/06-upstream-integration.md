# 与上游 LSPrivilege 的对接（2026-12-10）

上游 `ghostlock-app` 已迁移/改名为 **[LSPosed/LSPrivilege](https://github.com/LSPosed/LSPrivilege)**，架构也从「App + targets 目录」换成了 **profile 驱动**：

```
app/src/main/assets/kernel_profiles/<uname -r>.conf   ← HOCON，按内核 release 精确匹配
components: frontend(root_child) × backend(cve_2026_43499) × middleware(三选一)
middleware: tcp_zerocopy | select_stack | multicast_waiter
```

## 关键发现：`multicast_waiter` 就是我们缺的那条

上游 `component_catalog.hpp` 与 `5.15-template.conf` 里明确写着：

```
# 伪造多播对象路由（旧内核 / 5.15 使用）
multicast_waiter {
  waiter_off   = # 多播缓冲区中 waiter 的偏移
  buffer_size  = # 伪造缓冲区大小
  task_offset  = # 缓冲区中任务字段偏移
  lock_offset  = # 缓冲区中锁字段偏移
  compact_waiter = # 紧凑 waiter 布局标记
}
```

这是一条**不依赖 `SCHED_FIFO` 抢占**的载体：窗口由用户态用 `cntvct_el0` 定时（旧树 `slide.c` 里是 `SLIDE_MCAST_GAP_US=50`，载体是 `setsockopt(SOL_IP, MCAST_BLOCK_SOURCE=43, buf, 0x108)`）。
我们 12-06 那一夜打的是 `--escalate` 的 RT 分支，**MCAST 这条路没有系统跑过**——这解释了「为什么上游在 5.10/5.15 上能过、我们在 5.4.86 上 0 命中」。

## 用上游 extractor 跑我们的镜像（已做）

```sh
git clone --depth 1 https://github.com/LSPosed/LSPrivilege /tmp/lspriv
cd /tmp/lspriv/tools/extract_rs && cargo build --release
# 产物在 /tmp/lspriv/build/extract/release/lsprivilege-extract

lsprivilege-extract Image_211 --kallsyms syms_211.txt --format conf --out profile.conf
```

输出要点：

```
info: CVE-2026-43499 primitive present (remove_waiter@0x31086c still uses current)
info: 5.4.86-qgki-g25655b54fb05-dirty profile is an unverified candidate
warning: embedded BTF not found; struct offsets fall back to target.h defaults
warning: static multicast waiter_off derivation failed: kallsyms symbol
         "__sys_setsockopt" not unique: [] → keeping the proven 5.x constant
missing: 33 个 struct 字段（task_*, cred_*, waiter_*, struct_*）
```

自动建议的 route 就是 **`multicast_waiter`**：

```hocon
route { multicast_waiter { waiter_off = 96  buffer_size = 264  compact_waiter = 1 } }
offset { init_task = 54075008  init_cred = 54126128  empty_zero_page = 56266752
         selinux_enforcing = 56262656  selinux_blob_sizes = 46209324
         security_hook_heads = 46207672  slide_nfulnl_logger = 53062112
         slide_loggers_0_1 = 53094704  slide_boot_id = 56707876 }
```

完整输出：[`extractor/lsprivilege-211.conf`](extractor/lsprivilege-211.conf)（raw arm64 Image 直接喂进去的结果）、
[`extractor/extract-183.json`](extractor/extract-183.json)（对 `.183` boot.img 的结果，用于对照；注意 `.183` 的 boot.img 带 938,598 B 前缀，需要先切掉才能被识别）。

## 还缺什么才能跑

33 个 struct 字段全部为 `null`（这个 build 没有 BTF，extractor 对未登记 release 不做 family 推断）。其中一部分我们**已经从 target.h 反汇编验过**：

| 字段 | 值 | 来源 |
|---|---|---|
| `waiter_tree` / `waiter_pi_tree` / `waiter_task` / `waiter_lock` | `0x00` / `0x18` / `0x30` / `0x38` | `docs/02`，`rt_mutex_waiter` 88 字节布局 |
| `task.comm` | `0x7d0` | `init_task` 字节里读到 `"swapper"` |
| `cred.security` | `0x78` | target.h（`selinux_state` blob 落点） |
| `cred.cap_effective` / `cap_permitted` | `0x38` / `0x30` | target.h |

剩余（`task.pi_lock/pi_waiters/pi_top_task/pi_blocked_on/prio/normal_prio/tgid/tasks/real_cred/cred/atomic_flags/seccomp`、`cred.copy_size/usage_*`、`struct_mm_struct/page/slab_cache`）需要按 `kmem_cache_alloc` / `pi_*` 调用点反推——这是接下来 1–2 小时的工作，`vmlinux_211.elf` 足够做。

## 为什么这条路值得走

1. **不需要 RT**：MCAST 载体把窗口放在用户态可控的定时里，正好绕开 `CAP_SYS_NICE`。
2. **不需要等上游**：profile 是我们自己产出的，可以先用调试页「加载其他内置配置」手动加载。
3. **顺带就是 PR 内容**：字段补齐后，`<uname -r>.conf` + `index.conf` 登记 就能提 PR。

## 上游对新账号的限制（记录）

2026-12-10 用当天新注册的 GitHub 账号：

```
$ gh issue create -R LSPosed/LSPrivilege ...
GraphQL: could not be created. Interactions on this repository have been restricted from new users.

$ gh api graphql → createDiscussion
FORBIDDEN: does not have the correct permissions to execute CreateDiscussion
```

Issue / Discussion / 评论都挡住（仓库开了 interaction limit）。因此内容先落在本仓库，账号有历史后再发；或者走酷安 / XDA 等他自己能发的渠道。
