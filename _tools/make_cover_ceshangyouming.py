# -*- coding: utf-8 -*-
"""重出封面文字层：《册上有名》。底图复用，仅换文字。出 1024x1365 + 600x800 + 150x200 缩略图校验"""
from PIL import Image, ImageDraw, ImageFont
import os

BASE = r"E:/wudai_novel/06_封面与人物图"
SRC = os.path.join(BASE, "竖版小说封面底图_写实厚涂油画质感_电影级光影_男频架空历史_2026-12-11T11-23-49.png")
OUT_BIG = os.path.join(BASE, "封面_册上有名_带字.jpg")
OUT_SM = os.path.join(BASE, "番茄_600x800_册上有名.jpg")
OUT_THUMB = os.path.join(BASE, "_缩略图校验_册上有名_150x200.jpg")

FONT_BOLD = r"C:/Windows/Fonts/simhei.ttf"
FONT_MSYH = r"C:/Windows/Fonts/msyhbd.ttc"

TITLE = "册上有名"
SUBTITLE = "名字写进册，才算活着"
TAGS = "穿越 · 乱世 · 争霸"
AUTHOR = "北窗无雪 著"

W, H = 1024, 1365

def fit_font(path, text, target_w, max_size=300):
    size = max_size
    while size > 20:
        f = ImageFont.truetype(path, size)
        bbox = f.getbbox(text)
        if bbox[2] - bbox[0] <= target_w:
            return f, size
        size -= 4
    return ImageFont.truetype(path, 20), 20

img = Image.open(SRC).convert("RGB")
tw, th = img.size
target_ratio = W / H
if tw / th > target_ratio:
    new_w = int(th * target_ratio)
    left = (tw - new_w) // 2
    img = img.crop((left, 0, left + new_w, th))
else:
    new_h = int(tw / target_ratio)
    img = img.crop((0, 0, tw, new_h))
img = img.resize((W, H), Image.LANCZOS)

draw = ImageDraw.Draw(img, "RGBA")

# 底部渐变压暗，保证文字可读
grad_h = 520
for i in range(grad_h):
    y = H - grad_h + i
    alpha = int(235 * (i / grad_h) ** 0.75)
    draw.line([(0, y), (W, y)], fill=(8, 8, 10, alpha))

MARGIN_BOTTOM = 56

# 作者（最底）
f_au = ImageFont.truetype(FONT_MSYH, 34)
ab = f_au.getbbox(AUTHOR)
aw, ah = ab[2] - ab[0], ab[3] - ab[1]
au_y = H - MARGIN_BOTTOM - ah

# 标签条
f_tag = ImageFont.truetype(FONT_MSYH, 40)
tb = f_tag.getbbox(TAGS)
tgw, tgh = tb[2] - tb[0], tb[3] - tb[1]
pad_x, pad_y = 34, 16
box_w, box_h = tgw + pad_x * 2, tgh + pad_y * 2
box_x = (W - box_w) // 2
box_y = au_y - 26 - box_h

# 副标题（12 字，放宽到 62% 宽）
f_sub, sz_sub = fit_font(FONT_MSYH, SUBTITLE, int(W * 0.62), 76)
sb = f_sub.getbbox(SUBTITLE)
sw, sh = sb[2] - sb[0], sb[3] - sb[1]
sy = box_y - 44 - sh
sx = (W - sw) // 2 - sb[0]

# 红条
bar_h = 10
bar_w = int(W * 0.24)
bar_x = (W - bar_w) // 2
bar_y = sy - 40 - bar_h

# 主书名（最上）
title_w_target = int(W * 0.80)
f_title, sz_title = fit_font(FONT_BOLD, TITLE, title_w_target, 300)
bbox = f_title.getbbox(TITLE)
tw_a, th_a = bbox[2] - bbox[0], bbox[3] - bbox[1]
tx = (W - tw_a) // 2 - bbox[0]
ty = bar_y - th_a - 36

# 书名描边，提升任何底色下的辨识度
for dx in (-4, -2, 0, 2, 4):
    for dy in (-4, -2, 0, 2, 4):
        draw.text((tx + dx, ty + dy), TITLE, font=f_title, fill=(10, 6, 4, 255))
draw.text((tx, ty), TITLE, font=f_title, fill=(245, 238, 224, 255))

draw.rectangle([bar_x, bar_y, bar_x + bar_w, bar_y + bar_h], fill=(190, 36, 30, 255))
draw.text((sx, sy), SUBTITLE, font=f_sub, fill=(232, 224, 210, 245))

draw.rounded_rectangle([box_x, box_y, box_x + box_w, box_y + box_h],
                       radius=6, fill=(190, 36, 30, 230))
draw.text((box_x + pad_x - tb[0], box_y + pad_y - tb[1]), TAGS, font=f_tag, fill=(250, 246, 238, 255))

draw.text(((W - aw) // 2 - ab[0], au_y), AUTHOR, font=f_au, fill=(210, 202, 190, 230))

img.save(OUT_BIG, quality=94, subsampling=1)
img.resize((600, 800), Image.LANCZOS).save(OUT_SM, quality=94, subsampling=1)
img.resize((150, 200), Image.LANCZOS).save(OUT_THUMB, quality=92)

print("OK")
print("title size =", sz_title, "width =", tw_a, "/ target", title_w_target)
print("subtitle size =", sz_sub, "width =", sw)
print("title top y =", ty, " (需 > 0)")
