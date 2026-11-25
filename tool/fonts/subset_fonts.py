"""同梱のフォント（assets/fonts/）を作り直すスクリプト（要件 4、技術的な決定 2）。

google/fonts の決まったコミットから元のフォントと OFL のライセンスを取り、
使う文字に絞ったサブセットの .ttf を assets/fonts/ に書く。

  python3 tool/fonts/subset_fonts.py

必要なもの: Python 3、fontTools（`python3 -m pip install fonttools`）、curl。

絞る文字の範囲:
  - ASCII の印字できる文字（U+0020〜U+007E）
  - JIS X 0208 の全文字（非漢字（かな・記号・英数・ギリシャ文字・キリル文字・罫線）、
    第 1 水準・第 2 水準の漢字）
  - Windows・macOS で使える JIS X 0208 の外の文字（CP932 の NEC 特殊文字・NEC 選定
    IBM 拡張文字・IBM 拡張文字。① № ㈱ や、名前に使う 髙 﨑 など 448 文字）。
    お客さんの名前やメニュー名など、利用者が入れる文字を出せるようにするため
  - 上に入らない、よく使う記号（¥ ～ − など。EXTRA_CHARACTERS）
  - アプリが出す文字: lib/ の ARB と Dart のファイル、初期データ（tool/firebase/src/）に
    書かれている文字。上の範囲から漏れた文字があっても、ここで拾う

Noto Sans JP は可変フォント（wght の軸）なので、400・500・700 の固定の太さを
取り出してから絞る（Flutter の fonts の weight で太さを選べるようにするため）。
"""

from __future__ import annotations

import hashlib
import io
import pathlib
import subprocess
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT_DIR = ROOT / "assets" / "fonts"

# google/fonts のコミット。元のフォントを変えるときは、ここと SHA256 を直す。
GOOGLE_FONTS_COMMIT = "b46ed7e334ae7aaf3c6b9c446e087d57de39ff7d"
BASE_URL = f"https://raw.githubusercontent.com/google/fonts/{GOOGLE_FONTS_COMMIT}/ofl"

SOURCES = {
    "zen_medium": (
        "zenmarugothic/ZenMaruGothic-Medium.ttf",
        "3cfdb98a13571ede17fcc769f5093a97c38b80a7b9b2ab754a26b4d822092b3b",
    ),
    "zen_bold": (
        "zenmarugothic/ZenMaruGothic-Bold.ttf",
        "fe24426b9c8b5523a0146a8235c8674eccf0493af354a53ec895c3596d9eb745",
    ),
    "zen_ofl": (
        "zenmarugothic/OFL.txt",
        "2a20cf7ce1909d8ee1e949095d340f7d7656705f7c810a2d6faf56800ad0cb3d",
    ),
    "noto_variable": (
        "notosansjp/NotoSansJP%5Bwght%5D.ttf",
        "c2f3b4d463500a2ddcd3849cded1fceeb9fd6d1c32e6cbecd568453ba50fc68f",
    ),
    "noto_ofl": (
        "notosansjp/OFL.txt",
        "1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9",
    ),
}

# JIS X 0208 に入らない、よく使う文字。
EXTRA_CHARACTERS = (
    "¥"  # ¥（円の記号）
    " "  # ノーブレークスペース
    "·"  # ·
    "–"  # –
    "−"  # −（マイナス）
    "…"  # …
    "№"  # №
    "™"  # ™
    "、。"  # 、。（念のため）
    "～"  # ～（全角のチルダ）
    "￠￡￢￤"  # ￠￡￢￤
)


def fetch(key: str) -> bytes:
    path, expected = SOURCES[key]
    # Python の証明書の設定に左右されないよう、取得は curl に任せる。
    data = subprocess.run(
        ["curl", "-sSfL", f"{BASE_URL}/{path}"], check=True, capture_output=True
    ).stdout
    actual = hashlib.sha256(data).hexdigest()
    if actual != expected:
        sys.exit(f"{path} の SHA256 が違います: {actual}")
    return data


def jis_x_0208_characters() -> set[str]:
    """EUC-JP の 2 バイトの領域（JIS X 0208 の 1〜94 区）を読んで、全文字を集める。"""
    characters = set()
    for row in range(0xA1, 0xFF):
        for cell in range(0xA1, 0xFF):
            try:
                characters.add(bytes([row, cell]).decode("euc_jp"))
            except UnicodeDecodeError:
                pass
    return characters


def cp932_extension_characters() -> set[str]:
    """CP932 の 13 区（NEC 特殊文字）、89〜92 区（NEC 選定 IBM 拡張）、
    115〜119 区（IBM 拡張）の文字を集める。"""
    characters = set()
    for lead in [0x87, 0xED, 0xEE, 0xFA, 0xFB, 0xFC]:
        for trail in [*range(0x40, 0x7F), *range(0x80, 0xFD)]:
            try:
                characters.add(bytes([lead, trail]).decode("cp932"))
            except UnicodeDecodeError:
                pass
    return characters


def app_characters() -> set[str]:
    """アプリが画面に出しうる文字（ARB・Dart・初期データに書かれた文字）。"""
    files = [
        *ROOT.glob("lib/**/*.arb"),
        *[p for p in ROOT.glob("lib/**/*.dart") if "/gen/" not in p.as_posix()],
        *ROOT.glob("tool/firebase/src/**/*.ts"),
    ]
    characters = set()
    for file in files:
        characters.update(file.read_text(encoding="utf-8"))
    # 改行などの制御文字は除く。
    return {c for c in characters if c.isprintable() or c == "　"}


def build_character_set() -> set[str]:
    characters = {chr(code) for code in range(0x20, 0x7F)}
    characters |= jis_x_0208_characters()
    characters |= cp932_extension_characters()
    characters |= set(EXTRA_CHARACTERS)
    characters |= app_characters()
    return characters


def subset_font(font: TTFont, characters: set[str], out: pathlib.Path) -> set[str]:
    """[font] を [characters] に絞って [out] に書く。フォントにない文字を返す。"""
    cmap = font.getBestCmap()
    missing = {c for c in characters if ord(c) not in cmap}
    options = subset.Options()
    # 既定の機能（合字・位置の調整など）だけを残す。縦書きや字形の切り替え（"*"）を
    # 残すと、使わない字形が 1,000 以上入る。
    options.name_IDs = ["*"]
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.hinting = False
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=[ord(c) for c in characters - missing])
    subsetter.subset(font)
    font.save(out)
    return missing


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    characters = build_character_set()
    print(f"文字の数: {len(characters)}")

    outputs: list[tuple[pathlib.Path, set[str]]] = []
    for key, name in [
        ("zen_medium", "ZenMaruGothic-Medium.ttf"),
        ("zen_bold", "ZenMaruGothic-Bold.ttf"),
    ]:
        out = OUT_DIR / name
        outputs.append((out, subset_font(TTFont(io.BytesIO(fetch(key))), characters, out)))

    noto = fetch("noto_variable")
    for weight, name in [
        (400, "NotoSansJP-Regular.ttf"),
        (500, "NotoSansJP-Medium.ttf"),
        (700, "NotoSansJP-Bold.ttf"),
    ]:
        font = instancer.instantiateVariableFont(
            TTFont(io.BytesIO(noto)),
            {"wght": weight},
            updateFontNames=True,
        )
        out = OUT_DIR / name
        outputs.append((out, subset_font(font, characters, out)))

    (OUT_DIR / "ZenMaruGothic-OFL.txt").write_bytes(fetch("zen_ofl"))
    (OUT_DIR / "NotoSansJP-OFL.txt").write_bytes(fetch("noto_ofl"))

    # アプリが出す文字は、本文のフォント（Noto Sans JP）に必ず入っていること。
    app_missing = set()
    total = 0
    for out, missing in outputs:
        size = out.stat().st_size
        total += size
        print(f"{out.name}: {size:,} バイト（フォントにない文字 {len(missing)} 個）")
        if out.name.startswith("NotoSansJP"):
            app_missing |= missing & app_characters()
    print(f"合計: {total:,} バイト")
    if app_missing:
        listing = " ".join(f"U+{ord(c):04X}" for c in sorted(app_missing))
        sys.exit(f"アプリの文字のうち、Noto Sans JP にない文字があります: {listing}")


if __name__ == "__main__":
    main()
