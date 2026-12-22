#!/usr/bin/env python3
"""秋葉原タイルセット画像から、マップ描画用の個別画像を切り出す。

使い方:
    pip install pillow
    python3 tools/extract_akihabara_tiles.py

入力: assets/tiles/akihabara/tileset.webp（透過背景のパーツ集）
出力: assets/tiles/akihabara/<名前>.png
座標は tileset.webp 上のピクセル (left, top, right, bottom)。
地形タイルは正方形に、オブジェクトは透過を保ったまま余白を詰めて書き出す。
"""
import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
DIR = ROOT / "assets" / "tiles" / "akihabara"
SRC = DIR / "tileset.webp"
TILE_SIZE = 48

# 地形タイル（マス全体を覆う）
TILES = {
    "street": (670, 207, 713, 250),  # 車道（アスファルト）
    "alley": (116, 7, 170, 61),  # 石畳
    "shop": (166, 678, 216, 728),  # 店内の床（白いタイル）
    "shelf": (69, 470, 130, 517),  # 商品棚
    "entrance": (45, 395, 105, 455),  # 駅の入口
    "wall_1": (505, 330, 552, 377),  # ビル外壁（ロゴのない雑居ビル）
    "wall_2": (568, 345, 625, 402),
    "wall_3": (635, 340, 697, 402),
    "wall_4": (712, 335, 770, 393),
}

# エスカレーターは車道の上に段差のパーツを重ねる
ESCALATOR = (528, 471, 558, 520)

# 資源オブジェクト（透過付き、マス内に縦横比を保って描く）
OBJECTS = {
    "junk_box": (237, 466, 291, 515),  # 段ボールの山
    "pc_tower": (716, 521, 749, 574),  # 業務用機器
    "cable_bundle": (138, 468, 174, 514),  # 巻いたケーブル
    "pallet_pile": (77, 527, 130, 563),  # 木製パレット
    "concrete_rubble": (398, 187, 426, 218),  # 岩・瓦礫
    "steel_junk": (330, 467, 374, 512),  # ドラム缶
    "planter": (446, 573, 501, 617),  # 植え込み
    "food_stall": (938, 381, 986, 448),  # 屋台
}


def tile(src: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    return src.crop(box).resize((TILE_SIZE, TILE_SIZE), Image.LANCZOS)


def trimmed(src: Image.Image, box: tuple[int, int, int, int]) -> Image.Image:
    im = src.crop(box)
    bbox = im.getchannel("A").point(lambda a: 255 if a > 16 else 0).getbbox()
    return im.crop(bbox) if bbox else im


def main() -> None:
    src = Image.open(SRC).convert("RGBA")
    for name, box in TILES.items():
        tile(src, box).save(DIR / f"{name}.png", optimize=True)
    esc = tile(src, TILES["street"])
    steps = trimmed(src, ESCALATOR)
    scale = TILE_SIZE * 0.9 / max(steps.size)
    steps = steps.resize((round(steps.width * scale), round(steps.height * scale)), Image.LANCZOS)
    esc.alpha_composite(steps, ((TILE_SIZE - steps.width) // 2, (TILE_SIZE - steps.height) // 2))
    esc.save(DIR / "escalator.png", optimize=True)
    for name, box in OBJECTS.items():
        trimmed(src, box).save(DIR / f"obj_{name}.png", optimize=True)
    print(f"wrote {len(TILES) + 1 + len(OBJECTS)} images to {DIR}")


if __name__ == "__main__":
    main()
