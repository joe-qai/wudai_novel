#!/usr/bin/env bash
# 把 Cookie 字符串逐条写入浏览器会话（--url 形式，path=/）
# 用法：bash _tools/set_cookies.sh <session> "<cookie字符串>"
set -u
SESSION="${1:-fanqie-0117}"
COOKIE="${2:-}"
RUN="$HOME/.workbuddy/skills/wb-agent-browser/scripts/run.sh"

ok=0; fail=0
IFS=';' read -ra PARTS <<< "$COOKIE"
for p in "${PARTS[@]}"; do
  # 去前后空白
  p="$(printf '%s' "$p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  [ -z "$p" ] && continue
  [[ "$p" != *=* ]] && continue
  name="${p%%=*}"
  value="${p#*=}"
  if bash "$RUN" --session "$SESSION" cookies set "$name" "$value" --url "https://fanqienovel.com/" >/dev/null 2>&1; then
    ok=$((ok+1))
  else
    fail=$((fail+1)); echo "FAIL: $name"
  fi
done
echo "写入成功 $ok 条，失败 $fail 条"
