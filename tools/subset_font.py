#!/usr/bin/env python3
"""ゲーム内で使う文字だけを含む日本語フォントのサブセットを作る（Web ビルドの軽量化）。

使い方:
    pip install fonttools
    python3 tools/subset_font.py <元フォント.ttf>

data/ と scripts/ の全文字 + ASCII + ひらがな・カタカナ + 記号を収録する。
テキストを追加したら再実行すること。
"""
import pathlib
import sys

from fontTools import subset

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "fonts" / "MPLUS1p-Regular-subset.ttf"


def collect_chars() -> str:
    chars = set()
    for pattern in ("data/**/*.json", "scripts/**/*.gd", "scenes/**/*.tscn"):
        for path in ROOT.glob(pattern):
            chars.update(path.read_text(encoding="utf-8"))
    chars.update(chr(c) for c in range(0x20, 0x7F))      # ASCII
    chars.update(chr(c) for c in range(0x3000, 0x3040))  # CJK 記号・句読点
    chars.update(chr(c) for c in range(0x3040, 0x30A0))  # ひらがな
    chars.update(chr(c) for c in range(0x30A0, 0x3100))  # カタカナ
    chars.update(chr(c) for c in range(0xFF01, 0xFF5F))  # 全角英数記号
    chars.update("★☆♥♡×・…→←↑↓")
    return "".join(sorted(c for c in chars if c.isprintable()))


def main() -> None:
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(1)
    text = collect_chars()
    options = subset.Options()
    options.layout_features = ["*"]
    font = subset.load_font(sys.argv[1], options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(text=text)
    subsetter.subset(font)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    subset.save_font(font, str(OUT), options)
    print(f"{OUT} ({OUT.stat().st_size} bytes, {len(text)} chars)")


if __name__ == "__main__":
    main()
