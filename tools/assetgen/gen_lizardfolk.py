"""Lizardfolk guard sprites (chunk F1, art pass 2).

    python3 tools/assetgen/gen_lizardfolk.py   ->  assets/gen/lizardfolk.png

Source art lives in tools/assetgen/source/lizardfolk/ (see its README):
  rd_still.png  48x32   Retro Diffusion still, facing right
  rd_idle.png   4x2 grid of 48x48 frames (RD animation of the still)
  rd_walk.png   4x2 grid of 48x48 frames (RD animation of the still)

This script only post-processes those files: it applies the fixes the owner
asked for (tail trimmed, original yellow eye), builds the frames RD could not
make well (hiss, spear attack, hurt, stun) from the still, and recolours the
whole set for the ochre row. Nothing in assets/gen is edited by hand.

Frames are 64x48, facing right. The 48x48 RD frames sit at x=0; feet rest on
row 47 and the torso centre is x=28 (Lizardfolk.SPR_CX). The extra 16 columns
in front leave room for the spear thrust.

Columns: idle0..7, walk0..7, hiss, windup0, windup1, jab0, jab1, recover,
hurt, stun. Rows: jade, ochre.
"""
from __future__ import annotations

import colorsys
import math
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
SHAFT = (144, 104, 74, 255)
SHAFT_D = (92, 62, 49, 255)
HEAD = (122, 120, 117, 255)
HEAD_L = (190, 196, 170, 255)
HEAD_D = (96, 97, 93, 255)
EYE = (244, 197, 95, 255)
PUPIL = (124, 75, 51, 255)
MOUTH = (120, 28, 30, 255)
MOUTH_L = (178, 58, 60, 255)
TOOTH = (232, 222, 190, 255)
STAR = (255, 240, 150, 255)
FIST_L = (161, 191, 102, 255)   # the sprite's own scale highlights
FIST = (113, 167, 93, 255)
FAR_ARM = (70, 130, 90, 255)

# The spear in the still: columns 37-41 with its outline, gripped by the hand at (38..39, 17..18).
SPEAR_X = (37, 41)
HAND = [(38, 17), (39, 17), (38, 18), (39, 18)]
HAND_Y = 17
CREST_MAX_Y = BASE_Y + 11   # crest rows in the frame; the mouth is lower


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


def opaque(im: Image.Image, x: int, y: int) -> bool:
    return 0 <= x < im.width and 0 <= y < im.height and im.getpixel((x, y))[3] > 0


def outline(im: Image.Image) -> None:
    """Close any gap in the 1px ink outline (after pixels were moved)."""
    add = []
    for y in range(im.height):
        for x in range(im.width):
            if opaque(im, x, y):
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                if opaque(im, x + dx, y + dy) and im.getpixel((x + dx, y + dy))[:3] != INK[:3] \
                        and sum(im.getpixel((x + dx, y + dy))[:3]) > 40:
                    add.append((x, y))
                    break
    for p in add:
        im.putpixel(p, INK)


def strip_spear(still: Image.Image) -> tuple[Image.Image, Image.Image]:
    """Body without its spear, and the gripping hand on its own layer.

    The shaft leans a little, so it and its outline cover columns 37-41. Only
    the hand and the end of the forearm (column 37, rows 16-19) survive."""
    body = still.copy()
    hand = Image.new("RGBA", still.size, (0, 0, 0, 0))
    for p in HAND:
        hand.putpixel(p, still.getpixel(p))
    for y in range(still.height):
        for x in range(SPEAR_X[0], SPEAR_X[1] + 1):
            if x == 37 and 16 <= y <= 19:
                continue
            body.putpixel((x, y), (0, 0, 0, 0))
    return body, hand


def spear(im: Image.Image, hx: int, hy: int, back: int, front: int, angle: float = 0.0) -> None:
    """Spear through the hand at (hx, hy): `back` px of shaft behind, tip `front` px ahead.
    angle in degrees, positive tips the point up."""
    ca, sa = math.cos(math.radians(angle)), -math.sin(math.radians(angle))
    pts: dict[tuple[int, int], tuple] = {}

    def put(t: float, side: int, c: tuple) -> None:
        x = round(hx + t * ca - side * sa)
        y = round(hy + t * sa + side * ca)
        if (x, y) not in pts or c != INK:
            pts[(x, y)] = c

    for i in range(-back, front - 4):
        put(i, -1, INK)
        put(i, 1, INK)
    for i in range(-back, front - 4):
        put(i, 0, SHAFT if i % 5 else SHAFT_D)
    put(-back - 1, 0, INK)
    # leaf blade: 5 px long, 3 px tall at the base
    for k, (half, c) in enumerate([(1, HEAD_D), (1, HEAD), (1, HEAD_L), (0, HEAD_L), (0, HEAD)]):
        t = front - 4 + k
        for s in range(-half - 1, half + 2):
            put(t, s, INK)
        for s in range(-half, half + 1):
            put(t, s, c if s == 0 else HEAD_D)
    put(front + 1, 0, INK)
    for (x, y), c in pts.items():
        if 0 <= x < im.width and 0 <= y < im.height:
            if c == INK and im.getpixel((x, y))[3] > 0 and im.getpixel((x, y))[:3] != INK[:3]:
                continue   # an outline never paints over the body
            im.putpixel((x, y), c)


def place(layer: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
    out.alpha_composite(layer, (dx, BASE_Y + dy))
    return out


def arm(im: Image.Image, x0: int, x1: int, y: int, skin: tuple, dark: tuple) -> None:
    """Forearm stretched out to the hand: two rows of skin between x0 and x1."""
    for x in range(x0, x1 + 1):
        im.putpixel((x, y), skin)
        im.putpixel((x, y + 1), dark)


def attack(body: Image.Image, hand: Image.Image, dx: int, dy: int, ext: int,
        rear: int, front: int, streak: bool = False) -> Image.Image:
    """One two-handed attack frame. The body is shifted by (dx, dy). The front
    hand reaches `ext` px further forward on a stretched arm; the rear fist grips
    the shaft low, at the front of the belly (column `rear` before the shift).
    The spear runs from the rear fist through the front hand, `front` px past it,
    so it tilts up a little like a thrust from the hip."""
    f = place(body, dx, dy)
    hx, hy = 38 + dx + ext, BASE_Y + HAND_Y + dy
    rx, ry = rear + dx, hy + 3
    skin = hand.getpixel(HAND[0])
    dark = hand.getpixel(HAND[2])
    if ext > 0:
        arm(f, 37 + dx, hx - 1, hy, skin, dark)
    angle = math.degrees(math.atan2(ry - hy, hx - rx))
    spear(f, hx, hy, round(math.hypot(hx - rx, ry - hy)) + 4, front, angle)
    # rear fist on the shaft, forearm angled back up towards the shoulder
    fore = [(rx - 1, ry - 2), (rx - 2, ry - 3)]
    fist = [(rx, ry - 1), (rx + 1, ry - 1), (rx, ry), (rx + 1, ry), (rx, ry + 1), (rx + 1, ry + 1)]
    ring = set()
    for x, y in fore + fist:
        for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ring.add((x + ox, y + oy))
    for q in ring - set(fore) - set(fist):
        f.putpixel(q, INK)
    for x, y in fore:
        f.putpixel((x, y), FAR_ARM)
    for x, y in fist:
        f.putpixel((x, y), FIST_L if y < ry + 1 else FIST)
    f.alpha_composite(hand, (dx + ext, BASE_Y + dy))
    if streak:
        for i in range(3):
            x = hx - 10 - i * 4
            if 0 <= x < FW:
                f.putpixel((x, hy - 4), (230, 230, 220, 120))
                f.putpixel((x - 1, hy - 4), (230, 230, 220, 70))
    outline(f)
    return f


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
    body, hand = strip_spear(still)
    out: list[Image.Image] = []
    for fr in grid(load("rd_idle.png"), 8) + grid(load("rd_walk.png"), 8):
        f = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
        f.alpha_composite(fr, (0, 0))
        out.append(f)
    out.append(hiss(still))
    # windup: rock back and crouch, both hands drawing the spear back
    out.append(attack(body, hand, -1, 0, -2, 28, 7))
    out.append(attack(body, hand, -2, 1, -3, 27, 5))
    # jab: lunge forward with the whole body, both hands driving the spear
    out.append(attack(body, hand, 3, 0, 4, 31, 15, True))
    out.append(attack(body, hand, 4, 0, 5, 31, 16))
    # recover: settle back, point dropping
    out.append(attack(body, hand, 1, 0, 1, 29, 10))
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
