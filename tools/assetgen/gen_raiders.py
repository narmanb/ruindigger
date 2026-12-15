"""Mole raider sprites (chunk F2).

    python3 tools/assetgen/gen_raiders.py   ->  assets/gen/raider.png

Art: Retro Diffusion source in tools/assetgen/source/raiders/ (see its README),
laid out as a sheet here. Without that folder the script falls back to the old
molefolk placeholder recoloured into a rougher crew. Rows: scrapper (drill gun)
and bruiser (sledgehammer).

48x32 frames like the molefolk: feet on row 31, centred on x=18.
Columns: idle0..7, walk0..7, windup (the wave pose: tool raised), swing
(lunging a few pixels forward), hurt (the flinch pose), stun.
"""
from __future__ import annotations

import colorsys
import os

from PIL import Image

import gen_molefolk as M
from art_common import OUT

ROWS = [("scrapper", "miner"), ("bruiser", "builder")]
COLS = ["idle%d" % i for i in range(8)] + ["walk%d" % i for i in range(8)] + ["windup", "swing", "hurt", "stun"]
STAR = (255, 240, 150, 255)
STREAK = (236, 230, 214, 150)


def recolour(im: Image.Image) -> Image.Image:
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0 or max(r, g, b) < 40:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            deg = h * 360
            if 150 <= deg <= 200 and s > 0.2:           # teal overalls -> rust red
                h, s = 6 / 360, min(1.0, s * 1.3)
            elif 15 <= deg <= 60 and s > 0.55 and v > 0.6:  # bright hats -> iron
                s, v = 0.08, v * 0.62
            elif 30 <= deg <= 60 and s < 0.45 and v > 0.6:   # cream apron -> dirty grey
                s, v = 0.1, v * 0.7
            else:
                v *= 0.82                                    # darker, scruffier fur
            nr, ng, nb = colorsys.hsv_to_rgb(h, s, v)
            px[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
    return out


def swing(still: Image.Image) -> Image.Image:
    f = M.stand(still)
    lunge = Image.new("RGBA", f.size, (0, 0, 0, 0))
    lunge.alpha_composite(f, (3, 0))
    for i, x in enumerate((6, 10, 14)):
        lunge.putpixel((x, 14 + i), STREAK)
        lunge.putpixel((x - 1, 14 + i), STREAK)
    return lunge


def stun(still: Image.Image) -> Image.Image:
    f = still.copy() if still.size == (M.FW, M.FH) else M.stand(still)
    for sx, sy in ((10, 4), (18, 1), (26, 4)):
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            f.putpixel((sx + dx, sy + dy), STAR)
    return f


def frames(outfit: str) -> list[Image.Image]:
    mole = M.frames(outfit)        # idle x8, walk x8, wave, flinch, burrow
    still = M.load(outfit + "_still.png")
    out = mole[:16] + [mole[16], swing(still), mole[17], stun(still)]
    assert len(out) == len(COLS)
    return [recolour(f) for f in out]


SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "raiders")


def _grid(name: str) -> list[Image.Image]:
    """8 frames of a 4x2 grid of 48x48 RD frames, the bottom 32 rows of each."""
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    return [im.crop(((i % 4) * 48, (i // 4) * 48 + 16, (i % 4) * 48 + 48, (i // 4) * 48 + 48)) for i in range(8)]


def lift(im: Image.Image, k: float = 1.35) -> Image.Image:
    """The RD art is dark; camps are dimly lit, so brighten it a little (outline pixels stay dark)."""
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a and max(r, g, b) > 50:
                px[x, y] = (min(255, round(r * k)), min(255, round(g * k)), min(255, round(b * k)), a)
    return out


def rd_frames(row: str) -> list[Image.Image]:
    def load(n: str) -> Image.Image:
        return Image.open(os.path.join(SRC, "%s_%s.png" % (row, n))).convert("RGBA")

    still = load("still")
    out = _grid(row + "_idle.png") + _grid(row + "_walk.png") + [load("windup"), load("swing"), load("hurt")]
    return [lift(f) for f in out] + [stun(lift(still))]


def main() -> None:
    sheet = Image.new("RGBA", (M.FW * len(COLS), M.FH * len(ROWS)), (0, 0, 0, 0))
    for r, (_, outfit) in enumerate(ROWS):
        row_name = ROWS[r][0]
        fr = rd_frames(row_name) if os.path.isdir(SRC) else frames(outfit)
        assert len(fr) == len(COLS)
        for c, f in enumerate(fr):
            sheet.alpha_composite(f, (c * M.FW, r * M.FH))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "raider.png"))
    print("raider.png", sheet.size)


if __name__ == "__main__":
    main()
