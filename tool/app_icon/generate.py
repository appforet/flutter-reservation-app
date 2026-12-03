"""アプリのアイコンと起動画面の元画像を作るスクリプト（要件 6）。

デザイン案の「アプリアイコン・ロゴ」の A 案（docs/2-basic-design/design/AppIcon.dc.html）と
「スプラッシュ」（docs/2-basic-design/design/Main.dc.html）の寸法・色をそのまま写して、
tool/app_icon/images/ に元画像を書く。各プラットフォームの画像は、この元画像から
flutter_launcher_icons と flutter_native_splash（設定は pubspec.yaml の下）で作る。
ふだんは、ここまでをまとめて行う `sh tool/app_icon/regenerate.sh` を実行する。

  python3 tool/app_icon/generate.py

必要なもの: Python 3、Pillow（`python3 -m pip install pillow`）、
rsvg-convert（`brew install librsvg`）。

書く画像:
  icon.png               1024×1024。A 案（メインカラー地に白い葉と berry の実）。角丸は付けない
                         （iOS は OS が角を丸めるため）。iOS・Web のアイコンに使う
  icon_android_legacy.png  1024×1024。icon.png の角を、デザイン案と同じ割合（180 に対して 40）で丸めたもの。
                         Android 7 までのアイコン（mipmap-*/ic_launcher.png）に使う。アダプティブアイコンより
                         前のランチャーは角を丸めないため
  icon_foreground.png    1024×1024 の透明の地。Android のアダプティブアイコンの前景。
                         ランチャーで見える 72dp（108dp のうち）に対して、デザイン案と同じ 70% の大きさにする
  splash.png             スプラッシュの中央のまとまり（白い角丸の地とロゴ・店名・ローマ字・3 つの点）。
                         地は透明で、4 倍の解像度。iOS と Android 11 までの起動画面に使う
  splash_android12.png   1152×1152 の透明の地に、白い角丸の地とロゴだけ。Android 12 からの起動画面は
                         中央の丸（直径 768）に切り抜いたアイコンしか出せないため、店名などは出せない
  web/splash/splash-{1,2,3,4}x.png  splash.png から 3 つの点を除き、1〜4 倍にしたもの（web/index.html が使う）。
                         点は、読み込み中と分かるよう web/index.html の CSS で描いて動かす

文字は、同梱のフォント（assets/fonts/）で直接描く（rsvg-convert は同梱のフォントを見つけられず、
別の書体に置き換えてしまうため）。CSS の letter-spacing は、最後の文字の後ろにも間隔が付くので、
それも同じにする。
"""

from __future__ import annotations

import pathlib
import subprocess
import tempfile

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "tool/app_icon/images"
WEB_SPLASH_DIR = ROOT / "web/splash"
FONT_DIR = ROOT / "assets/fonts"

# デザイン案の配色「森グリーン」（lib/core/theme/ の AppColors と同じ値）。
PRIMARY = "#3D7A5A"
ACCENT = "#B4472E"
BERRY = "#EE8E72"
SURFACE = "#FFFFFF"
ONP = "#FFFFFF"

# 起動画面の画像の倍率（flutter_native_splash は image を 4 倍の解像度として扱う）。
SPLASH_SCALE = 4


def logo_svg(leaf: str, berry: str) -> str:
    """デザイン案のロゴ（viewBox 64×64 の葉と実）。"""
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
<path d="M31 58 C31 46 32 30 32 13" fill="none" stroke="{leaf}" stroke-width="2.6" stroke-linecap="round"/>
<ellipse cx="32" cy="11" rx="4" ry="8.5" fill="{leaf}"/>
<ellipse cx="24.5" cy="21" rx="3.8" ry="8.5" fill="{leaf}" transform="rotate(-52 24.5 21)"/>
<ellipse cx="39.5" cy="21" rx="3.8" ry="8.5" fill="{leaf}" transform="rotate(52 39.5 21)"/>
<ellipse cx="23.5" cy="32" rx="3.8" ry="8.5" fill="{leaf}" transform="rotate(-58 23.5 32)"/>
<ellipse cx="40.5" cy="32" rx="3.8" ry="8.5" fill="{leaf}" transform="rotate(58 40.5 32)"/>
<circle cx="43" cy="48" r="5" fill="{berry}"/>
<circle cx="50.5" cy="43.5" r="4.4" fill="{berry}"/>
<circle cx="50" cy="52.5" r="4" fill="{berry}"/>
</svg>"""


def render_logo(leaf: str, berry: str, size: int) -> Image.Image:
    """ロゴを size×size の透明の地の画像にする。"""
    with tempfile.TemporaryDirectory() as tmp:
        svg_path = pathlib.Path(tmp) / "logo.svg"
        png_path = pathlib.Path(tmp) / "logo.png"
        svg_path.write_text(logo_svg(leaf, berry), encoding="utf-8")
        subprocess.run(
            ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", str(png_path), str(svg_path)],
            check=True,
        )
        return Image.open(png_path).convert("RGBA")


def paste_center(base: Image.Image, top: Image.Image, cx: float, cy: float) -> None:
    base.alpha_composite(top, (round(cx - top.width / 2), round(cy - top.height / 2)))


def logo_card(scale: int) -> Image.Image:
    """スプラッシュの白い角丸の地（132×132、角丸 36）と、その中のロゴ（92×92、primary の葉と accent の実）。"""
    size = 132 * scale
    card = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(card).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=36 * scale, fill=SURFACE
    )
    paste_center(card, render_logo(PRIMARY, ACCENT, 92 * scale), size / 2, size / 2)
    return card


def make_icon() -> None:
    """A 案: 180 の地に 126 のロゴ（70%）。"""
    size = 1024
    icon = Image.new("RGBA", (size, size), PRIMARY)
    paste_center(icon, render_logo(ONP, BERRY, round(size * 126 / 180)), size / 2, size / 2)
    icon.convert("RGB").save(OUT_DIR / "icon.png")


def make_icon_android_legacy() -> None:
    """Android 7 までのアイコン。角丸の縁がぎざぎざにならないよう、4 倍の大きさで切り抜きの形を描いて縮める。"""
    size = 1024
    icon = Image.open(OUT_DIR / "icon.png").convert("RGBA")
    mask = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, size * 4 - 1, size * 4 - 1), radius=round(size * 4 * 40 / 180), fill=255
    )
    icon.putalpha(mask.resize((size, size), Image.LANCZOS))
    icon.save(OUT_DIR / "icon_android_legacy.png")


def make_icon_foreground() -> None:
    """アダプティブアイコンの前景。108dp の画像のうち、見えるのは中央の 72dp。"""
    size = 1024
    foreground = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    logo_size = round(size * (72 / 108) * (126 / 180))
    paste_center(foreground, render_logo(ONP, BERRY, logo_size), size / 2, size / 2)
    foreground.save(OUT_DIR / "icon_foreground.png")


def text_image(text: str, font_file: str, font_size: int, spacing_em: float, color: str, opacity: float, scale: int) -> Image.Image:
    """1 行の文字を、CSS の line-height: normal と letter-spacing のとおりに描く。"""
    font = ImageFont.truetype(str(FONT_DIR / font_file), font_size * scale)
    ascent, descent = font.getmetrics()
    spacing = font_size * spacing_em * scale
    width = sum(font.getlength(ch) + spacing for ch in text)
    image = Image.new("RGBA", (round(width), ascent + descent), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    alpha = round(255 * opacity)
    x = 0.0
    for ch in text:
        draw.text((x, ascent), ch, font=font, fill=color + f"{alpha:02X}", anchor="ls")
        x += font.getlength(ch) + spacing
    return image


def make_splash() -> Image.Image:
    """スプラッシュの中央のまとまりを splash.png に書き、Web 用に点を除いたものを返す。
    デザイン案では flex の縦並びで、間隔は 22（地と文字）、8（店名とローマ字）、
    22 + 40（文字と点）。まとまりが画面の上下の中央に来るので、
    画像の上下の余白を同じにして、画像の中央とまとまりの中央をそろえる。"""
    s = SPLASH_SCALE
    card = logo_card(s)
    title = text_image("ななかまど整体", "ZenMaruGothic-Bold.ttf", 30, 0.12, ONP, 1.0, s)
    romaji = text_image("NANAKAMADO SEITAI", "NotoSansJP-Regular.ttf", 14, 0.2, ONP, 0.9, s)
    dot = 8 * s

    block_height = card.height + 22 * s + title.height + 8 * s + romaji.height + (22 + 40) * s + dot
    # 影（0 12px 32px）が切れないだけの余白。
    pad = 48 * s
    width = 300 * s
    height = block_height + pad * 2
    splash = Image.new("RGBA", (width, height), (0, 0, 0, 0))

    # 影: box-shadow 0 12px 32px rgba(0,0,0,0.18)。CSS のぼかしの半径 32px は、標準偏差 16px のガウスぼかし。
    shadow = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    card_left = (width - card.width) // 2
    ImageDraw.Draw(shadow).rounded_rectangle(
        (card_left, pad + 12 * s, card_left + card.width - 1, pad + 12 * s + card.height - 1),
        radius=36 * s,
        fill=(0, 0, 0, round(255 * 0.18)),
    )
    splash.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(16 * s)))

    y = pad
    splash.alpha_composite(card, (card_left, y))
    y += card.height + 22 * s
    splash.alpha_composite(title, ((width - title.width) // 2, y))
    y += title.height + 8 * s
    splash.alpha_composite(romaji, ((width - romaji.width) // 2, y))
    y += romaji.height + (22 + 40) * s

    # Web の起動画面は、点を web/index.html の CSS で描いて動かすので、点のない画像を使う。
    # 点の位置と大きさは web/index.html の .splash-dots にも書いてある（画像の左上から 130・336、
    # 直径 8、間隔 8）。ロゴ・文字・間隔を変えて点の位置や画像の大きさが変わったら、
    # 下に出す値に合わせて web/index.html の .splash-dots と <img> の width・height も直す。
    without_dots = splash.copy()

    draw = ImageDraw.Draw(splash)
    dots_width = dot * 3 + 8 * s * 2
    x = (width - dots_width) // 2
    for opacity in (1.0, 0.6, 0.3):
        draw.ellipse((x, y, x + dot - 1, y + dot - 1), fill=ONP + f"{round(255 * opacity):02X}")
        x += dot + 8 * s

    print(
        f"Web の起動画面: 画像 {width // s}×{height // s}、"
        f"点の左上 {(width - dots_width) // 2 / s:g}・{y / s:g}（web/index.html の .splash-dots と <img> に合わせる）"
    )

    splash.save(OUT_DIR / "splash.png")
    return without_dots


def make_splash_android12() -> None:
    """Android 12 からの起動画面のアイコン（1152×1152、直径 768 の丸に収める）。
    xxxhdpi（4 倍）なので、白い角丸の地はデザイン案と同じ 132dp（528px）になる。
    丸で切り抜かれるので、影は付けない。"""
    size = 1152
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    paste_center(image, logo_card(4), size / 2, size / 2)
    image.save(OUT_DIR / "splash_android12.png")


def make_web_splash(splash: Image.Image) -> None:
    WEB_SPLASH_DIR.mkdir(exist_ok=True)
    for scale in (1, 2, 3, 4):
        size = (splash.width * scale // SPLASH_SCALE, splash.height * scale // SPLASH_SCALE)
        splash.resize(size, Image.LANCZOS).save(WEB_SPLASH_DIR / f"splash-{scale}x.png")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_icon()
    make_icon_android_legacy()
    make_icon_foreground()
    make_web_splash(make_splash())
    make_splash_android12()


if __name__ == "__main__":
    main()
