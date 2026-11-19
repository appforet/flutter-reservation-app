"""メニューの画像（assets/images/menu/*.png）を描いて書き出す。

画像はこのスクリプトで一から描いたもので、外部の素材は使っていない（出どころは
assets/images/menu/README.md）。描き直したいときは、このスクリプトを直して実行する。

    python3 tool/images/generate_menu_images.py

Pillow（PIL）が必要（pip install Pillow）。アプリのビルドやテストには使わない。
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

# 書き出す大きさ（横 4: 縦 3）。なめらかにするため、SCALE 倍で描いてから縮める。
WIDTH, HEIGHT = 800, 600
SCALE = 3

OUT_DIR = Path(__file__).resolve().parents[2] / "assets" / "images" / "menu"

# アプリの基調色（teal）に合わせた、落ち着いた色。
BG_TOP = (226, 242, 239)
BG_BOTTOM = (200, 228, 223)
FIGURE = (255, 255, 255)
FIGURE_SHADOW = (150, 196, 189)
ACCENT = (240, 140, 110)
LEAF = (78, 154, 140)


def s(v: float) -> int:
    return round(v * SCALE)


def new_canvas() -> Image.Image:
    img = Image.new("RGB", (s(WIDTH), s(HEIGHT)))
    draw = ImageDraw.Draw(img)
    for y in range(s(HEIGHT)):
        t = y / (s(HEIGHT) - 1)
        color = tuple(round(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM))
        draw.line([(0, y), (s(WIDTH), y)], fill=color)
    # 背景の大きな円（やわらかい奥行き）
    draw.ellipse([s(250), s(70), s(550), s(370)], fill=(236, 247, 245))
    return img


def capsule(draw: ImageDraw.ImageDraw, p1, p2, width: float, fill) -> None:
    """2 点を結ぶ、端の丸い太い線（手足・胴）。"""
    (x1, y1), (x2, y2) = p1, p2
    draw.line([(s(x1), s(y1)), (s(x2), s(y2))], fill=fill, width=s(width))
    r = width / 2
    for x, y in (p1, p2):
        draw.ellipse([s(x - r), s(y - r), s(x + r), s(y + r)], fill=fill)


def figure(img: Image.Image, limbs, head, torso_width=70) -> None:
    """人の形（白）を、影を付けて描く。limbs は (p1, p2, 太さ) の並び。"""
    shadow = Image.new("L", img.size, 0)
    sd = ImageDraw.Draw(shadow)
    body = Image.new("L", img.size, 0)
    bd = ImageDraw.Draw(body)
    for layer, offset in ((sd, 8), (bd, 0)):
        for p1, p2, w in limbs:
            capsule(
                layer,
                (p1[0], p1[1] + offset),
                (p2[0], p2[1] + offset),
                w,
                255,
            )
        hx, hy, hr = head
        layer.ellipse(
            [s(hx - hr), s(hy - hr + offset), s(hx + hr), s(hy + hr + offset)],
            fill=255,
        )
    shadow = shadow.filter(ImageFilter.GaussianBlur(s(6)))
    img.paste(Image.new("RGB", img.size, FIGURE_SHADOW), mask=shadow)
    img.paste(Image.new("RGB", img.size, FIGURE), mask=body)


def glow(img: Image.Image, cx: float, cy: float, rx: float, ry: float) -> None:
    """施術する部位の、ぼかした丸い印。"""
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).ellipse(
        [s(cx - rx), s(cy - ry), s(cx + rx), s(cy + ry)], fill=200
    )
    mask = mask.filter(ImageFilter.GaussianBlur(s(14)))
    img.paste(Image.new("RGB", img.size, ACCENT), mask=mask)


def standing() -> tuple[list, tuple]:
    """正面を向いて立つ人。"""
    limbs = [
        ((400, 215), (400, 345), 92),  # 胴
        ((372, 225), (338, 340), 34),  # 左腕
        ((428, 225), (462, 340), 34),  # 右腕
        ((380, 360), (372, 500), 40),  # 左足
        ((420, 360), (428, 500), 40),  # 右足
        ((400, 175), (400, 205), 30),  # 首
    ]
    head = (400, 140, 40)
    return limbs, head


def save(img: Image.Image, name: str) -> None:
    out = img.resize((WIDTH, HEIGHT), Image.LANCZOS)
    out.save(OUT_DIR / name, optimize=True)


def draw_full_body() -> None:
    img = new_canvas()
    limbs, head = standing()
    # 全身をやわらかく包む光
    glow(img, 400, 320, 150, 230)
    figure(img, limbs, head)
    save(img, "full_body.png")


def draw_shoulder_neck() -> None:
    img = new_canvas()
    limbs, head = standing()
    figure(img, limbs, head)
    glow(img, 400, 205, 95, 45)
    save(img, "shoulder_neck.png")


def draw_lower_back() -> None:
    img = new_canvas()
    limbs, head = standing()
    figure(img, limbs, head)
    glow(img, 400, 335, 70, 40)
    save(img, "lower_back.png")


def draw_legs() -> None:
    img = new_canvas()
    limbs, head = standing()
    figure(img, limbs, head)
    glow(img, 400, 440, 75, 85)
    save(img, "legs.png")


def draw_stretch() -> None:
    img = new_canvas()
    # 両腕を上に伸ばし、体を少し横に倒した人
    tilt = math.radians(8)

    def rot(x: float, y: float) -> tuple[float, float]:
        cx, cy = 400, 360
        dx, dy = x - cx, y - cy
        return (
            cx + dx * math.cos(tilt) - dy * math.sin(tilt),
            cy + dx * math.sin(tilt) + dy * math.cos(tilt),
        )

    limbs = [
        (rot(400, 230), rot(400, 345), 92),  # 胴
        (rot(372, 222), rot(318, 92), 34),  # 左腕（斜め上へ）
        (rot(428, 222), rot(482, 92), 34),  # 右腕（斜め上へ）
        ((385, 360), (350, 500), 40),  # 左足（開く）
        ((415, 360), (450, 500), 40),  # 右足（開く）
        (rot(400, 190), rot(400, 215), 30),  # 首
    ]
    hx, hy = rot(400, 132)
    figure(img, limbs, (hx, hy, 38))
    # 伸びの向きを表す弧
    d = ImageDraw.Draw(img)
    for i, r in enumerate((250, 285)):
        d.arc(
            [s(400 - r), s(330 - r), s(400 + r), s(330 + r)],
            start=285 + i * 4,
            end=335 - i * 4,
            fill=ACCENT,
            width=s(8),
        )
    save(img, "stretch.png")


def draw_default() -> None:
    img = new_canvas()
    d = ImageDraw.Draw(img)
    # 種類を選んでいないメニュー用: 葉を 3 枚重ねた、落ち着いた印
    for angle in (-35, 0, 35):
        leaf = Image.new("L", img.size, 0)
        ld = ImageDraw.Draw(leaf)
        ld.ellipse([s(365), s(150), s(435), s(390)], fill=255)
        leaf = leaf.rotate(angle, center=(s(400), s(390)))
        img.paste(Image.new("RGB", img.size, LEAF), mask=leaf)
    d.ellipse([s(385), s(375), s(415), s(405)], fill=FIGURE)
    d.rounded_rectangle([s(300), s(430), s(500), s(446)], s(8), fill=FIGURE_SHADOW)
    save(img, "default.png")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    draw_full_body()
    draw_shoulder_neck()
    draw_lower_back()
    draw_legs()
    draw_stretch()
    draw_default()


if __name__ == "__main__":
    main()
