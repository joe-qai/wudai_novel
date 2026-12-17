#!/usr/bin/env bash
# 番茄发布技能公共库 —— 被 fq.sh 等脚本 source，不单独执行。
# 依赖：source 前需设置 SESSION（会话名）与 BROWSER（wb-agent-browser 技能目录）。
# 账号/作品/路由均为《册上有名》（原《账比命硬》）项目固定口径。

FQ_ACCOUNT="北窗无雪"
FQ_BOOK_ID="7718329148204125208"
FQ_BOOK_URL="https://fanqienovel.com/main/writer/chapter-manage/${FQ_BOOK_ID}?type=1"
FQ_SHORT_URL="https://fanqienovel.com/main/writer/short-manage"
FQ_LOGIN_URL="https://fanqienovel.com/main/writer/book-manage"

# 浏览器命令封装（RR=普通命令，EE=从 stdin 读 JS，EV=单行 eval 取返回值）
RR(){ bash "$BROWSER/scripts/run.sh" --session "$SESSION" "$@"; }
EE(){ bash "$BROWSER/scripts/run.sh" --session "$SESSION" eval --stdin; }
EV(){ bash "$BROWSER/scripts/run.sh" --session "$SESSION" eval "$1" 2>/dev/null | tail -1 | tr -d '"'; }

# 打开前先关掉"离开页面/未保存"确认弹窗，避免 open 被拦截停在编辑页。
dismiss_leave_modal(){
  printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.offsetParent&&/^(确定|离开|确认|继续离开|保存并离开)$/.test(x.innerText.trim())); if(b){b.click();return "DISMISSED";} return "NO_MODAL"; })()' | EE >/dev/null 2>&1
}

# 判断是否已登录（页面文本含账号名，且无登录表单）。参数：可选 URL，默认书管页。
# 输出 YES/NO。
is_logged_in(){
  local url="${1:-$FQ_LOGIN_URL}"
  dismiss_leave_modal
  RR open "$url" >/dev/null 2>&1; sleep 2
  local hit
  hit=$(EV "document.body.innerText.includes('$FQ_ACCOUNT')?'YES':'NO'")
  [ "$hit" = "YES" ] && echo YES || echo NO
}

# 确保登录：
#   1) 已登录 -> 输出 LOGIN_OK，返回 0
#   2) 未登录且有 cookie 文件 -> 导入后复验
#   3) 仍未登录 -> 切扫码登录、截图二维码到 $QR_PATH、输出 WAIT_SCAN:<path> 并返回 2
#      （由 agent 把二维码呈现给用户，用户扫码后回复，再调 wait_scan 确认）
# 用法：ensure_login [cookie文件] [二维码输出路径]
ensure_login(){
  local cookie_file="${1:-}" ; local qr="${2:-$PWD/_fanqie_login_qr.png}"
  if [ "$(is_logged_in)" = "YES" ]; then echo "LOGIN_OK"; return 0; fi

  if [ -n "$cookie_file" ] && [ -f "$cookie_file" ]; then
    RR cookies set --curl "$cookie_file" --domain fanqienovel.com >/dev/null 2>&1
    sleep 1
    if [ "$(is_logged_in)" = "YES" ]; then echo "LOGIN_OK_COOKIE"; return 0; fi
  fi

  # 扫码兜底：打开登录页 -> 点"扫码登录" -> 截图二维码
  RR open "$FQ_LOGIN_URL" >/dev/null 2>&1; sleep 2
  printf '%s' '(() => { const e=Array.from(document.querySelectorAll("button,span,div,a")).find(x=>x.children.length===0&&/扫码登录|扫一扫|二维码登录/.test(x.innerText||"")); if(e){e.click();return "SCAN_TAB";} return "NO_SCAN_TAB"; })()' | EE >/dev/null 2>&1
  sleep 2
  RR screenshot "$qr" >/dev/null 2>&1
  echo "WAIT_SCAN:$qr"
  return 2
}

# 等待用户扫码完成：轮询检测账号名出现，最多 $1 秒（默认 180）。
wait_scan(){
  local max="${1:-180}"; local i=0
  while [ "$i" -lt "$max" ]; do
    if [ "$(EV "document.body.innerText.includes('$FQ_ACCOUNT')?'YES':'NO'")" = "YES" ]; then
      echo "SCAN_OK"; return 0
    fi
    sleep 5; i=$((i+5))
  done
  echo "SCAN_TIMEOUT"; return 3
}

# 核验某章是否已出现在章节列表。参数：三位章号。输出匹配行或 NOT_FOUND。
verify_chapter(){
  local n="$1"
  RR open "$FQ_BOOK_URL" >/dev/null 2>&1; sleep 2
  local row
  row=$(printf '%s' "(() => { const rs=Array.from(document.querySelectorAll('[role=row], tr')).map(r=>r.innerText.replace(/\\s+/g,' ').trim()); return rs.find(x=>/第0*${n}章/.test(x))||'NOT_FOUND'; })()" | EE 2>/dev/null | tr -d '"')
  echo "$row"
}

# 生成纯正文 txt + 注入 js（章节用）。参数：源文件md 三位章号 纯标题
# 产出：<cwd>/发布稿_第NNN章_标题_番茄纯正文.txt 与 $SKILL/tmp/paste_NNN.js
make_body(){
  local src="$1" n="$2" title="$3"
  mkdir -p "$SKILL/tmp"
  python "$SKILL/scripts/make_paste_js.py" "$src" "$SKILL/tmp/paste_${n}.js" | tail -1
}
