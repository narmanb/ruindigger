"""Outpost station sprites from Retro Diffusion source art.

    python3 tools/assetgen/gen_outpost.py  ->  assets/gen/outpost/<station>.png

Source art is in tools/assetgen/source/outpost/ (see its README). This only trims
each image to its content, leaving the bottom row on the floor, so the game can
stand it on the ground by its bottom centre.
"""
from __future__ import annotations

import os

from PIL import Image

from art_common import OUT

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "outpost")
DST = os.path.join(OUT, "outpost")
STATIONS = ["missions", "upgrades", "contracts", "demolitions", "supply"]


def main() -> None:
    os.makedirs(DST, exist_ok=True)
    for n in STATIONS:
        im = Image.open(os.path.join(SRC, n + ".png")).convert("RGBA")
        im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
        im.save(os.path.join(DST, n + ".png"))
        print(n, im.size)


if __name__ == "__main__":
    main()
