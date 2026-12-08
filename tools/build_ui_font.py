"""Regenerate the settings glyph atlas with Pillow and Noto Sans SC."""
import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("font", type=Path, help="Path to NotoSansSC-VF.ttf")
    args = parser.parse_args()
    directory = Path(__file__).resolve().parents[1] / "i18n"
    catalog = json.loads((directory / "settings.json").read_text(encoding="utf-8"))
    chars = {chr(i) for i in range(32, 127)}
    for row in catalog.values():
        chars.update(row["en"] + row["zh-CN"])
    chars.update(catalog["language.name"]["ja"])
    chars.discard("\n")
    chars = sorted(chars)

    font = ImageFont.truetype(str(args.font), 12)
    font.set_variation_by_axes([500])
    atlas = Image.new("P", (256, 16 * math.ceil(len(chars) / 16)))
    atlas.putpalette([shade for shade in range(256) for _ in range(3)])
    advances = []
    for i, char in enumerate(chars):
        mask = Image.new("L", (16, 16))
        ImageDraw.Draw(mask).text((0, -1), char, font=font, fill=255)
        ink = mask.point(lambda value: 51 * round(value / 51))
        if char != " " and (not ink.getbbox() or bytes(font.getmask(char)) == bytes(font.getmask("\U0010ffff"))):
            raise ValueError(f"Missing glyph {char!r}")
        atlas.paste(Image.frombytes("P", ink.size, ink.tobytes()), (16 * (i % 16), 16 * (i // 16)))
        advances.append(max(round(font.getlength(char)), (ink.getbbox() or (0,) * 4)[2]))
    atlas.save(directory / "ui.bmp")
    metrics = {"chars": "".join(chars), "advances": advances}
    (directory / "metrics.json").write_text(json.dumps(metrics, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
