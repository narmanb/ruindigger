"""Lizardfolk guard sprites (chunk F1, art pass 2).

    python3 tools/assetgen/gen_lizardfolk.py   ->  assets/gen/lizardfolk.png

Source art lives in tools/assetgen/source/lizardfolk/ (see its README):
  rd_still.png  48x32   Retro Diffusion still, facing right
  rd_idle.png   4x2 grid of 48x48 frames (RD animation of the still)
  rd_walk.png   4x2 grid of 48x48 frames (RD animation of the still)
  rd_windup.png 50x28   RD keyframe: two-handed spear drawn back
  rd_thrust.png 58x28   RD keyframe: two-handed lunging thrust

This script only post-processes those files: it applies the fixes the owner
asked for (tail trimmed, original yellow eye), lays the attack out from the
two keyframes (windup x2, jab x2, recover) with the lunge done by offsets,
draws the hiss, hurt and stun frames from the still, and recolours the whole
set for the ochre row. Nothing in assets/gen is edited by hand.

Frames are 64x48, facing right. The 48x48 RD frames sit at x=0; feet rest on
row 47 and the torso centre is x=28 (Lizardfolk.SPR_CX). The extra 16 columns
in front leave room for the spear thrust.

Columns: idle0..7, walk0..7, hiss, windup0, windup1, jab0, jab1, recover,
hurt, stun. Rows: jade, ochre.
"""
from __future__ import annotations

import colorsys
import os

from PIL import Image

from art_common import OUT

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "lizardfolk")

FW = 64
FH = 48
BASE_Y = 16   # the 48x32 still sits this far down a 48x48 RD frame
COLS = (["idle%d" % i for i in range(8)] + ["walk%d" % i for i in range(8)]
        + ["hiss", "windup0", "windup1", "jab0", "jab1", "recover", "hurt", "stun"])

INK = (6, 6, 5, 255)
EYE = (244, 197, 95, 255)
PUPIL = (124, 75, 51, 255)
MOUTH = (120, 28, 30, 255)
MOUTH_L = (178, 58, 60, 255)
TOOTH = (232, 222, 190, 255)
STAR = (255, 240, 150, 255)
CREST_MAX_Y = BASE_Y + 11   # crest rows in the frame; the mouth is lower

# Attack keyframes are offset so their heads line up with the standing guard
# (crest centre x~30): the windup sits back, the thrust lunges forward.
WINDUP_X = 4
THRUST_X = 8


def load(name: str) -> Image.Image:
    return Image.open(os.path.join(SRC, name)).convert("RGBA")


def fix_still(im: Image.Image) -> Image.Image:
    """Owner's fixes: tail three pixels shorter, original yellow eye."""
    im = im.copy()
    for y in range(im.height):
        for x in range(7):
            im.putpixel((x, y), (0, 0, 0, 0))
    for y in (26, 27, 28):
        im.putpixel((7, y), INK)
    im.putpixel((29, 11), EYE)
    im.putpixel((30, 11), PUPIL)
    return im


def grid(im: Image.Image, n: int, size: int = 48) -> list[Image.Image]:
    cols = im.width // size
    return [im.crop(((i % cols) * size, (i // cols) * size, (i % cols + 1) * size, (i // cols + 1) * size))
            for i in range(n)]


def palette_of(images: list[Image.Image]) -> list[tuple]:
    seen = set()
    for im in images:
        for p in im.get_flattened_data() if hasattr(im, "get_flattened_data") else im.getdata():
            if p[3] > 0:
                seen.add(p[:3])
    return sorted(seen)


def family(c: tuple) -> str:
    r, g, b = c[:3]
    if max(r, g, b) < 40:
        return "ink"
    if r > 1.6 * g and r > 90:
        return "red"
    if g > r + 8:
        return "green"
    if r > b + 30:
        return "warm"
    return "neutral"


def snap(im: Image.Image, pal: list[tuple]) -> Image.Image:
    """Map every pixel to the nearest colour the guard already uses, so RD
    keyframes (which came back a brighter green) match the idle frames.
    Nearest by luma-weighted distance, keeping a little extra weight on luma."""
    out = im.copy()
    px = out.load()
    cache: dict[tuple, tuple] = {}
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            k = (r, g, b)
            if k not in cache:
                # snap within a colour family, so the crest never turns into
                # loincloth brown and the loincloth never turns spear grey
                fam = family(k)
                cands = [c for c in pal if family(c) == fam] or pal

                def dist(c: tuple) -> float:
                    dl = (0.3 * (r - c[0]) + 0.59 * (g - c[1]) + 0.11 * (b - c[2]))
                    return 0.3 * (r - c[0]) ** 2 + 0.59 * (g - c[1]) ** 2 + 0.11 * (b - c[2]) ** 2 + 2 * dl * dl
                cache[k] = min(cands, key=dist)
            px[x, y] = cache[k] + (a,)
    return out


def keyframe(name: str, ox: int, pal: list[tuple]) -> Image.Image:
    """An RD attack keyframe (28 px tall), feet on the frame's bottom row,
    shifted ox px right so the head lines up with the standing guard, and
    snapped to the guard's palette."""
    im = snap(load(name), pal)
    f = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    f.alpha_composite(im, (ox, FH - im.height))
    return f


def place(layer: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    out.alpha_composite(layer, (dx, BASE_Y + dy))
    return out


def hiss(still: Image.Image) -> Image.Image:
    """Jaw drops a pixel to show a red mouth and teeth."""
    im = still.copy()
    jaw = [(x, y, still.getpixel((x, y))) for y in range(14, 17) for x in range(28, 37)]
    for x, y, _ in jaw:
        im.putpixel((x, y), (0, 0, 0, 0))
    for x, y, c in jaw:
        if c[3] > 0:
            im.putpixel((x, y + 1), c)
    for x in range(29, 35):
        im.putpixel((x, 14), MOUTH if x < 32 else MOUTH_L)
    im.putpixel((35, 14), INK)
    im.putpixel((34, 13), TOOTH)
    im.putpixel((33, 15), TOOTH)
    im.putpixel((31, 15), TOOTH)
    return place(im, 0, 0)


def hurt(still: Image.Image) -> Image.Image:
    """Recoils back a pixel, eye squeezed shut."""
    im = still.copy()
    im.putpixel((29, 11), INK)
    im.putpixel((30, 11), INK)
    im.putpixel((28, 11), INK)
    return place(im, -2, 1)


def stun(still: Image.Image) -> Image.Image:
    im = still.copy()
    im.putpixel((29, 11), INK)
    im.putpixel((30, 11), PUPIL)
    f = place(im, 0, 1)
    for sx, sy in ((22, 16), (30, 13), (37, 17)):
        for ddx, ddy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            f.putpixel((sx + ddx, sy + ddy), STAR)
    return f


def frames_jade() -> list[Image.Image]:
    still = fix_still(load("rd_still.png"))
    out: list[Image.Image] = []
    for fr in grid(load("rd_idle.png"), 8) + grid(load("rd_walk.png"), 8):
        f = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
        f.alpha_composite(fr, (0, 0))
        out.append(f)
    pal = palette_of([still] + out)
    out.append(hiss(still))
    # windup: both hands draw the spear back, body rocking onto the back leg
    out.append(keyframe("rd_windup.png", WINDUP_X, pal))
    out.append(keyframe("rd_windup.png", WINDUP_X - 2, pal))
    # jab: lunge, both arms driving the spear forward, then hold
    out.append(keyframe("rd_thrust.png", THRUST_X - 1, pal))
    out.append(keyframe("rd_thrust.png", THRUST_X, pal))
    # recover: back into the two-handed ready pose before standing up again
    out.append(keyframe("rd_windup.png", WINDUP_X, pal))
    out.append(hurt(still))
    out.append(stun(still))
    assert len(out) == len(COLS)
    return out


def ochre(im: Image.Image) -> Image.Image:
    """Second guard look: green scales -> ochre, red crest -> teal. Greens are
    squeezed into a narrow ochre band so light lime scales don't wrap to pink.
    Only the crest (above the mouth) turns teal; the hiss mouth stays red."""
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            deg = h * 360
            if 75 <= deg <= 175 and s > 0.25:
                nh = (36 + (deg - 140) * 0.15) / 360
                ns = min(1.0, s * 1.15)
                v = min(1.0, v * 1.12)
            elif (deg < 15 or deg > 340) and s > 0.45 and y <= CREST_MAX_Y:
                nh = 178 / 360
                ns = s * 0.85
            else:
                continue
            nr, ng, nb = colorsys.hsv_to_rgb(nh % 1.0, ns, v)
            px[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
    return out


def main() -> None:
    jade = frames_jade()
    sheet = Image.new("RGBA", (FW * len(COLS), FH * 2), (0, 0, 0, 0))
    for i, f in enumerate(jade):
        sheet.alpha_composite(f, (i * FW, 0))
        sheet.alpha_composite(ochre(f), (i * FW, FH))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "lizardfolk.png"))
    print("lizardfolk.png", sheet.size)


if __name__ == "__main__":
    main()
