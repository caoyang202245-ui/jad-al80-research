# JAD-AL80 (P50 Pro / SD888) · HarmonyOS 4.2.0.211 · temporary-root research

A one-line summary: **`CVE-2026-43499` is present in this kernel and the target offsets are correct — we are blocked on one thing only: the 50 µs window needs `SCHED_FIFO/99`, and the `shell` domain has no `CAP_SYS_NICE`.**

Full write-up (Chinese): [README.md](README.md) · device facts: [docs/00](docs/00-device.md) · target: [docs/02](docs/02-target-profile.md) · the wall: [docs/03](docs/03-43499-rt-wall.md) · dead ends: [docs/04](docs/04-negative-results.md).

## Why publish

To stop other people from re-walking the eight hours we already spent, and to ask for the one missing piece.

## Verified facts (all measured on the device, no assumptions)

| Item | Value |
|---|---|
| Device | HUAWEI **JAD-AL80** (P50 Pro, Snapdragon 888), bootloader **locked**, AVB on |
| OS | HarmonyOS 4.2.0.211 (`C00E182R5P7`), Android 12 / API 31 base |
| Kernel | `5.4.86-qgki-g25655b54fb05-dirty`, built **2026-09-21 19:27:15 CST** |
| Kernel image | read out of the device's `boot` partition — 56,259,072 B, sha256 `6bc8363d…b1882` |
| Symbols | 219,449 (restored with `vmlinux-to-elf`) |
| `CVE-2026-43499` | **present** — `remove_waiter` disassembly matched line by line |
| `.211` target profile | **29/29 addresses resolve, 0 fail** (`tools/check_target.py`) |
| KASLR / read primitive | `boot_id` `ctl_table.data` redirect (`random_table+0x100`) |
| Write primitive | `rb_erase` secondary store → leaf zero-write |
| Hits after 50+ attempts | **0** |

### Kirin and Snapdragon share one kernel image

Verified independently on `.183`: JAD-AL00 (Kirin 9000) vs JAD-AL80 (SD888) —

```
220,616 symbols each; 220,611 common; 220,509 identical addresses (99%)
102 differences, all .str.* string constants (offset <= 0xAA)
remove_waiter: SD888 0xffffffc01039086c / KIRIN 0xffffffc01039086c   (same)
```

That is why the public JAD-AL00 `.211` profile drops straight onto AL80.

## The wall

```
adb shell → uid 2000 (shell), no CAP_SYS_NICE
  sched_setscheduler(SCHED_FIFO) → EPERM
  sched_setattr(SCHED_FIFO)      → EPERM
→ CFS fallback → millisecond jitter vs a 50 µs window → two orders of magnitude short
```

and "get root once, then enable RT" is a circular dependency: the first hit already needs RT.

| run | attempts | hits |
|---|---|---|
| original timing | 20 fired | **0** |
| 602 s wait | 20 fired | **0** |
| owner `nice=19` | 9 fired | **0** |

Every single one: `fired=1` → timeout. Not "close".

## Dead ends (with instruction-level evidence, so nobody repeats them)

| Route | Why it is dead |
|---|---|
| `CVE-2026-98260` (what TimerRoot/SamTimer use on 6.1/6.6) | 5.4 caches a **task pointer + refcount**, not `it_pid` + `pid_task()`; `posix_cpu_timer_del` starts with `ldr x19,[x0,#0xa0]` and has no `pid_task()` call, and `flush_old_exec` already runs `exit_itimers` before the failable op |
| `CVE-2026-43500` (RxRPC) | `CONFIG_AF_RXRPC` not enabled |
| `CVE-2026-46300` (Fragnesia / xfrm) | needs `CAP_NET_ADMIN`, SELinux denies |
| HiSuite agent | `userId=10032`, plain app, cannot reach `CAP_SYS_NICE` |
| Official downgrade to `.183` | ARB gate: server only authorizes reinstall of `104.2.0.211`; `ota-target-check` → `offered components=0` |
| EDL 9008 | needs a Huawei-signed firehose; none public |

Still untested and cheap: **SD-card `dload` local version check** (independent of the server).

## What we need

1. **An execution context that holds `CAP_SYS_NICE`** — `audioserver` (1041) / `surfaceflinger` (1000) run `SCHED_FIFO` threads. Any injection or protocol surface that lets code run there closes this issue instantly.
2. **A non-race, deterministic primitive alive in 5.4.86** — anything fixed after 2026-09-21. Current best candidate: `CVE-2026-98432` (`ireq_opt` UAF, kmalloc-96 spray, built-in KASLR leak, fully reachable from `shell`). See [docs/05](docs/05-next-candidates.md).
3. **Someone to reproduce `--verify-all`** on any JAD-AL80 / `.211` — no root needed; panic only reboots.

## Binary artifacts: [Releases](../../releases/tag/fw-4.2.0.211)

Kernel images and symbol tables are **kept out of git history** (100 MiB per-file hard limit, and 575 MiB of binaries would bloat every clone forever). They ship as release assets instead: `Image_211`, `Image_183`, `al00_kernel.Image`, matching `vmlinux_*.elf` and `syms_*.txt`, plus `boot.img` / `boot_183.img` (Huawei-wrapped — `ANDROID!` sits at offset 938,598, so feed it the sliced view, not the raw file). sha256 per file is on the release page.

## Nothing copyrighted is redistributed

No full firmware (`UPDATE.APP` 6.8 GiB / `update_full_base.zip` 5.3 GiB) — those exceed the 2 GiB release-asset limit and are vendor property. Only artifacts extracted by the device owner from their own device and their own purchased firmware package are published, for interoperability research.

## Credits

[LSPosed/LSPrivilege (ghostlock-app)](https://github.com/LSPosed/LSPrivilege) for the exploit and the `targets/<name>/target.h` convention · [NanoTurtle1145/cve-2026-98260-uaf](https://github.com/NanoTurtle1145/cve-2026-98260-uaf) for the 98260 boundary analysis · [rachamchen/cve-2026-99491-iqoo12-10.5-port](https://github.com/rachamchen/cve-2026-99491-iqoo12-10.5-port) for the "port = re-derive constants only" pattern.
