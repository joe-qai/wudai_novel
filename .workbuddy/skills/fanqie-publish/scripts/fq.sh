#!/usr/bin/env bash
# 番茄发布技能统一 driver —— 覆盖：登录(扫码兜底)/单章/批量/草稿/改已发布正文/短故事/失败重试。
# 依赖：wb-agent-browser 技能；source lib.sh。
#
# 用法（子命令）：
#   login [cookie文件]                          确保登录，未登录则扫码并输出二维码路径
#   wait-scan [秒数]                            等待用户扫码完成（默认180s）
#   publish <章号> <标题> <源md> [opts]         单章：发布或存草稿、AI可选、失败重试
#   batch   <起章> <止章> [opts]                批量（章号三位，从 04_正文/卷二 自动取文件）
#   modify  <章号> <源md> [opts]                改已发布章节正文
#   short   <故事名> <源md> [opts]              短故事通道（发布或草稿）
#
# opts（可任意顺序）：
#   --mode=publish|draft    发布 or 存草稿。默认 publish（通常由 SKILL 按用户措辞判定后显式传入）
#   --ai=yes|no             是否使用AI声明。默认 yes（本项目默认口径）
#   --retry=N               单章失败重试次数，默认 2
#   --session=NAME          浏览器会话名，默认 fanqie-publish
#   --browser=DIR           wb-agent-browser 目录，默认 ~/.workbuddy/skills/wb-agent-browser
set -u

SKILL="$(cd "$(dirname "$0")/.." && pwd)"
# 项目根目录 = 技能目录上三级（<项目>/.workbuddy/skills/fanqie-publish -> <项目>）
PROJECT_ROOT="${FQ_PROJECT_ROOT:-$(cd "$SKILL/../../.." && pwd)}"
CMD="${1:-}"; shift || true
MODE="draft"; AI="yes"; RETRY=2; SESSION="fanqie-publish"
BROWSER="$HOME/.workbuddy/skills/wb-agent-browser"
POS=()
ARGS=("$@"); i=0
while [ "$i" -lt "${#ARGS[@]}" ]; do
  a="${ARGS[$i]}"
  case "$a" in
    --mode=*) MODE="${a#--mode=}";;
    --ai=*)   AI="${a#--ai=}";;
    --retry=*) RETRY="${a#--retry=}";;
    --session=*) SESSION="${a#--session=}";;
    --browser=*) BROWSER="${a#--browser=}";;
    --mode|--ai|--retry|--session|--browser)
      # 支持 "--session NAME" 空格形式
      key="${a#--}"; i=$((i+1)); val="${ARGS[$i]:-}"
      case "$key" in mode) MODE="$val";; ai) AI="$val";; retry) RETRY="$val";; session) SESSION="$val";; browser) BROWSER="$val";; esac;;
    *) POS+=("$a");;
  esac
  i=$((i+1))
done
set -- "${POS[@]:-}"
source "$SKILL/scripts/lib.sh"

AI_ZH="是"; [ "$AI" = "no" ] && AI_ZH="否"

# 临时 JS 目录：优先项目根（可写稳定），避免技能目录权限抖动导致写入失败却复用旧文件
TMPD="${FQ_TMP_DIR:-$PROJECT_ROOT/.fq_tmp}"
mkdir -p "$TMPD" 2>/dev/null
if ! ( : > "$TMPD/.probe" ) 2>/dev/null; then
  TMPD="${TMPDIR:-/tmp}/fq_tmp"; mkdir -p "$TMPD" 2>/dev/null
fi
rm -f "$TMPD/.probe" 2>/dev/null

# 写文件并校验（写失败立即中止，绝不复用旧内容）
write_checked(){
  local out="$1"; shift
  local tmpf="${out}.$$.tmp"
  "$@" > "$tmpf" 2>/dev/null || true
  if [ ! -s "$tmpf" ]; then rm -f "$tmpf"; echo "__WRITE_FAIL__"; return 1; fi
  mv -f "$tmpf" "$out" 2>/dev/null || { cp -f "$tmpf" "$out" 2>/dev/null && rm -f "$tmpf"; }
  [ -s "$out" ] || { echo "__WRITE_FAIL__"; return 1; }
  echo "$out"
}

# 生成 AI 目标值已替换的弹窗处理器
gen_drive(){
  local out="$TMPD/drive_${AI}.js"
  rm -f "$out" 2>/dev/null
  sed "s/__AI_TARGET__/${AI_ZH}/g" "$SKILL/scripts/pub_drive.js" > "$out.tmp" 2>/dev/null
  if [ ! -s "$out.tmp" ]; then echo "__WRITE_FAIL__"; return 1; fi
  mv -f "$out.tmp" "$out" 2>/dev/null || cp -f "$out.tmp" "$out"
  rm -f "$out.tmp" 2>/dev/null
  [ -s "$out" ] || { echo "__WRITE_FAIL__"; return 1; }
  echo "$out"
}

# 从源 md 直接生成 paste js（Python 去首行标题），返回 paste js 路径
prep_body(){
  local src="$1" tag="$2"
  local out="$TMPD/paste_${tag}.js"
  rm -f "$out" 2>/dev/null
  python "$SKILL/scripts/make_paste_js.py" "$src" "$out" --md >/dev/null 2>&1
  [ -s "$out" ] || { echo "__WRITE_FAIL__"; return 1; }
  echo "$out"
}

# 把正文注入 ProseMirror（支持章节与短故事，共用选择器）
inject_body(){
  local paste_js="$1"
  EE < "$paste_js" 2>/dev/null | tr -d '"'
}

# 若当前页有分类/辅助标签选择器，就按内容自动选（小说/短故事通用）；无则跳过
auto_category_if_present(){
  local name="$1" src="$2" tag="$3"
  local cnt
  cnt=$(EE < "$SKILL/scripts/list_categories.js" 2>/dev/null | grep -o '"count": [0-9]*' | grep -o '[0-9]*' | head -1)
  if [ -z "$cnt" ] || [ "$cnt" -le 0 ] 2>/dev/null; then echo "NO_CATEGORY_UI"; return 0; fi
  local js="$TMPD/autocat_${tag}.js"
  rm -f "$js" 2>/dev/null
  python "$SKILL/scripts/auto_category.py" "$name" "$src" "$js" >/dev/null 2>&1
  if [ ! -s "$js" ]; then echo "AUTOCAT_WRITE_FAIL"; return 0; fi
  EE < "$js" 2>/dev/null | tr -d '\n' | grep -oE '"(main|tags)":(\[[^]]*\]|"[^"]*")' | head -2 | tr '\n' ' '
}

# 清空编辑器现有正文（改已发布正文用）：全选+删除
clear_editor(){
  printf '%s' '(() => { const el=document.querySelector(".syl-editor-container .ProseMirror"); if(!el)return "NO_EDITOR"; el.focus(); document.execCommand("selectAll"); document.execCommand("delete"); return "CLEARED:"+(el.innerText.length); })()' | EE 2>/dev/null | tr -d '"'
}

# 弹窗循环：处理纠错/检测/错别字确认/发布设置，直到提交或跳出。返回 0=成功，1=中止
drive_dialogs(){
  local paste_tag="$1" tries="${2:-20}" i=0 res
  local drive; drive=$(gen_drive)
  case "$drive" in
    __WRITE_FAIL__) echo "ABORT:DRIVE_WRITE_FAIL"; return 1;;
  esac
  for i in $(seq 1 "$tries"); do
    res=$(EE < "$drive" 2>/dev/null | tr -d '"')
    case "$res" in
      IGNORE_TYPO|BASIC|TYPO_CONFIRM) sleep 1; continue;;
      SUBMIT_AI_*) echo "SUBMITTED($res)"; sleep 3; return 0;;
      *_ABORT) echo "ABORT:$res"; return 1;;
      NO_DIALOG)
        local u; u=$(EV "location.href")
        printf '%s' "$u" | grep -q 'chapter-manage\|short-manage' && { echo "JUMPED_BACK"; return 0; }
        sleep 1; continue;;
      *) sleep 1; continue;;
    esac
  done
  echo "DIALOG_TIMEOUT"; return 1
}

# ── 子命令实现 ──────────────────────────────────────────────
cmd_login(){
  local cookie="${1:-}"
  ensure_login "$cookie" "$PWD/_fanqie_login_qr.png"
}

cmd_wait_scan(){
  wait_scan "${1:-180}"
}

# 发布/草稿单章核心。参数：章号 标题 源md
do_publish_chapter(){
  local n="$1" title="$2" src="$3" attempt=0
  local paste_js; paste_js=$(prep_body "$src" "$n")
  case "$paste_js" in
    __WRITE_FAIL__) echo "[$n] FAIL paste_js write failed (tmp=$TMPD)"; return 1;;
  esac
  while [ "$attempt" -lt "$RETRY" ]; do
    attempt=$((attempt+1))
    echo "[$n] === attempt $attempt/$RETRY mode=$MODE ai=$AI_ZH ==="
    # 打开章管 -> 新建章节
    RR open "$FQ_BOOK_URL" >/dev/null 2>&1; sleep 1
    printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="新建章节"); if(b){b.click();return "OK";} return "NO"; })()' | EE >/dev/null 2>&1
    sleep 1
    local url; url=$(EV "location.href")
    printf '%s' "$url" | grep -q '/publish/' || { echo "[$n] FAIL open newchapter: $url"; continue; }
    # 填序号(三位)+纯标题+注入正文
    local fill="(() => { const ins=Array.from(document.querySelectorAll('input')); const num=ins.find(i=>i.getBoundingClientRect().width>0&&i.placeholder===''&&i.type==='text'&&i.getBoundingClientRect().x<400); const title=ins.find(i=>i.placeholder==='请输入标题'); function sv(el,v){const s=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(el),'value').set;s.call(el,v);el.dispatchEvent(new Event('input',{bubbles:true}));el.dispatchEvent(new Event('change',{bubbles:true}));} sv(num,'$n'); sv(title,'$title'); return num.value+'/'+title.value; })()"
    local fr; fr=$(printf '%s' "$fill" | EE 2>/dev/null | tr -d '"')
    local pr; pr=$(inject_body "$paste_js")
    echo "[$n] fill=$fr paste=$pr"
    # 防呆：正文未注入成功（PASTED 之外）一律不提交，避免发空章
    case "$pr" in
      *PASTED*) : ;;
      *) echo "[$n] FAIL body not injected: $pr"; continue;;
    esac
    sleep 1
    if [ "$MODE" = "draft" ]; then
      # 存草稿：点"存草稿"按钮，确认跳回章管
      printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="存草稿"); if(b){b.click();return "DRAFT_CLICKED";} return "NO_DRAFT_BTN"; })()' | EE 2>/dev/null | tr -d '"'
      sleep 2
      # 可能有确认弹窗
      printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>/^(确定|确认|保存)$/.test(x.innerText.trim()) && x.offsetParent); if(b){b.click();return "CONFIRMED";} return "NO_CONFIRM"; })()' | EE >/dev/null 2>&1
      sleep 2
      echo "[$n] draft saved"
      return 0
    fi
    # 发布：若本章编辑页有分类/辅助标签器则按内容自动选（小说/短故事通用），再下一步
    local cat; cat=$(auto_category_if_present "第${n}章 ${title}" "$src" "$n")
    [ -n "$cat" ] && echo "[$n] category=$cat"
    printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="下一步"&&!x.disabled); if(b){b.click();return "NEXT";} return "NO_NEXT"; })()' | EE >/dev/null 2>&1
    sleep 1
    local dr; dr=$(drive_dialogs "$n")
    echo "[$n] dialog=$dr"
    printf '%s' "$dr" | grep -qE 'SUBMITTED|JUMPED_BACK' && { echo "[$n] OK"; return 0; }
    echo "[$n] retry after failure..."
  done
  echo "[$n] FAILED after $RETRY attempts"; return 1
}

cmd_publish(){
  local n="$1" title="$2" src="$3"
  [ -f "$src" ] || { echo "源md不存在: $src"; return 1; }
  do_publish_chapter "$n" "$title" "$src"
}

# 批量：从 04_正文/卷二_朔京风云 按章号找文件，标题取文件首行
cmd_batch(){
  local start="$1" end="$2" n title src
  for n in $(seq -w "$start" "$end"); do
    n=$(printf '%03d' "$((10#$n))")
    # 在所有卷目录里找该章（不只卷二），用项目根推算路径
    src=$(ls "$PROJECT_ROOT"/04_正文/*/第${n}章_*.md 2>/dev/null | head -1)
    if [ -z "$src" ]; then echo "[$n] SKIP 文件不存在 (root=$PROJECT_ROOT)"; continue; fi
    title=$(head -1 "$src" | sed 's/^# 第[0-9]*章 *//')
    do_publish_chapter "$n" "$title" "$src"
  done
}

# 改已发布正文：章管页按章号找编辑链接 -> 打开 -> 清空 -> 注入 -> 下一步 -> 弹窗
cmd_modify(){
  local n="$1" src="$2" attempt=0
  [ -f "$src" ] || { echo "源md不存在: $src"; return 1; }
  local paste_js; paste_js=$(prep_body "$src" "m$n")
  case "$paste_js" in
    __WRITE_FAIL__) echo "[modify $n] FAIL paste_js write failed (tmp=$TMPD)"; return 1;;
  esac
  while [ "$attempt" -lt "$RETRY" ]; do
    attempt=$((attempt+1))
    echo "[modify $n] === attempt $attempt/$RETRY ==="
    RR open "$FQ_BOOK_URL" >/dev/null 2>&1; sleep 2
    local href
    href=$(printf '%s' "(() => { const r=Array.from(document.querySelectorAll('tr,[role=row]')).find(x=>/第0*${n}章/.test(x.innerText)); const a=r?.querySelector('a[href*=\"modifychapter\"]'); return a?a.getAttribute('href'):'NO'; })()" | EE 2>/dev/null | tr -d '"')
    if [ "$href" = "NO" ] || [ -z "$href" ]; then echo "[modify $n] 未找到编辑入口(可能不在已发布列表或已锁定)"; return 1; fi
    RR open "https://fanqienovel.com${href}" >/dev/null 2>&1; sleep 2
    local has; has=$(EV "!!document.querySelector('.syl-editor-container .ProseMirror')?'YES':'NO'")
    [ "$has" = "YES" ] || { echo "[modify $n] 编辑页无正文区"; continue; }
    echo "[modify $n] clear=$(clear_editor) paste=$(inject_body "$paste_js")"
    sleep 1
    printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="下一步"&&!x.disabled); if(b){b.click();return "NEXT";} return "NO_NEXT"; })()' | EE >/dev/null 2>&1
    sleep 1
    local dr; dr=$(drive_dialogs "m$n")
    echo "[modify $n] dialog=$dr"
    printf '%s' "$dr" | grep -qE 'SUBMITTED|JUMPED_BACK' && { echo "[modify $n] OK"; return 0; }
  done
  echo "[modify $n] FAILED"; return 1
}

# 短故事通道：short-manage -> 新建短故事 -> 填名称+正文+AI -> (草稿 or 发布分类/协议) -> 提交
cmd_short(){
  local name="$1" src="$2" attempt=0
  [ -f "$src" ] || { echo "源md不存在: $src"; return 1; }
  local paste_js; paste_js=$(prep_body "$src" "short")
  case "$paste_js" in
    __WRITE_FAIL__) echo "[short] FAIL paste_js write failed (tmp=$TMPD)"; return 1;;
  esac
  while [ "$attempt" -lt "$RETRY" ]; do
    attempt=$((attempt+1))
    echo "[short:$name] === attempt $attempt/$RETRY mode=$MODE ai=$AI_ZH ==="
    RR open "$FQ_SHORT_URL" >/dev/null 2>&1; sleep 2
    printf '%s' '(() => { const a=Array.from(document.querySelectorAll("a,button,span")).find(x=>x.children.length===0&&x.innerText.trim()==="新建短故事"); if(a){a.click();return "OK";} return "NO"; })()' | EE >/dev/null 2>&1
    sleep 2
    local url; url=$(EV "location.href")
    printf '%s' "$url" | grep -q 'publish-short' || { echo "[short] FAIL open: $url"; continue; }
    # 填故事名称 + 注入正文
    local fr; fr=$(printf '%s' "(() => { const ta=document.querySelector('textarea[placeholder=\"请输入短故事名称\"]'); if(!ta)return 'NO_NAME'; const s=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(ta),'value').set; s.call(ta,$(printf '%s' "$name" | python -c 'import sys,json;print(json.dumps(sys.stdin.read()))')); ta.dispatchEvent(new Event('input',{bubbles:true})); return 'NAME_OK'; })()" | EE 2>/dev/null | tr -d '"')
    local pr; pr=$(inject_body "$paste_js")
    echo "[short] name=$fr body=$pr"
    sleep 1
    # 设置"是否使用AI"单选（页面直接有，非弹窗）
    printf '%s' "(() => { const l=Array.from(document.querySelectorAll('label')).find(x=>x.innerText.trim()==='$AI_ZH'); if(l&&!l.classList.contains('arco-radio-checked'))l.click(); return '$AI_ZH'; })()" | EE >/dev/null 2>&1
    if [ "$MODE" = "draft" ]; then
      printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="存草稿"); if(b){b.click();return "DRAFT";} return "NO"; })()' | EE 2>/dev/null | tr -d '"'
      sleep 2
      echo "[short:$name] draft saved"
      return 0
    fi
    # 发布：自动选分类（动态抓取所有可选项后按内容匹配）-> 勾发布协议 -> 下一步 -> 弹窗
    local autocat_js="$TMPD/autocat_short.js"
    rm -f "$autocat_js" 2>/dev/null
    python "$SKILL/scripts/auto_category.py" "$name" "$src" "$autocat_js" >/dev/null 2>&1
    local catres=""
    if [ -s "$autocat_js" ]; then catres=$(EE < "$autocat_js" 2>/dev/null | tr -d '\n'); else catres="AUTOCAT_WRITE_FAIL"; fi
    echo "[short] auto-category: $(printf '%s' "$catres" | grep -oE '\"(main|tags)\":[^,}]+' | head -3 | tr '\n' ' ')"
    sleep 1
    printf '%s' '(() => { const l=Array.from(document.querySelectorAll("label,span")).find(x=>x.innerText.includes("我已阅读短故事发布事项")); if(l){const cb=l.querySelector("input[type=checkbox]")||l.previousElementSibling; if(cb&&!cb.checked)cb.click(); return "AGREED";} return "NO_AGREE"; })()' | EE 2>/dev/null | tr -d '"'
    printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="下一步"&&!x.disabled); if(b){b.click();return "NEXT";} return "NO_NEXT"; })()' | EE >/dev/null 2>&1
    sleep 1
    local dr; dr=$(drive_dialogs "short")
    echo "[short:$name] dialog=$dr"
    printf '%s' "$dr" | grep -qE 'SUBMITTED|JUMPED_BACK' && { echo "[short:$name] OK"; return 0; }
  done
  echo "[short:$name] FAILED"; return 1
}

case "$CMD" in
  login)          cmd_login "${1:-}";;
  wait-scan)      cmd_wait_scan "${1:-180}";;
  publish)        cmd_publish "$1" "$2" "$3";;
  batch)          cmd_batch "$1" "$2";;
  modify)         cmd_modify "$1" "$2";;
  short)          cmd_short "$1" "$2";;
  *) echo "未知子命令: $CMD"; echo "可用: login|wait-scan|publish|batch|modify|short"; exit 1;;
esac
