#!/usr/bin/env python3
"""根据短故事/小说的标题+正文，自动匹配页面现有分类选项并生成点击 JS。

思路（不写死可选项）：
  1. JS 运行时动态抓取当前页所有可选项（list_categories.js 的选择器）。
  2. 本脚本按【关键词→候选标签名】规则给内容打分，得出主分类 + 辅助标签目标名。
  3. 生成的 JS 只在「页面真实存在且未被选中」的项上点击，故番茄增删选项也不受影响。

用法:
    python auto_category.py <标题> <正文md或txt> <输出js> [--max-tags=3] [--main=历史古代]

正文里已含标题行也无妨（会一并扫描）。
"""
import json
import sys
from pathlib import Path

args = [a for a in sys.argv[1:] if not a.startswith("--")]
title = args[0]
src = Path(args[1])
out = Path(args[2])
max_tags = 3
force_main = None
for a in sys.argv[1:]:
    if a.startswith("--max-tags="):
        max_tags = int(a.split("=", 1)[1])
    if a.startswith("--main="):
        force_main = a.split("=", 1)[1]

body = src.read_text(encoding="utf-8")
text = title + "\n" + body

# 关键词 -> 候选标签/主分类名。命中按出现次数累加；主分类名与辅助标签名都可能被选。
# 主分类候选（必选 1 个）：本项目架空历史题材，历史古代/古风世情为默认强候选。
RULES = [
    ("历史古代", ["朝堂", "皇帝", "太子", "王府", "将军", "兵部", "户部", "御史", "县令", "州牧", "节度", "藩镇", "朝廷", "奏折", "圣旨", "宫", "朝", "古", "王朝", "乱世", "世家", "门阀"]),
    ("古风世情", ["古代", "古人", "府衙", "书香", "布衣", "商贾", "市井", "客栈", "马车", "镖局", "盐商"]),
    ("宫斗宅斗", ["后宫", "嫔妃", "皇后", "太后", "宅斗", "嫡女", "庶女", "姨娘", "王妃", "侯府", "深宅"]),
    ("古言甜宠", ["甜宠", "宠妃", "王爷", "公子", "倾心", "心上人"]),
    ("古言虐恋", ["虐恋", "和亲", "赐婚", "冷宫", "负心", "诀别"]),
    ("悬疑惊悚", ["悬疑", "惊悚", "命案", "尸", "凶手", "探案", "诡", "鬼", "失踪", "密室", "推理", "疑案", "查案"]),
    ("玄幻仙侠", ["修仙", "仙", "灵", "法术", "宗门", "剑", "妖", "魔", "境界", "筑基", "金丹", "飞升"]),
    ("民国旧影", ["民国", "军阀", "上海滩", "旗袍", "洋行", "督军"]),
    ("年代", ["年代", "知青", "文革", "七零", "八零", "九零", "供销社", "大队", "生产队"]),
    ("都市日常", ["都市", "职场", "公司", "写字楼", "现代", "小区", "地铁", "老板", "同事"]),
    ("婚姻家庭", ["婚姻", "离婚", "婆媳", "丈夫", "妻子", "结婚", "彩礼", "相亲"]),
    ("女性成长", ["女性成长", "独立", "逆袭", "自强不息", "大女主"]),
    ("现言甜宠", ["甜宠", "霸总", "恋爱", "心动", "告白", "男友", "女友"]),
    ("男频脑洞", ["脑洞", "系统", "金手指", "重生", "穿越", "异能", "签到", "抽奖"]),
    ("女频脑洞", ["穿越", "重生", "空间", "系统", "锦鲤", "团宠"]),
    ("其他", []),
]

# 辅助标签关键词
TAG_RULES = [
    ("架空", ["架空", "虚构王朝", "异世", "架空历史"]),
    ("权谋", ["权谋", "朝堂", "夺嫡", "政变", "计谋", "布局", "攻心", "势力", "党争"]),
    ("穿越", ["穿越", " modern", "来到古代", "魂穿", "身穿"]),
    ("重生", ["重生", "重来", "上一世", "前世", "再来一次"]),
    ("系统", ["系统", "任务", "面板", "提示音", "绑定"]),
    ("金手指", ["金手指", "外挂", "奇遇", "宝物", "秘籍"]),
    ("打脸逆袭", ["打脸", "逆袭", " reversed", "看不起", "扬眉吐气", "反杀"]),
    ("大女主", ["大女主", "女主", "独立", "掌家", "当家"]),
    ("无限流", ["无限流", "副本", "闯关", "轮回"]),
    ("推理", ["推理", "侦探", "线索", "凶手", "破案"]),
    ("民间奇闻", ["民间", "传说", "奇闻", "怪谈", "老一辈"]),
    ("升级流", ["升级", "修炼", "突破", "境界", "变强"]),
]

def score(rules):
    out = {}
    for name, kws in rules:
        s = 0
        for kw in kws:
            s += text.count(kw)
        if s:
            out[name] = s
    return out

main_scores = score(RULES)
tag_scores = score(TAG_RULES)

# 主分类：强制优先 > 得分最高 > 默认历史古代
if force_main:
    main = force_main
elif main_scores:
    main = max(main_scores, key=main_scores.get)
else:
    main = "历史古代"

# 辅助标签：按分数排序取前 max_tags，且不等于主分类
tags = [t for t, _ in sorted(tag_scores.items(), key=lambda kv: -kv[1])]
tags = [t for t in tags if t != main][:max_tags]

targets = {"main": main, "tags": tags, "scores": {"main": main_scores, "tags": tag_scores}}

js = """(() => {
  const T = %s;
  const sels = '.publish-short-category-select-item, [class*="category-select-item"], [class*="category-item"]';
  // 动态抓取当前页所有可选项（不写死）；分类面板常驻 DOM，不过滤 offsetParent
  // 只取叶子节点，避免把整组容器的拼接文字当成选项
  let items = Array.from(document.querySelectorAll(sels)).filter(e => e.children.length === 0 || /category-select-item$/.test(e.className));
  const allOptions = items.map(e => e.innerText.trim()).filter(Boolean);
  const groups = Array.from(document.querySelectorAll('.publish-short-category-select-item-list, [class*="category-select-list"]'));
  const find = (name, inGroup) => {
    const pool = inGroup ? Array.from(inGroup.querySelectorAll(sels)) : items;
    return pool.find(e => e.innerText.trim() === name);
  };
  const pick = (name, inGroup) => {
    if (!name) return 'NO_TARGET';
    const el = find(name, inGroup);
    if (!el) return 'NOT_FOUND:' + name;
    if (/active|selected|checked/i.test(el.className)) return 'ALREADY:' + name;
    el.click();
    return 'PICKED:' + name;
  };
  const mainGroup = groups[0];
  const r = { allOptions, main: pick(T.main, mainGroup), tags: T.tags.map(t => pick(t, null)),
              targets: T, scores: T.scores };
  return r;
})()""" % json.dumps(targets, ensure_ascii=False)

out.write_text(js, encoding="utf-8")
print(f"main={main} tags={tags} | allOptions probed at runtime | wrote {out}")
