#!/usr/bin/env python3
"""合成 DMG 打开后的 Finder 窗口效果预览（用真实图标 + 背景图）"""
import sys
from PIL import Image, ImageDraw, ImageFont

BG = sys.argv[1]
APP_ICNS = sys.argv[2]
OUT = sys.argv[3]

W, H = 640, 420
ICON = 96

bg = Image.open(BG).convert("RGBA")
if bg.size != (W, H):
    bg = bg.resize((W, H), Image.LANCZOS)

canvas = bg.copy()


def load_icns(path, size):
    try:
        im = Image.open(path)
        im = im.convert("RGBA")
        # 取最大尺寸并缩放
        frames = []
        try:
            while True:
                frames.append(im.copy())
                im.seek(im.tell() + 1)
        except EOFError:
            pass
        best = max(frames, key=lambda f: f.size[0]) if frames else im
        return best.resize((size, size), Image.LANCZOS)
    except Exception as e:
        print("icns load failed:", e)
        return None


def folder_icon(size):
    """手绘一个 macOS 风格蓝色文件夹图标"""
    S = size * 4
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # 后层（深蓝）
    d.rounded_rectangle([S * 0.06, S * 0.20, S * 0.94, S * 0.88], radius=S * 0.10,
                        fill=(0x1D, 0x4E, 0xD8, 255))
    # 标签页
    d.rounded_rectangle([S * 0.06, S * 0.13, S * 0.44, S * 0.30], radius=S * 0.05,
                        fill=(0x25, 0x63, 0xEB, 255))
    # 前层（亮蓝渐变模拟）
    front = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fd = ImageDraw.Draw(front)
    fd.rounded_rectangle([S * 0.06, S * 0.28, S * 0.94, S * 0.90], radius=S * 0.10,
                         fill=(0x60, 0xA5, 0xFA, 255))
    img.alpha_composite(front)
    # 小圆点装饰
    d2 = ImageDraw.Draw(img)
    for i in range(3):
        d2.ellipse([S * 0.20 + i * S * 0.10, S * 0.46, S * 0.26 + i * S * 0.10, S * 0.52],
                   fill=(255, 255, 255, 160))
    return img.resize((size, size), Image.LANCZOS)


app_icon = load_icns(APP_ICNS, ICON)
if app_icon is None:
    app_icon = folder_icon(ICON)

# 图标位置（Finder Iloc 坐标：原点在窗口左上，y 向下；图标中心点）
positions = {"app": (182, 212), "apps": (458, 212)}

# 轻微阴影
def paste_with_shadow(base, icon, center):
    x = int(center[0] - icon.width / 2)
    y = int(center[1] - icon.height / 2)
    shadow = Image.new("RGBA", (icon.width + 24, icon.height + 24), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([12, 16, icon.width + 12, icon.height + 18],
                         radius=18, fill=(0x16, 0x30, 0x5C, 40))
    shadow = shadow.filter(__import__("PIL.ImageFilter", fromlist=["GaussianBlur"]).GaussianBlur(6))
    base.alpha_composite(shadow, (x - 12, y - 12))
    base.alpha_composite(icon, (x, y))


paste_with_shadow(canvas, app_icon, positions["app"])
paste_with_shadow(canvas, folder_icon(ICON), positions["apps"])

# 文件名标签
d = ImageDraw.Draw(canvas)


def font(size, bold=False):
    candidates = [
        "/System/Library/Fonts/PingFang.ttc",
        "/System/Library/Fonts/Helvetica.ttc",
        "/System/Library/Fonts/SFNS.ttf",
    ]
    for c in candidates:
        try:
            return ImageFont.truetype(c, size)
        except Exception:
            continue
    return ImageFont.load_default()


def label(text, center_x, top_y, size=12):
    f = font(size)
    bbox = d.textbbox((0, 0), text, font=f)
    tw = bbox[2] - bbox[0]
    # 白色描边让文字在背景上更清晰
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            d.text((center_x - tw / 2 + dx, top_y + dy), text, font=f, fill=(255, 255, 255, 230))
    d.text((center_x - tw / 2, top_y), text, font=f, fill=(0x0A, 0x12, 0x22, 255))


label("VaultLedger.app", positions["app"][0], 268, 11)
label("Applications", positions["apps"][0], 268, 11)

canvas.convert("RGB").save(OUT, quality=95)
print("saved", OUT, canvas.size)
