#!/usr/bin/env python3
"""核对 target.h 里的每个内核地址是否存在于该 build 的 kallsyms 里。

用法: python3 check_target.py <target.h> <syms.txt>

判定: 精确命中 symbol 起始地址 -> OK；
      落在某个 symbol + 偏移内 -> OK(off)，且在 0x40000 内算合理；
      否则 FAIL（说明这份 target 不是这个内核的）。
"""
import re
import sys


def load_syms(path):
    syms = {}
    for line in open(path, encoding="utf-8", errors="ignore"):
        p = line.split()
        if len(p) >= 3 and re.fullmatch(r"[0-9a-f]{16}", p[0]):
            syms[int(p[0], 16)] = p[2]
    return syms


def main():
    th_path, syms_path = sys.argv[1], sys.argv[2]
    syms = load_syms(syms_path)
    keys = sorted(syms)
    th = open(th_path, encoding="utf-8", errors="ignore").read()
    addrs = sorted({int(a, 16) for a in re.findall(r"0x(ffffff[0-9a-f]{10})", th)})
    ok = off = 0
    bad = []
    for v in addrs:
        if v in syms:
            ok += 1
            continue
        near = max((k for k in keys if k <= v and v - k < 0x40000), default=None)
        if near is not None:
            off += 1
            print(f"  off  {v:#x}  {syms[near]}+{v - near:#x}")
        else:
            bad.append(v)
            print(f"  FAIL {v:#x}  (no symbol within 0x40000)")
    print(f"\ntarget.h: {th_path}")
    print(f"kallsyms: {syms_path}  ({len(syms)} symbols)")
    print(f"addresses: {len(addrs)}  exact={ok}  sym+off={off}  fail={len(bad)}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
