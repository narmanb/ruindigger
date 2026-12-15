"""Outpost station sprites from Retro Diffusion source art.

    python3 tools/assetgen/gen_outpost.py  ->  assets/gen/outpost/<station>.png

Source art is in tools/assetgen/source/outpost/ (see its README). This only trims
each image to its content, leaving the bottom row on the floor, so the game can
stand it on the ground by its bottom centre.
"""
from __future__ import annotations

import colorsys
import os

from PIL import Image

from art_common import OUT

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "outpost")
DST = os.path.join(OUT, "outpost")
STATIONS = ["missions", "upgrades", "contracts", "demolitions", "supply"]
# building front and lift: pieces drawn over a code-drawn wall; the strips and the
# wall tile are full-bleed and are copied as they are, the rest are trimmed to content
PIECES = ["facade_window", "facade_sign", "facade_louver", "facade_vent", "headframe", "lift_cage", "gen_generator", "gen_tank", "gen_breaker", "gen_manifold", "ceil_girder", "yard_crate", "yard_barrel", "yard_pipes", "yard_sign", "yard_cache", "yard_lamp", "yard_cart"]
FULL = ["wall_tile", "ceiling_tile", "floor_tile", "facade_door", "facade_wall", "facade_parapet", "facade_found"]


GEAR_BOX = (22, 10, 37, 25)    # upgrades: the gear is cut out so the game can spin it
GEAR_R = 7.5


def split_gear(im: Image.Image) -> tuple[Image.Image, Image.Image]:
    """Return (upgrades with the gear's disc filled flat, the gear disc on its own)."""
    x0, y0, x1, y1 = GEAR_BOX
    cx, cy = (x1 - x0) / 2.0, (y1 - y0) / 2.0
    gear = im.crop(GEAR_BOX)
    px = gear.load()
    # panel colour = the darkest common colour in the ring just outside the teeth
    ring = []
    for y in range(y0 - 2, y1 + 2):
        for x in range(x0 - 2, x1 + 2):
            d = ((x + 0.5 - x0 - cx) ** 2 + (y + 0.5 - y0 - cy) ** 2) ** 0.5
            if GEAR_R + 0.6 < d < GEAR_R + 2.2 and 0 <= x < im.width and 0 <= y < im.height:
                ring.append(im.getpixel((x, y)))
    ring.sort(key=lambda c: sum(c[:3]))
    panel = ring[len(ring) // 3]
    base = im.copy()
    bp = base.load()
    for y in range(gear.height):
        for x in range(gear.width):
            d = ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) ** 0.5
            if d <= GEAR_R:
                bp[x0 + x, y0 + y] = panel
            else:
                px[x, y] = (0, 0, 0, 0)
    return base, gear


def main() -> None:
    os.makedirs(DST, exist_ok=True)
    for n in STATIONS:
        im = Image.open(os.path.join(SRC, n + ".png")).convert("RGBA")
        im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
        if n == "demolitions":            # no lit fuse: drop the metal tip of the fuse
            px = im.load()
            for y in range(0, 8):
                for x in range(0, 6):
                    if px[x, y][3] and px[x, y][:3] == (0xAF, 0x9D, 0xC1):
                        px[x, y] = (0, 0, 0, 0)
        if n == "upgrades":
            im, gear = split_gear(im)
            gear.save(os.path.join(DST, "upgrades_gear.png"))
        im.save(os.path.join(DST, n + ".png"))
        print(n, im.size)

    for n in PIECES + FULL:
        im = Image.open(os.path.join(SRC, n + ".png")).convert("RGBA")
        if n == "headframe":              # RD filled the gaps between braces with purple; clear it
            px = im.load()
            for y in range(im.height):
                for x in range(im.width):
                    r, g, b, a = px[x, y]
                    h, sat, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
                    if a and 0.72 < h < 0.92 and sat > 0.35 and v > 0.3:
                        px[x, y] = (0, 0, 0, 0)
        if n in PIECES:
            im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox())
        im.save(os.path.join(DST, n + ".png"))
        print(n, im.size)


if __name__ == "__main__":
    main()
