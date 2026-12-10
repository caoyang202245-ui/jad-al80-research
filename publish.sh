#!/usr/bin/env bash
# 一键发布到 GitHub。首次运行前先跑一次：gh auth login
set -euo pipefail

REPO="${1:-jad-al80-research}"
OWNER="${2:-$(gh api user -q .login)}"

cd "$(dirname "$0")"

if ! gh auth status >/dev/null 2>&1; then
  echo "先登录：gh auth login   （或 export GH_TOKEN=ghp_xxx）" >&2
  exit 1
fi

gh repo create "$OWNER/$REPO" \
  --public \
  --description "HUAWEI JAD-AL80 (P50 Pro/SD888) HarmonyOS 4.2.0.211 — CVE-2026-43499 blocked on SCHED_FIFO; verified kernel offsets + dead ends" \
  --source . \
  --remote origin \
  --push

echo
echo "已发布: https://github.com/$OWNER/$REPO"
echo "记得在仓库设置里打开 Issues，并加上 topics:"
echo "  harmonyos p50-pro jad-al80 cve-2026-43499 kernel-exploit android-root"
