"""轻记健康 App 图标：外圈 = 运动消耗进度环，内部饼图 = 饮食摄入（与日历圆环一致）"""
import math, sys
from PIL import Image, ImageDraw, ImageFilter

SS = 4  # 超采样
N = 1024 * SS

def hex2rgb(h): h = h.lstrip('#'); return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def gradient(c1, c2):
    """左上 → 右下的平滑对角渐变"""
    a, b = hex2rgb(c1), hex2rgb(c2)
    v = Image.linear_gradient('L').resize((N, N))            # 上→下 0..255
    h = v.transpose(Image.Transpose.ROTATE_90).transpose(Image.Transpose.FLIP_LEFT_RIGHT)  # 左→右
    diag = Image.blend(v, h, 0.5)
    return Image.composite(Image.new('RGB', (N, N), b), Image.new('RGB', (N, N), a), diag)

def arc_path(draw, cx, cy, r, w, start, sweep, fill):
    # PIL arc：角度 0 在 3 点方向、顺时针；我们从 12 点开始
    s = start - 90
    draw.arc([cx - r, cy - r, cx + r, cy + r], s, s + sweep, fill=fill, width=w)
    # 圆角端点
    for ang in (s, s + sweep):
        rad = math.radians(ang)
        mx, my = cx + (r - w / 2) * math.cos(rad), cy + (r - w / 2) * math.sin(rad)
        draw.ellipse([mx - w / 2, my - w / 2, mx + w / 2, my + w / 2], fill=fill)

def icon(bg, ring, track, pie, pie_rest, transparent=False):
    img = Image.new('RGBA', (N, N), (0, 0, 0, 0)) if transparent else gradient(*bg).convert('RGBA')
    cx = cy = N / 2
    R, W = 318 * SS, 96 * SS
    r = 178 * SS
    # 半透明部分画在单独图层上再叠加，才会与背景混合
    soft = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    ds = ImageDraw.Draw(soft)
    ds.ellipse([cx - R, cy - R, cx + R, cy + R], outline=track, width=W)   # 外圈轨道
    ds.ellipse([cx - r, cy - r, cx + r, cy + r], fill=pie_rest)            # 饼图底盘
    img.alpha_composite(soft)
    solid = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(solid)
    arc_path(d, cx, cy, R, W, 0, 268, ring)                               # 运动进度（约 3/4 圈）
    d.pieslice([cx - r, cy - r, cx + r, cy + r], -90, -90 + 245, fill=pie) # 饮食摄入扇形
    img.alpha_composite(solid)
    return img.resize((1024, 1024), Image.LANCZOS)

out = sys.argv[1]
variants = {
    'light': icon(('#3CD6A6', '#1B86B5'), (255, 255, 255, 255), (255, 255, 255, 38), (255, 200, 87, 255), (255, 255, 255, 70)),
    'dark': icon(('#221A3D', '#110D20'), (178, 150, 255, 255), (178, 150, 255, 45), (255, 200, 87, 255), (255, 255, 255, 40)),
    'purple': icon(('#A07CFF', '#5B3CD6'), (255, 255, 255, 255), (255, 255, 255, 50), (255, 200, 87, 255), (255, 255, 255, 60)),
    'tinted': icon(None, (235, 235, 235, 255), (235, 235, 235, 50), (170, 170, 170, 255), (235, 235, 235, 60), transparent=True),
}
for k, im in variants.items():
    im.save(f'{out}/icon_{k}.png')

# 预览：三个变体 + 加上圆角遮罩的样子
def rounded(im, size=300):
    im = im.resize((size, size), Image.LANCZOS)
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4, size * 4], radius=int(size * 4 * 0.2237), fill=255)
    m = m.resize((size, size), Image.LANCZOS)
    bg = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    bg.paste(im, (0, 0), m)
    return bg
prev = Image.new('RGBA', (1450, 420), (242, 242, 247, 255))
x = 40
for k, bgc in [('light', None), ('purple', None), ('dark', None), ('tinted', (30, 30, 30, 255))]:
    im = variants[k]
    if k == 'tinted':
        base = Image.new('RGBA', im.size, (40, 40, 44, 255)); base.alpha_composite(im); im = base
    r = rounded(im)
    prev.alpha_composite(r, (x, 40))
    x += 350
# 小尺寸效果（60px）
for i, k in enumerate(['light', 'purple', 'dark']):
    prev.alpha_composite(rounded(variants[k], 60), (40 + i * 80, 350))
prev.save(f'{out}/preview.png')
