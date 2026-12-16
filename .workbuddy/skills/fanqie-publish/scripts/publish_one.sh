#!/usr/bin/env bash
# 兼容旧调用的薄封装：实际逻辑在 fq.sh publish。
# 用法: bash publish_one.sh <三位章号> <纯标题> <skill目录> [session] [mode] [ai]
set -u
N="$1"; TITLE="$2"; SKILL="$3"; SESSION="${4:-fanqie-publish}"
MODE="${5:-draft}"; AI="${6:-yes}"
SRC=$(ls "$SKILL"/../..//04_正文/卷二_朔京风云/第${N}章_*.md 2>/dev/null | head -1)
[ -z "$SRC" ] && SRC=$(ls "$(cd "$SKILL/../../.." && pwd)"/04_正文/卷二_朔京风云/第${N}章_*.md 2>/dev/null | head -1)
exec bash "$SKILL/scripts/fq.sh" publish "$N" "$TITLE" "$SRC" \
  --mode="$MODE" --ai="$AI" --session="$SESSION"
