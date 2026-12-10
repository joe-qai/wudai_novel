#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《死囚：从人市到开国》体量检查（100 万字完结闸）

口径：字数 = 纯正文非空白字符数（去章头标题行、去所有空白），与 verify_final.py 同口径。

用法：
    python3 05_设定校验/15_体量检查.py            # 检查 04_正文（自动递归扫各卷目录）
    python3 05_设定校验/15_体量检查.py <正文目录>   # 检查别处（如 git archive 出来的基线副本）

正文目录结构（2026-12-11 起）：04_正文/下按卷分目录——
    卷一_寒石城/（001—030） 卷二_朔京风云/（031—110）
    卷三_中原棋局/（111—220） 卷四_烬世新火/（221—340）
本脚本递归扫描 `第*章_*.md`，与目录分卷无关。

退出码：
    0 = 在容差内
    1 = 累计字数偏离目标线超容差（需要压章或补章）
    2 = 目录异常 / 文件读不出来
"""
import glob
import os
import re
import sys

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TARGET_TOTAL = 1_000_000   # 完结目标：100 万字（硬闸）
END_CH = 340               # 完结章数
BASELINE_CH = 111          # 已完成章数
BASELINE_WORDS = 348_995   # 已完成字数（同口径实测；verify_final.py 报 348,984，差 11 字为章头行计法差异）
TOL = 0.03                 # 累计偏差容差 ±3%

# 章号 → 文件名
CH_RE = re.compile(r'第(\d+)章')
TITLE_RE = re.compile(r'^\s*#.*$')


def chapter_no(path):
    m = CH_RE.search(os.path.basename(path))
    return int(m.group(1)) if m else None


def count_words(path):
    with open(path, encoding='utf-8') as f:
        raw = f.read()
    lines = raw.split('\n')
    # 去章头标题行（第一行以 # 开头）
    if lines and TITLE_RE.match(lines[0]):
        lines = lines[1:]
    body = '\n'.join(lines)
    return len(re.sub(r'\s', '', body))


def main():
    body_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(BASE_DIR, '04_正文')
    if not os.path.isdir(body_dir):
        print("目录不存在：%s" % body_dir)
        return 2

    files = sorted(glob.glob(os.path.join(body_dir, '**', '第*章_*.md'), recursive=True))
    if not files:
        print("目录内无章节文件：%s" % body_dir)
        return 2

    rows = []
    for p in files:
        no = chapter_no(p)
        if no is None:
            continue
        rows.append((no, os.path.basename(p), count_words(p)))
    rows.sort()

    total = sum(w for _, _, w in rows)
    n = len(rows)
    words = [w for _, _, w in rows]
    n0 = rows[0][0]
    last = rows[-1][0]

    # 目标线：已完成章按实测基数，剩余章按摊薄均长走
    remain_total = TARGET_TOTAL - BASELINE_WORDS
    remain_ch = END_CH - BASELINE_CH
    flat_avg = remain_total / remain_ch if remain_ch > 0 else 0.0

    def target_at(ch):
        if ch <= BASELINE_CH:
            return BASELINE_WORDS
        return BASELINE_WORDS + (ch - BASELINE_CH) * flat_avg

    cur_target = target_at(last)
    dev = (total - cur_target) / cur_target if cur_target else 0.0

    print("=" * 58)
    print("《死囚：从人市到开国》体量检查")
    print("=" * 58)
    print("正文目录      : %s" % body_dir)
    print("已写章数      : %d 章（第 %03d — 第 %03d 章）" % (n, n0, last))
    print("已写字数      : %d 字（纯正文非空白）" % total)
    print("折合          : %.2f 万字" % (total / 10000.0))
    print("均章长        : %d 字" % (total // n))
    print("最短 / 最长   : %d / %d 字" % (min(words), max(words)))
    print("-" * 58)
    # 分卷统计（按章号区间，与 04_正文 的卷目录对应）
    VOLS = [(1, 30, '卷一 寒石城'), (31, 110, '卷二 朔京风云'),
            (111, 220, '卷三 中原棋局'), (221, 340, '卷四 烬世新火')]
    print("分卷          :")
    for a, b, label in VOLS:
        sub = [w for no, _, w in rows if a <= no <= b]
        if sub:
            print("  %-14s %3d 章  %7d 字  均 %4d 字" %
                  (label, len(sub), sum(sub), sum(sub) // len(sub)))
        else:
            print("  %-14s   0 章（未开卷）" % label)
    print("-" * 58)
    print("完结目标      : %d 字（第 %d 章）" % (TARGET_TOTAL, END_CH))
    print("剩余额度      : %d 字 ÷ %d 章 = 均 %d 字/章" %
          (remain_total, remain_ch, round(flat_avg)))
    print("卷三末节点    : 第 220 章 → 目标 %d 字（%.2f 万）" %
          (round(target_at(220)), target_at(220) / 10000.0))
    print("-" * 58)
    print("当前进度线    : 第 %d 章 → 目标 %d 字" % (last, round(cur_target)))
    print("实际 / 目标   : %d / %d" % (total, round(cur_target)))
    print("偏差          : %+.2f%%（容差 ±%.0f%%）" % (dev * 100, TOL * 100))

    if last >= END_CH:
        verdict = "完本" if abs(total - TARGET_TOTAL) / TARGET_TOTAL <= TOL else "完本但偏离目标"
        print("结论          : %s" % verdict)
    elif abs(dev) > TOL:
        if dev > 0:
            print("结论          : 超出目标线 —— 后续章节均长需下调（不注水、不删情节，压章）")
        else:
            print("结论          : 低于目标线 —— 后续章节需补有效事件（不灌水文）")
        return 1
    else:
        print("结论          : 在目标线上，节奏正常")
    print("=" * 58)
    return 0


if __name__ == '__main__':
    sys.exit(main())
