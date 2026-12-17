#!/usr/bin/env bash
# 改已发布章节：正文 + 标题一同更新（卷一专用）
# 用法：bash _tools/fq_modify_bt.sh <章号> <源md> [--ai=yes|no] [--retry=N] [--session=NAME]
# 依赖 _tools/_links_raw.txt 里 章号|链接（由 grab_links.sh 抓）
set -u

SKILL="/e/wudai_novel/.workbuddy/skills/fanqie-publish"
PROJECT_ROOT="/e/wudai_novel"
LINKS="$PROJECT_ROOT/_tools/_links_raw.txt"

N="${1:-}"; SRC="${2:-}"; shift 2 2>/dev/null || true
AI="yes"; RETRY=2; SESSION="fanqie-0117"
for a in "$@"; do
  case "$a" in
    --ai=*) AI="${a#--ai=}";;
    --retry=*) RETRY="${a#--retry=}";;
    --session=*) SESSION="${a#--session=}";;
  esac
done
AI_ZH="是"; [ "$AI" = "no" ] && AI_ZH="否"

[ -n "$N" ] || { echo "用法: fq_modify_bt.sh <章号> <源md> [opts]"; exit 1; }
[ -f "$SRC" ] || { echo "源md不存在: $SRC"; exit 1; }

NN=$(printf '%03d' "$((10#$N))")
TITLE=$(head -1 "$SRC" | sed 's/^# 第[0-9]*章 *//')
HREF=$(awk -v n="$((10#$N))" '$1==n {print $2; exit}' "$LINKS")
[ -n "$HREF" ] || { echo "[bt $NN] 无编辑链接"; exit 1; }

BROWSER="$HOME/.workbuddy/skills/wb-agent-browser"
TMPD="$PROJECT_ROOT/.fq_tmp"; mkdir -p "$TMPD"
source "$SKILL/scripts/lib.sh"

# —— 以下两个函数原在 fq.sh，lib.sh 未包含 ——
inject_body(){ EE < "$1" 2>/dev/null | tr -d '"'; }
clear_editor(){
  printf '%s' '(() => { const el=document.querySelector(".syl-editor-container .ProseMirror"); if(!el)return "NO_EDITOR"; el.focus(); document.execCommand("selectAll"); document.execCommand("delete"); return "CLEARED:"+(el.innerText.length); })()' | EE 2>/dev/null | tr -d '"'
}

paste_js="$TMPD/paste_bt_${NN}.js"
rm -f "$paste_js"
python "$SKILL/scripts/make_paste_js.py" "$SRC" "$paste_js" --md >/dev/null 2>&1
[ -s "$paste_js" ] || { echo "[bt $NN] paste js 生成失败"; exit 1; }

drive="$TMPD/drive_bt_${AI}.js"
rm -f "$drive"
sed "s/__AI_TARGET__/${AI_ZH}/g" "$SKILL/scripts/pub_drive.js" > "$drive.tmp" && mv -f "$drive.tmp" "$drive"
[ -s "$drive" ] || { echo "[bt $NN] drive js 生成失败"; exit 1; }

attempt=0
while [ "$attempt" -lt "$RETRY" ]; do
  attempt=$((attempt+1))
  echo "[bt $NN] === 第 $attempt/$RETRY 次 · 标题→$TITLE ==="

  RR open "https://fanqienovel.com${HREF}" >/dev/null 2>&1; sleep 4

  has=$(EV "!!document.querySelector('.syl-editor-container .ProseMirror')?'YES':'NO'")
  [ "$has" = "YES" ] || { echo "[bt $NN] 编辑页无正文区，重试"; continue; }

  # ① 改标题
  tre=$(printf '%s' "(() => {
    const inp = Array.from(document.querySelectorAll('input')).find(i => i.offsetParent && (i.placeholder||'')==='请输入标题');
    if(!inp) return 'NO_TITLE_INPUT';
    const s = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp),'value').set;
    s.call(inp, $(printf '%s' "$TITLE" | python -c 'import sys,json;print(json.dumps(sys.stdin.read().strip()))'));
    inp.dispatchEvent(new Event('input',{bubbles:true}));
    inp.dispatchEvent(new Event('change',{bubbles:true}));
    inp.dispatchEvent(new Event('blur',{bubbles:true}));
    return 'TITLE:' + inp.value;
  })()" | EE 2>/dev/null | tr -d '"')
  echo "[bt $NN] $tre"

  # ② 清空 + 注入正文
  clr=$(clear_editor)
  pinj=$(inject_body "$paste_js")
  echo "[bt $NN] clear=$clr paste=$pinj"
  case "$pinj" in
    *PASTED*) : ;;
    *) echo "[bt $NN] 正文未注入，不提交"; continue;;
  esac
  sleep 1

  # ③ 再保险：标题若被页面回填旧值，重设一次
  tre2=$(printf '%s' "(() => {
    const inp = Array.from(document.querySelectorAll('input')).find(i => i.offsetParent && (i.placeholder||'')==='请输入标题');
    if(!inp) return 'NO';
    if(inp.value === $(printf '%s' "$TITLE" | python -c 'import sys,json;print(json.dumps(sys.stdin.read().strip()))')) return 'OK:'+inp.value;
    const s = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(inp),'value').set;
    s.call(inp, $(printf '%s' "$TITLE" | python -c 'import sys,json;print(json.dumps(sys.stdin.read().strip()))'));
    inp.dispatchEvent(new Event('input',{bubbles:true}));
    return 'RESET:'+inp.value;
  })()" | EE 2>/dev/null | tr -d '"')
  echo "[bt $NN] 标题复核: $tre2"

  # ④ 下一步 + 弹窗
  printf '%s' '(() => { const b=Array.from(document.querySelectorAll("button")).find(x=>x.innerText.trim()==="下一步"&&!x.disabled); if(b){b.click();return "NEXT";} return "NO_NEXT"; })()' | EE >/dev/null 2>&1
  sleep 2

  sub=0
  for i in $(seq 1 20); do
    res=$(EE < "$drive" 2>/dev/null | tr -d '"')
    case "$res" in
      IGNORE_TYPO|BASIC|TYPO_CONFIRM) sleep 1; continue;;
      SUBMIT_AI_*) echo "[bt $NN] 已提交($res)"; sub=1; break;;
      *_ABORT) echo "[bt $NN] 中止:$res"; break;;
      NO_DIALOG)
        u=$(EV "location.href")
        printf '%s' "$u" | grep -qE 'chapter-manage' && { echo "[bt $NN] 跳回章管，视作已提交"; sub=1; break; }
        sleep 1; continue;;
      *) sleep 1; continue;;
    esac
  done
  [ "$sub" = "1" ] && { echo "[bt $NN] OK"; exit 0; }
  echo "[bt $NN] 未确认提交，重试"; sleep 2
done
echo "[bt $NN] FAILED"
exit 1
