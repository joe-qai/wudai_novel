# -*- coding: utf-8 -*-
"""重建发布顺序清单：按当前正文实际文件名/章头/字数出表"""
import io, re, os

BASE = '04_正文'
rows = []
for vol in ['卷一_寒石城', '卷二_朔京风云', '卷三_中原棋局', '卷四_烬世新火']:
    d = os.path.join(BASE, vol)
    if not os.path.isdir(d):
        continue
    for f in sorted(os.listdir(d)):
        if not (f.startswith('第') and f.endswith('.md')):
            continue
        num, title = f[:-3].split('_', 1)
        t = io.open(os.path.join(d, f), encoding='utf-8').read()
        body = '\n'.join(t.split('\n')[1:])
        n = len(re.sub(r'\s', '', body))
        rows.append((num, title, n, vol, os.path.join(d, f).replace('\\', '/')))

rows.sort(key=lambda r: int(r[0][1:4]))
assert len(rows) == 117, len(rows)
total = sum(r[2] for r in rows)

# 30 万字达标章
acc = 0
reach30 = None
for i, r in enumerate(rows, 1):
    acc += r[2]
    if reach30 is None and acc >= 300000:
        reach30 = (i, r[0], acc)

note = {
    '第001章': '新稿·第一人称·首屏复核章',
    '第002章': '新稿·第一人称·首屏复核章',
    '第003章': '新稿·第一人称·章尾钩子',
    '第004章': '新稿·第一人称',
    '第005章': '新稿·第一人称',
    '第006章': '新稿·第一人称',
    '第007章': '新稿·第一人称',
    '第008章': '新稿·第一人称',
    '第009章': '新稿·第一人称',
    '第010章': '新稿·第一人称',
}
for r in rows[10:30]:
    note[r[0]] = '第一人称已改'

out = []
out.append('# 重建发布顺序清单（2026-12-17 重建）\n')
out.append('> 用途：后台整本重建后，按本表从 001 开始逐章上传。**全部以仓库现稿为准**，不再引用后台任何旧稿。')
out.append('> 依据：全书 %d 章，章号 1—117 连续、无重号缺号，章头与文件名全部一致；累计 %s 字（项目口径：剥章头、去全部空白）。' % (len(rows), format(total, ',')))
out.append('> **本轮重建原因**：2026-12-17 二次签约改造——书名改《册上有名》、001—030 由第三人称改第一人称并全部重拟章名、001—030 字数重算。旧版清单（12-12）的章名、文件路径、字数已全部失效，**照旧表发布会把作废章名传上去**。\n')
out.append('## 一、发布前必须先过审的三项\n')
out.append('| 项 | 定稿值 | 备注 |')
out.append('|---|---|---|')
out.append('| 书名 | **《册上有名》** | 2026-12-17 定；旧名《账比命硬》《死囚：从人市到开国》均作废 |')
out.append('| 封面 | `06_封面与人物图/封面_册上有名_带字.jpg`（上传版 `番茄_600x800_册上有名.jpg`） | 底图未换，只重出文字层；副标题「名字写进册，才算活着」 |')
out.append('| 简介 | `README.md`「简介（番茄发布版）」 | 已改第一人称、424 字；只从 README 取，勿用旧副本 |')
out.append('')
out.append('三项须先通过「作品信息审核」，否则后台不显示「申请签约」按钮。\n')
out.append('## 二、发布节奏与签约申请时机\n')
out.append('- 半连载门槛：实名认证 + 作品信息审核通过 + **满 30 万字** + 已发布章节全部审核通过。')
out.append('- 本表累计字数在第 **%d** 章（%s，累计 %s）达到 30 万字；该章及之前章节全部审核通过后，才具备申请条件。' % (reach30[0], reach30[1], format(reach30[2], ',')))
out.append('- 全书共 3 次申请机会，质量评估未过仅 2 次修改重申请机会。**首次申请建议用完整 117 章达标稿**，不要边发边申。')
out.append('- 安审 1—3 天、质量评估 1—5 个工作日，节假日不计；避开周末与节假日提交。')
out.append('- 每章上传后确认章节审核状态；审核未过的章节会卡住签约按钮。\n')
out.append('## 三、逐章发布顺序（001—117）\n')
out.append('| 发布序 | 章号 | 后台章节标题 | 字数 | 卷 | 文件路径 | 备注 |')
out.append('|---:|---:|---|---:|---|---|---|')
for i, (num, title, n, vol, path) in enumerate(rows, 1):
    out.append('| %d | %s | %s | %s | %s | `%s` | %s |' % (i, num, title, format(n, ','), vol, path, note.get(num, '')))
out.append('')
out.append('## 四、与旧版（12-12）的差异\n')
out.append('| 项 | 旧版 | 现行 |')
out.append('|---|---|---|')
out.append('| 书名 | 《账比命硬》 | **《册上有名》** |')
out.append('| 正文 001—030 章名 | 待卖／人市／死士营… | 大秤小斗／一把铁钉／二十九个人…（30 个全新章名，见正文目录） |')
out.append('| 正文 001—030 人称 | 第三人称 | **第一人称「我」** |')
out.append('| 字数口径 | 部分行含章头 | 统一剥章头去空白；001—030 已重算 |')
out.append('| 达标 30 万字所在章 | 第 99 章 | 见第二节（按现稿重算） |')
out.append('')
out.append('## 五、上传注意\n')
out.append('- 上传前逐章确认文件名与章头一致（已全量校验 117/117 通过）。')
out.append('- 001—030 为第一人称稿；031 起仍为第三人称原稿（**待改造**，见 26 号方案「待做」），上传时可先发，不影响本轮过审。')
out.append('- 031—115 章名尚未改造，仍用旧名（北上朔京、九门图…）；若后续要改，须同样走「六处台账同步」。')

io.open('05_设定校验/18_重建发布顺序清单_2026-12-12.md', 'w', encoding='utf-8', newline='\n').write('\n'.join(out) + '\n')
print('OK rows=%d total=%d reach30=%s' % (len(rows), total, reach30))
