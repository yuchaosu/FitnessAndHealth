"""生成 README 用图：截图加圆角与淡边框；顶部展示大图（紫色渐变 + 手机与手表截图）。
用法：python3 tools/readme_images.py <原始截图目录> <输出目录 docs/screenshots> <App 图标 1024 png> <docs/images>"""
import sys, os, glob
from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW, OUT, ICON, IMG = sys.argv[1:5]
FONT = '/System/Library/AssetsV2/com_apple_MobileAsset_Font8/86ba2c91f017a3749571a82f2c6d890ac7ffb2fb.asset/AssetData/PingFang.ttc'
SC_SEMIBOLD, SC_MEDIUM, SC_REGULAR = 11, 7, 3

def rounded(im, radius, border=(229, 229, 234, 255), bw=2):
    """圆角 + 细边框（4 倍超采样抗锯齿）"""
    w, h = im.size
    k = 4
    mask = Image.new('L', (w * k, h * k), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w * k - 1, h * k - 1], radius=radius * k, fill=255)
    mask = mask.resize((w, h), Image.LANCZOS)
    out = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    out.paste(im.convert('RGBA'), (0, 0), mask)
    if bw:
        ring = Image.new('RGBA', (w * k, h * k), (0, 0, 0, 0))
        ImageDraw.Draw(ring).rounded_rectangle([0, 0, w * k - 1, h * k - 1], radius=radius * k, outline=border, width=bw * k)
        out.alpha_composite(ring.resize((w, h), Image.LANCZOS))
    return out

os.makedirs(OUT, exist_ok=True)
for f in sorted(glob.glob(os.path.join(RAW, '*.png'))):
    im = Image.open(f)
    watch = im.width < 600
    width = 300 if watch else 600
    im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    r = 48 if watch else 56
    rounded(im, r, border=(60, 60, 67, 255) if watch else (229, 229, 234, 255)).save(os.path.join(OUT, os.path.basename(f)), optimize=True)

# ---------- 顶部展示大图 ----------
W, H = 1600, 760
def grad(c1, c2):
    v = Image.linear_gradient('L').resize((W, H))
    h = Image.linear_gradient('L').rotate(90, expand=True).resize((W, H)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    d = Image.blend(v, h, 0.5)
    return Image.composite(Image.new('RGB', (W, H), c2), Image.new('RGB', (W, H), c1), d).convert('RGBA')

hero = grad((160, 124, 255), (84, 56, 206))
# 柔光圆形装饰
glow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([1000, -260, 1700, 440], fill=(255, 255, 255, 38))
gd.ellipse([-200, 480, 420, 1100], fill=(255, 255, 255, 26))
hero.alpha_composite(glow.filter(ImageFilter.GaussianBlur(40)))

def shadowed(img, offset=(0, 18), blur=28, alpha=90):
    pad = blur * 3
    base = Image.new('RGBA', (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    sh = Image.new('RGBA', img.size, (30, 10, 70, alpha))
    sh.putalpha(Image.eval(img.split()[3], lambda a: a * alpha // 255))
    base.paste(sh, (pad + offset[0], pad + offset[1]), sh)
    base = base.filter(ImageFilter.GaussianBlur(blur))
    base.alpha_composite(img, (pad, pad))
    return base, pad

def phone(name, width):
    im = Image.open(os.path.join(RAW, name))
    im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    return rounded(im, int(width * 0.115), border=(255, 255, 255, 120), bw=3)

# 手机：左后、中前、右后
for name, width, x, y in [('01-home.png', 300, 840, 120), ('07-diet.png', 300, 1250, 120), ('03-calendar-month.png', 330, 1030, 70)]:
    p, pad = shadowed(phone(name, width))
    hero.alpha_composite(p, (x - pad, y - pad))
# 手表
w = Image.open(os.path.join(RAW, '18-watch-training.png'))
w = w.resize((220, round(w.height * 220 / w.width)), Image.LANCZOS)
w = rounded(w, 52, border=(90, 90, 100, 255), bw=6)
p, pad = shadowed(w, blur=22)
hero.alpha_composite(p, (700 - pad, 470 - pad))

# 左侧文字（画在单独图层上再叠加，半透明颜色才会与背景混合）
icon = Image.open(ICON).convert('RGBA').resize((150, 150), Image.LANCZOS)
icon = rounded(icon, 34, border=(255, 255, 255, 90), bw=3)
p, pad = shadowed(icon, offset=(0, 10), blur=18, alpha=70)
hero.alpha_composite(p, (110 - pad, 130 - pad))
layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(layer)
d.text((105, 310), '紫律', font=ImageFont.truetype(FONT, 108, index=SC_SEMIBOLD), fill='white')
d.text((110, 450), '吃对、练够，自律看得见', font=ImageFont.truetype(FONT, 40, index=SC_MEDIUM), fill=(255, 255, 255, 240))
d.text((110, 512), '饮食 + 训练记录 · iPhone 与 Apple Watch', font=ImageFont.truetype(FONT, 26, index=SC_REGULAR), fill=(255, 255, 255, 210))
x = 110
chip_font = ImageFont.truetype(FONT, 22, index=SC_MEDIUM)
for t in ['Apple 健康', '数据只存本机', '中美营养标准']:
    tw = d.textlength(t, font=chip_font)
    d.rounded_rectangle([x, 580, x + tw + 36, 624], radius=22, fill=(255, 255, 255, 46), outline=(255, 255, 255, 120), width=2)
    d.text((x + 18, 587), t, font=chip_font, fill='white')
    x += tw + 52
hero.alpha_composite(layer)

os.makedirs(IMG, exist_ok=True)
hero.convert('RGB').save(os.path.join(IMG, 'hero.png'), optimize=True)
icon_small = rounded(Image.open(ICON).convert('RGBA').resize((240, 240), Image.LANCZOS), 54, bw=0)
icon_small.save(os.path.join(IMG, 'icon.png'), optimize=True)
print('ok')
