#!/usr/bin/env python3
"""把章节正文转成可注入番茄 ProseMirror 编辑器的 JS 脚本。

两种输入：
  1) 纯正文 txt（默认原样读取）
  2) 章节 md（加 --md 标志：去掉首行 '# 第NNN章 标题'，保留正文）

用法:
    python make_paste_js.py <源txt或md> <输出js> [--md]

产出 JS 把正文 JSON 内联，避免 shell 转义。
执行: agent-browser eval --stdin < 输出js
"""
import json
import sys
from pathlib import Path

args = sys.argv[1:]
out = Path(args[1])
src = Path(args[0])
is_md = "--md" in args

body = src.read_text(encoding="utf-8")
if is_md:
    lines = body.split("\n")
    # 去首行 # 标题
    if lines and lines[0].lstrip().startswith("#"):
        lines = lines[1:]
    body = "\n".join(lines)
body = body.strip("\n")

js = """(() => {
  const el = document.querySelector('.syl-editor-container .ProseMirror');
  if (!el) return 'NO_EDITOR';
  el.focus();
  const dt = new DataTransfer();
  dt.setData('text/plain', %s);
  el.dispatchEvent(new ClipboardEvent('paste', {clipboardData: dt, bubbles: true, cancelable: true}));
  return 'PASTED';
})()""" % json.dumps(body, ensure_ascii=False)

out.write_text(js, encoding="utf-8")
print(f"wrote {out} | chars={len(body)} lines={body.count(chr(10))+1}")
