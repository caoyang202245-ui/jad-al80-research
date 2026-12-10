# 已排除的路线（附指令级证据）

这一节存在的意义：**让别人不必重踩**。每条都给了判定依据，可以自己复核。

## 1. CVE-2026-98260（POSIX CPU timer exec UAF）— 内核里没有这个 bug

这是 TimerRoot / SamTimer 系列（6.1 / 6.6 GKI）用的那条，也是「确定性、免竞态」的代表。

**为什么 5.4.86 上不成立**：该 CVE 的前提是 6.x 把定时器缓存的 task 改成了 `it_pid` + `pid_task()` 反查——任务被 `de_thread()` 回收后反查返回 `NULL`，代码跳去 `put_pid()` 退出，`cpu_timer.node` 留在已释放的队列里。

5.4 用的是 **task 指针 + 引用计数**：

```asm
posix_cpu_timer_del  @0xffffffc0103d486c
  ldr x19, [x0, #0xa0]        ; p = timer->it.cpu.task（创建时 get_task_struct 持有引用）
  ...
  ; 整个函数没有任何 pid_task() 调用
```

全内核 xref 扫描：`pid_task` 只出现在 `do_timer_create+0x2f4`，也就是**创建定时器时**取任务并加引用。节点不会悬空。

第二个前提（"清理晚于可失败操作"）也不存在：

```asm
flush_old_exec
  +0x358   bl exit_itimers         ; 清理在前
  +0x3e4   bl set_mm_exe_file      ; 可失败操作在后
```

`unshare_files` 更早（`__do_execve_file+0xa0`）。5.4 没有 `begin_new_exec`，也没有 `exec_task_namespaces` —— **已经是修复后的形状**。

> 补常量、补偏移都没用，得先有 bug。

## 2. CVE-2026-43500（RxRPC 页缓存写）— 没编译

`CONFIG_AF_RXRPC` 未启用，`syms_211.txt` 里没有任何 `rxrpc_*` 符号。不适用。

## 3. CVE-2026-46300（Fragnesia / xfrm ESP-in-TCP）— 权限不够

需要 `CAP_NET_ADMIN` 建 xfrm state，SELinux 直接拒绝（`avc: denied { netadmin }`）。shell 域拿不到。

## 4. HiSuite 代理进程 — 只是普通 app

```
dumpsys package com.huawei.hisuite → userId=10032
```

不是共享 system uid，默认都不在跑。它的文件传输是用户态白名单（这就是为什么 `adb pull /proc/kallsyms` 返回 `status=2`）。拿不到 `CAP_SYS_NICE`，也写不了 tracefs 的 `events/*/enable`：

```
shell 能写  /sys/kernel/debug/tracing/tracing_on
shell 不能写 /sys/kernel/debug/tracing/events/kmem/.../enable   → Permission denied
```

「借一个 root 进程当第一跳」这条不成立。

## 5. 官方 / 服务器降级到 `.183` — ARB 闸门

详见 `docs/00-device.md` 的实测表。一句话：华为只授权「重装当前 104.2.0.211」，`BASE_VERLIST` 里没有 104.2 基线。

## 6. EDL 9008（拆机短接）— 缺签名 firehose

绕开所有校验的唯一硬手段，但华为 SD888 需要**签名**的 `prog_firehose_ddr.elf`，没有公开渠道。付费服务通常也只是「刷官方整包救砖」，刷不了改过的 boot（AVB 校验 + 签名链）。

## 7. 其他顺手排掉的

| CVE / 方向 | 排除原因 |
|---|---|
| CVE-2026-99491（HID wacom `touch_input` UAF） | 需 Wacom 触摸设备；且 `wacom_intuos_pad` / `wacom_remove_shared_data` 在 `syms_211.txt` 里不存在（未编译进内核） |
| `/sys/kernel/btf` | 不存在 |
| `/proc/kallsyms` | shell 读被拒（`kptr_restrict`） |
| CVE-2026-95406（KVM nvhe iommu UAF） | 需要 System 级执行权限，起点不符 |
