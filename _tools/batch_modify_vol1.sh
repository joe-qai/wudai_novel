#!/usr/bin/env bash
# 批量改卷一卷一 001—030 的正文+标题（2026-12-17 第一人称改造同步线上）
# 用法：bash _tools/batch_modify_vol1.sh [起始章] [结束章]
set -u
START="${1:-1}"; END="${2:-30}"
ROOT="/e/wudai_novel"
LOG="$ROOT/_modify_vol1.log"
: > "$LOG"
ok=0; fail=0; failed=""

for i in $(seq "$START" "$END"); do
  n=$(printf '%03d' "$i")
  src=$(ls "$ROOT"/04_正文/卷一_寒石城/第${n}章_*.md 2>/dev/null | head -1)
  if [ -z "$src" ]; then
    echo "[$n] SKIP 无文件" | tee -a "$LOG"; fail=$((fail+1)); failed="$failed $n"; continue
  fi
  title=$(head -1 "$src" | sed 's/^# 第[0-9]*章 *//')
  echo "===== [$n] $title =====" | tee -a "$LOG"
  out=$(bash "$ROOT/_tools/fq_modify_bt.sh" "$n" "$src" --ai=yes --retry=2 --session=fanqie-0117 2>&1)
  echo "$out" | tee -a "$LOG"
  if printf '%s' "$out" | grep -q "\[bt $n\] OK"; then
    ok=$((ok+1)); echo "[$n] ✓" | tee -a "$LOG"
  else
    fail=$((fail+1)); failed="$failed $n"; echo "[$n] ✗" | tee -a "$LOG"
  fi
  sleep 2
done

echo "" | tee -a "$LOG"
echo "===== 汇总：成功 $ok / 失败 $fail =====" | tee -a "$LOG"
[ -n "$failed" ] && echo "失败章号:$failed" | tee -a "$LOG"
