#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""番茄签约评审体检脚本（2026-12-11）

用法：在仓库根目录执行  python3 05_设定校验/17_评审体检脚本.py
输出：与《16_番茄签约评审报告_2026-12-11.md》完全同口径的全部量化指标。
口径：正文非空白字符数（剥章头、去所有空白），与 15_体量检查.py 同口径。

2026-12-11 修订：原「跨章重复≥3 次」指标带 len>12 过滤，会把 3—10 字的
主角模板句整批漏掉（初版误判为 0 处）。现改为不过滤长度，并单列
「主角沉默/看人模板家族」计数，以对应番茄「AI 粗制滥造」判定线。
"""
import re
import pathlib
import collections

ROOT = pathlib.Path(__file__).resolve().parent.parent
BODY = ROOT / "04_正文"

BAN = ["系统", "异能", "充电宝", "面板", "属性", "等级", "空间", "任务奖励",
       "后梁", "后唐", "后晋", "后汉", "后周", "朱温", "李克用", "石敬瑭", "刘知远",
       "食人", "吃人", "人相食", "人吃人", "易子而食"]

# 主角「沉默／看人／应答」动作模板家族（番茄 AI 味判定线的落点）
FAMILY = ["沈砚看着他。", "沈砚没说话。", "沈砚没接话。", "沈砚没有接话。", "沈砚没答。",
          "沈砚没有答。", "沈砚没接。", "沈砚看了他一会儿。", "沈砚看了他一眼。",
          "沈砚看了一眼。", "沈砚没有立刻答。", "沈砚没动。", "沈砚站起来。",
          "沈砚走过去。", "他没接话。"]


def load():
    files = sorted(BODY.glob("*/第*.md"),
                   key=lambda p: int(re.search(r"第(\d+)章", p.name).group(1)))
    out = []
    for p in files:
        no = int(re.search(r"第(\d+)章", p.name).group(1))
        raw = p.read_text(encoding="utf-8")
        lines = raw.split("\n")
        body = [l.strip() for l in lines[1:] if l.strip()]
        out.append(dict(
            no=no, name=p.name, head=lines[0],
            nonspace=len(re.sub(r"\s", "", "".join(body))),
            paras=len(body),
            dlg=sum(1 for l in body if l.startswith("“") and l.endswith("”")),
            ascii_q=raw.count('"'),
            blank=sum(1 for l in lines if not l.strip()),
            head_ok=lines[0].startswith("# 第%03d章" % no),
            quote_ok=raw.count("“") == raw.count("”"),
            paras_list=body,
        ))
    return out


def report(chaps):
    tot = sum(c["nonspace"] for c in chaps)
    ns = sorted(c["nonspace"] for c in chaps)
    print("=" * 62)
    print("章数 %d   总非空白字 %d   均 %.0f   中位 %d" %
          (len(chaps), tot, tot / len(chaps), ns[len(ns) // 2]))
    print("最短 %d   p25 %d   p75 %d   最长 %d" %
          (ns[0], ns[len(ns) // 4], ns[3 * len(ns) // 4], ns[-1]))
    print("低于 2300 字:", [c["no"] for c in chaps if c["nonspace"] < 2300] or "无")
    print("高于 3000 字章数:", len([c for c in chaps if c["nonspace"] > 3000]))

    # 排版合规
    print("\n[格式] 章头异常:", [c["no"] for c in chaps if not c["head_ok"]] or "无")
    print("[格式] ASCII 直引号:", [c["no"] for c in chaps if c["ascii_q"]] or "无")
    print("[格式] 引号不配平:", [c["no"] for c in chaps if not c["quote_ok"]] or "无")
    print("[格式] 空行>1 的章:",
          [(c["no"], c["blank"]) for c in chaps if c["blank"] > 1] or "无")

    # 复读机味 —— 跨章重复（不过滤长度）
    where = collections.defaultdict(set)
    for c in chaps:
        for l in c["paras_list"]:
            where[l].add(c["no"])
    rep2 = {s: v for s, v in where.items() if len(v) >= 2}
    rep3 = {s: v for s, v in where.items() if len(v) >= 3}
    bucket = collections.Counter()
    for s in rep2:
        core = s.strip("“”")
        bucket["<=4字对白" if len(core) <= 4 else
              ("5-10字短句" if len(core) <= 10 else ">10字")] += 1
    print("\n[重复] 段落种类 %d；出现在>=2章 %d 种；>=3章 %d 种" %
          (len(where), len(rep2), len(rep3)))
    print("[重复] 跨章重复段最长 %d 字；长度分布 %s" %
          (max(len(s.strip("“”")) for s in rep2), dict(bucket)))
    print("[重复] >=3章的段落 Top8:",
          [(s[:16], len(v)) for s, v in sorted(rep3.items(), key=lambda x: -len(x[1]))[:8]])

    # 章内重复段（不过滤长度）
    dup = []
    for c in chaps:
        for s, n in collections.Counter(c["paras_list"]).items():
            if n > 1:
                dup.append((c["no"], s, n))
    print("[重复] 章内重复段: %d 处 / %d 章；同句>=3 次: %d 处" %
          (len(dup), len({d[0] for d in dup}), len([d for d in dup if d[2] >= 3])))

    # 相邻章重复段
    adj = []
    for a, b in zip(chaps, chaps[1:]):
        common = set(a["paras_list"]) & set(b["paras_list"])
        if common:
            adj.append((a["no"], b["no"], len(common)))
    long_adj = []
    for a, b in zip(chaps, chaps[1:]):
        for s in set(a["paras_list"]) & set(b["paras_list"]):
            if len(s.strip("“”")) > 4:
                long_adj.append((a["no"], b["no"], s))
    print("[重复] 相邻章重复段: %d 对；其中含>4字短句的对: %d；最长 %d 字" %
          (len(adj), len(long_adj),
           max((len(s.strip("“”")) for _, _, s in long_adj), default=0)))

    # 主角模板家族
    fam_hits = []
    for c in chaps:
        hit = [(s, c["paras_list"].count(s)) for s in FAMILY if s in c["paras_list"]]
        if hit:
            fam_hits.append((sum(n for _, n in hit), c["no"], hit))
    fam_hits.sort(reverse=True)
    fam_total = sum(t for t, _, _ in fam_hits)
    print("\n[模板句] 主角沉默/看人模板家族: %d 变体 %d 处，覆盖 %d 章（占 %.0f%%）" %
          (len(FAMILY), fam_total, len(fam_hits), len(fam_hits) / len(chaps) * 100))
    print("[模板句] 单章>=3 处的章:",
          [(no, t) for t, no, _ in fam_hits if t >= 3])

    # 对白
    sh = tot_sh = 0
    per = []
    for c in chaps:
        s = [l for l in c["paras_list"] if re.fullmatch(r"“[^”]{1,3}”", l)]
        tot_sh += len(s)
        per.append((c["no"], len(s), len(c["paras_list"])))
    print("\n[对白] 短对白段(≤3字) %d / 段落 %d = %.1f%%" %
          (tot_sh, sum(c["paras"] for c in chaps), tot_sh / sum(c["paras"] for c in chaps) * 100))
    print("[对白] 短对白占比>30% 的章:",
          [n for n, s, t in per if t and s / t > 0.30] or "无")
    ratio = sorted(((c["dlg"] / c["paras"] * 100, c["no"]) for c in chaps if c["paras"]))
    print("[对白] 章级对白占比最低 5 章:", [(no, round(r, 1)) for r, no in ratio[:5]])

    # 硬规则词
    hits = collections.defaultdict(list)
    for c in chaps:
        t = "".join(c["paras_list"])
        for w in BAN:
            if w in t:
                hits[w].append(c["no"])
    print("\n[合规] 硬规则词/食人词命中:", dict(hits) or "无")

    # 章尾形态
    kinds = collections.Counter()
    for c in chaps:
        last = c["paras_list"][-1]
        if re.fullmatch(r"“[^”]{1,4}”", last):
            kinds["独立短句"] += 1
        elif last.endswith("？"):
            kinds["问句"] += 1
        elif len(last) > 40:
            kinds["叙述句"] += 1
        else:
            kinds["短陈述"] += 1
    print("\n[章尾] 形态分布:", dict(kinds))

    # 分卷与节奏
    print()
    for a, b, label in [(1, 30, "卷一 寒石城"), (31, 115, "卷二 朔京风云"), (116, 117, "卷三 中原棋局")]:
        v = [c["nonspace"] for c in chaps if a <= c["no"] <= b]
        p = sum(c["paras"] for c in chaps if a <= c["no"] <= b)
        d = sum(c["dlg"] for c in chaps if a <= c["no"] <= b)
        print("%-14s %3d-%3d 章%3d 总字%6d 均%5.0f 对白段%.0f%% 段均%.1f字" %
              (label, a, b, len(v), sum(v), sum(v) / len(v), d / p * 100, sum(v) / p))
    print("每 10 章均字:")
    for a in range(1, 118, 10):
        b = min(a + 9, 117)
        v = [c["nonspace"] for c in chaps if a <= c["no"] <= b]
        print("  %3d-%3d  均%5.0f  %s" % (a, b, sum(v) / len(v), "#" * int(sum(v) / len(v) / 120)))
    print("=" * 62)


if __name__ == "__main__":
    report(load())
