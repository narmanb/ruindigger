"""Molefolk resident sprites (chunk E, art pass 2).

    python3 tools/assetgen/gen_molefolk.py   ->  assets/gen/molefolk.png

Source art is Retro Diffusion output in tools/assetgen/source/molefolk/ (see
its README). Each outfit has:
  <outfit>_still.png   34x28  the design, facing right
  <outfit>_idle.png    4x2 grid of 48x48 frames (RD animation of the still)
  <outfit>_walk.png    4x2 grid of 48x48 frames (RD animation of the still)
  <outfit>_wave.png    34x28  RD Core keyframe: greeting wave
  <outfit>_flinch.png  34x28  RD Core keyframe: flinching in fright

This script only post-processes those files. It crops the RD animation frames
to the game frame, snaps the keyframes to each outfit's colours, places them
on the same feet line, and draws the burrow frame (sunk into a dirt mound)
from the still.

Frames are 48x32, facing right. Feet rest on row 31, centred on x=18
(Molefolk.SPR_CX). Columns: idle0..7, walk0..7, wave, flinch, burrow.
Rows: miner, trader, builder, prisoner (the raider-camp captive).
"""
from __future__ import annotations

import os

from PIL import Image, ImageDraw

from art_common import OUT, grid, palette_of, snap

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "molefolk")

FW = 48
FH = 32
FEET_X = 18
CROP_Y = 16   # the RD 48x48 frames have the feet on row 47; keep the bottom 32 rows
ROWS = ["miner", "trader", "builder", "prisoner"]   # prisoner: raider-camp captive (chunk G)
COLS = ["idle%d" % i for i in range(8)] + ["walk%d" % i for i in range(8)] + ["wave", "flinch", "burrow"]

INK = (6, 6, 5, 255)
DIRT = (120, 90, 60, 255)
DIRT_L = (150, 116, 80, 255)
DIRT_D = (88, 64, 44, 255)


def load(name: str) -> Image.Image:
    return Image.open(os.path.join(SRC, name)).convert("RGBA")


def feet_x(im: Image.Image) -> float:
    """Mean x of the bottom two rows: where the creature stands."""
    bb = im.getbbox()
    xs = [x for y in range(bb[3] - 2, bb[3]) for x in range(im.width) if im.getpixel((x, y))[3]]
    return sum(xs) / len(xs)


def stand(im: Image.Image) -> Image.Image:
    """A 34x28 still or keyframe placed on the frame's feet line."""
    f = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    bb = im.getbbox()
    f.alpha_composite(im, (round(FEET_X - feet_x(im)), FH - bb[3]))
    return f


def burrow(still: Image.Image) -> Image.Image:
    """Half sunk into a dirt mound: the top of the still pokes out of it."""
    f = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    top = still.crop((0, 0, still.width, 14))
    bb = still.getbbox()
    f.alpha_composite(top, (round(FEET_X - feet_x(still)), FH - 20))
    d = ImageDraw.Draw(f)
    d.ellipse((FEET_X - 15, FH - 10, FEET_X + 15, FH + 6), fill=INK)
    d.ellipse((FEET_X - 14, FH - 9, FEET_X + 14, FH + 6), fill=DIRT)
    d.ellipse((FEET_X - 11, FH - 8, FEET_X + 7, FH - 3), fill=DIRT_L)
    d.line((FEET_X - 13, FH - 1, FEET_X + 13, FH - 1), fill=DIRT_D)
    for x, y in ((FEET_X - 17, FH - 3), (FEET_X + 16, FH - 4), (FEET_X + 18, FH - 7)):
        d.rectangle((x, y, x + 1, y + 1), fill=DIRT_L, outline=INK)
    return f


def frames(outfit: str) -> list[Image.Image]:
    still = load(outfit + "_still.png")
    out: list[Image.Image] = []
    for fr in grid(load(outfit + "_idle.png"), 8) + grid(load(outfit + "_walk.png"), 8):
        out.append(fr.crop((0, CROP_Y, FW, CROP_Y + FH)))
    pal = palette_of([still] + out)
    out.append(stand(snap(load(outfit + "_wave.png"), pal)))
    out.append(stand(snap(load(outfit + "_flinch.png"), pal)))
    out.append(burrow(still))
    assert len(out) == len(COLS)
    return out


def main() -> None:
    sheet = Image.new("RGBA", (FW * len(COLS), FH * len(ROWS)), (0, 0, 0, 0))
    for r, outfit in enumerate(ROWS):
        for c, f in enumerate(frames(outfit)):
            sheet.alpha_composite(f, (c * FW, r * FH))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "molefolk.png"))
    print("molefolk.png", sheet.size)


if __name__ == "__main__":
    main()
