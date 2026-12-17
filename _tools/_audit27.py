# -*- coding: utf-8 -*-
import re, io, sys, glob, os
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8')

files = sorted(glob.glob('04_正文/**/第*.md', recursive=True))
total = 0
per_vol = {}
outside_quote = []
for f in files:
    t = open(f, encoding='utf-8').read()
    lines = t.split('\n')
    body = '\n'.join(lines[1:])
    n = len(re.sub(r'\s', '', body))
    c = body.count('沈砚')
    total += n
    vol = os.path.basename(os.path.dirname(f))
    per_vol.setdefault(vol, [0, 0])
    per_vol[vol][0] += 1
    per_vol[vol][1] += n
    # 引号外沈砚计数
    stripped = re.sub(r'“[^”]*”', '', body)
    stripped = re.sub(r'「[^」]*」', '', stripped)
    oc = stripped.count('沈砚')
    if oc:
        outside_quote.append((os.path.basename(f), oc))

print('章数', len(files), '总字数', total, '均', round(total/len(files)))
for k, v in per_vol.items():
    print(k, v[0], v[1], round(v[1]/v[0]))
print('--- 引号外沈砚 ---')
for b, c in outside_quote:
    print(b, c)
print('合计引号外', sum(c for _, c in outside_quote))
