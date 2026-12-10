# `.211` target profile：29 个内核地址全部吻合

## 校验结果

```
$ python3 tools/check_target.py targets/jad-JAD-AL80_4.2.0.211/target.h syms_211.txt

  off  0xffffffc01349ac10  random_table+0x100
  off  0xffffffc01349ac18  random_table+0x108
  off  0xffffffc01349ac50  random_table+0x140
  off  0xffffffc01349ac58  random_table+0x148
  off  0xffffffc013628002  selinux_state+0x2
  off  0xffffffc013628c00  selinux_state+0xc00
  off  0xffffffc013628f02  selinux_state+0xf02
  off  0xffffffc013628f20  selinux_state+0xf20

kallsyms: syms_211.txt  (219449 symbols)
addresses: 29  exact=21  sym+off=8  fail=0
```

`fail=0`。21 个是精确的符号起始地址，8 个是刻意的**符号内偏移**（`random_table[]` 第 4/5 项、`selinux_state` 页内的 linker padding）。

## 关键地址（image 链接时地址，运行时 + KASLR slide）

| 常量 | 地址 | 对应符号 |
|---|---|---|
| `KIMAGE_TEXT_BASE` | `0xffffffc010080000` | `_text` |
| `KIMAGE_STEXT_LINK` | `0xffffffc010081000` | `_stext` |
| `SLIDE_INIT_TASK_IMAGE` | `0xffffffc013411e80` | `init_task` |
| `SLIDE_INIT_CRED_IMAGE` | `0xffffffc01341e630` | `init_cred` |
| `SLIDE_RANDOM_BOOT_ID_DATA_IMAGE` | `0xffffffc013694b24` | `sysctl_bootid` |
| `SLIDE_BOOTID_CTL_ENTRY_IMAGE` | `0xffffffc01349ac10` | `random_table+0x100` |
| `SLIDE_SCHEDULE_IMAGE` | `0xffffffc011b9d678` | `__schedule` |
| `SLIDE_DO_FUTEX_IMAGE` | `0xffffffc0103dce3c` | `do_futex` |
| `SLIDE_SYS_FUTEX_IMAGE` | `0xffffffc0103e06cc` | `__arm64_sys_futex` |
| `SLIDE_RUNQUEUES_IMAGE` | `0xffffffc012f82480` | `runqueues` |
| `SLIDE_PER_CPU_OFFSET_IMAGE` | `0xffffffc01331fbd0` | `__per_cpu_offset` |
| `SLIDE_SELINUX_STATE_INITIALIZED_IMAGE` | `0xffffffc013628002` | `selinux_state+0x2` |
| `SLIDE_PANIC_ON_OOPS_IMAGE` | `0xffffffc013417320` | `panic_on_oops` |
| `SLIDE_SIG_ENFORCE_IMAGE` | `0xffffffc01342e0d8` | `sig_enforce` |
| `SLIDE_MODULES_DISABLED_IMAGE` | `0xffffffc0136634dc` | `modules_disabled` |

完整 32 个常量见 `targets/jad-JAD-AL80_4.2.0.211/profile.json`。

## 为什么 AL00 的 `.211` profile 能用在 AL80 上

在 `.183` 上做过逐符号比对（见 `docs/00`）：麒麟 9000 与骁龙 888 的内核镜像**是同一份**，220,616 个符号里 220,509 个地址完全相同，102 个差异全是 `.str.*` 字符串常量。`.211` 的 AL00 profile 与本机 `syms_211.txt` 的核对结果（0 fail）与这个结论一致。

⚠️ 但**不能**推广到其他版本号：`4.2.0.183` 与 `4.2.0.211` 的符号表有实质差异（`docs/00` 的两个 build 时间不同、`kernel.elf` 大小不同），换 build 必须重跑 `check_target.py`。

## 用完记得 restore

`boot_id` 的 `ctl_table.data` 被改过之后，即使进程退出也不会自己恢复。崩溃/重启前先备份：

```bash
# 一次成功的 verify 之后必须 restore，否则下一次 verify-read 会读到脏数据（很可能直接 panic）
adb shell /data/local/tmp/e --restore-bootid
```

历史备注：早期在设备上出现过「`.211` target 一上来 `--verify-read` 就 panic（uptime 归零）」的现象，事后复核更可能是**上一轮没有 restore**，而不是 profile 错——地址层面 fail=0。这一点需要有人复现确认（见 README「需要什么」第 3 条）。
