"""Рисует иконки Fitty из той же геометрии, что FittyShape в приложении.

Запуск: python3 tool/make_icon.py   (нужен Pillow)
Создаёт: mipmap-* (обычная, круглая, adaptive foreground), значок
уведомления drawable-*/ic_stat_fitty.png, крупный значок уведомления
drawable-nodpi/ic_large_fitty.png и assets/icon/app_icon.png.
"""
import math
import os

from PIL import Image, ImageDraw

RES = "android/app/src/main/res"
GREEN = (30, 77, 59, 255)
DARK = (20, 54, 40, 255)
ORANGE = (232, 104, 58, 255)
LEAF = (62, 142, 107, 255)

APPLE = [
    (0.50, 0.31),
    ((0.40, 0.22), (0.15, 0.24), (0.13, 0.50)),
    ((0.11, 0.76), (0.29, 0.91), (0.40, 0.91)),
    ((0.45, 0.91), (0.48, 0.89), (0.50, 0.89)),
    ((0.52, 0.89), (0.55, 0.91), (0.60, 0.91)),
    ((0.71, 0.91), (0.89, 0.76), (0.87, 0.50)),
    ((0.85, 0.24), (0.60, 0.22), (0.50, 0.31)),
]
LEAF_PATH = [
    (0.52, 0.29),
    ((0.52, 0.13), (0.65, 0.06), (0.82, 0.08)),
    ((0.83, 0.23), (0.70, 0.31), (0.52, 0.29)),
]


def poly(path):
    pts = [path[0]]
    cur = path[0]
    for c1, c2, end in path[1:]:
        for i in range(1, 41):
            t = i / 40
            u = 1 - t
            x = u**3 * cur[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t**3 * end[0]
            y = u**3 * cur[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t**3 * end[1]
            pts.append((x, y))
        cur = end
    return pts


def draw_mark(size, scale, body, leaf, face, face_on=True, cy=0.485):
    """Прозрачный слой size x size со знаком. scale - доля холста."""
    ss = 4
    big = size * ss
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def tr(p):
        # центрируем габарит знака (x 0.5, y cy) в центре холста
        x = (0.5 + (p[0] - 0.5) * scale) * big
        y = (0.5 + (p[1] - cy) * scale) * big
        return (x, y)

    d.polygon([tr(p) for p in poly(APPLE)], fill=body)
    d.polygon([tr(p) for p in poly(LEAF_PATH)], fill=leaf)
    if face_on:
        r = 0.045 * scale * big
        for fx in (0.38, 0.62):
            cx, cyy = tr((fx, 0.55))
            d.ellipse([cx - r, cyy - r, cx + r, cyy + r], fill=face)
        # улыбка: дуга по нижней половине эллипса
        cx, cyy = tr((0.5, 0.63))
        rx = 0.10 * scale * big
        ry = 0.06 * scale * big
        w = max(2, int(0.04 * scale * big))
        d.arc([cx - rx, cyy - ry, cx + rx, cyy + ry], 12, 168, fill=face, width=w)
        for ang in (12, 168):
            ex = cx + (rx - w / 2) * math.cos(math.radians(ang))
            ey = cyy + (ry - w / 2) * math.sin(math.radians(ang))
            d.ellipse([ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2], fill=face)
    return img.resize((size, size), Image.LANCZOS)


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def legacy(size, round_):
    ss = 4
    big = size * ss
    bg = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(bg)
    if round_:
        d.ellipse([0, 0, big - 1, big - 1], fill=GREEN)
    else:
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.22), fill=GREEN)
    bg = bg.resize((size, size), Image.LANCZOS)
    bg.alpha_composite(draw_mark(size, 0.78, ORANGE, LEAF, DARK))
    return bg


def main():
    for name, px in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
        save(legacy(px, False), f"{RES}/mipmap-{name}/ic_launcher.png")
        save(legacy(px, True), f"{RES}/mipmap-{name}/ic_launcher_round.png")
    for name, px in (("mdpi", 108), ("hdpi", 162), ("xhdpi", 216), ("xxhdpi", 324), ("xxxhdpi", 432)):
        save(draw_mark(px, 0.66, ORANGE, LEAF, DARK), f"{RES}/mipmap-{name}/ic_launcher_foreground.png")
    # значок в строке состояния: белый силуэт, лицо вырезано
    for name, px in (("mdpi", 24), ("hdpi", 36), ("xhdpi", 48), ("xxhdpi", 72), ("xxxhdpi", 96)):
        ss = 4
        big = px * ss
        layer = draw_mark(big, 1.0, (255, 255, 255, 255), (255, 255, 255, 255), (0, 0, 0, 0))
        # вырезаем лицо
        mask = draw_mark(big, 1.0, (0, 0, 0, 0), (0, 0, 0, 0), (255, 255, 255, 255))
        a = layer.getchannel("A")
        cut = mask.getchannel("A")
        a = Image.composite(Image.new("L", a.size, 0), a, cut)
        layer.putalpha(a)
        layer = layer.resize((px, px), Image.LANCZOS)
        save(layer, f"{RES}/drawable-{name}/ic_stat_fitty.png")
    # крупный значок уведомления
    big = Image.new("RGBA", (256, 256), GREEN)
    big.alpha_composite(draw_mark(256, 0.8, ORANGE, LEAF, DARK))
    save(big, f"{RES}/drawable-nodpi/ic_large_fitty.png")
    # мастер-картинка
    master = Image.new("RGBA", (1024, 1024), GREEN)
    master.alpha_composite(draw_mark(1024, 0.74, ORANGE, LEAF, DARK))
    save(master, "assets/icon/app_icon.png")
    print("icons ok")


if __name__ == "__main__":
    main()
