"""Lizardfolk guard sprites (chunk F1).

    python3 tools/assetgen/gen_lizardfolk.py   ->  assets/gen/lizardfolk.png

48x32 frames, facing right, feet on y=30, body centred on x=20 so a spear
thrust has room in front. Columns: idle0, idle1, walk0..walk3, hiss, windup,
jab, hurt, stun. Rows: jade (red crest, bone necklace) and ochre (teal crest,
leather strap). Upright, tail on the ground behind, spear in the front hand.
"""
from __future__ import annotations

import os

from PIL import Image, ImageDraw

from art_common import OUT

FW = 48
FH = 32
COLS = ["idle0", "idle1", "walk0", "walk1", "walk2", "walk3", "hiss", "windup", "jab", "hurt", "stun"]
ROWS = ["jade", "ochre"]

C = {
    "ink": (20, 22, 30),
    "eye": (255, 214, 72), "pupil": (20, 16, 10), "mouth": (178, 58, 72), "tooth": (240, 236, 220),
    "wood": (120, 82, 50), "wood2": (158, 112, 70), "tip": (60, 64, 86), "tip2": (140, 150, 180),
    "bone": (232, 222, 196), "strap": (92, 60, 40), "strap2": (130, 88, 58), "star": (255, 240, 150),
    "cloth": (150, 60, 48), "cloth2": (190, 90, 70),
}
SKIN = {
    "jade": {"s0": (38, 88, 62), "s1": (58, 124, 84), "s2": (92, 160, 104), "belly": (196, 204, 140),
             "crest": (206, 70, 58), "crest2": (240, 120, 80)},
    "ochre": {"s0": (120, 92, 40), "s1": (164, 128, 58), "s2": (200, 166, 86), "belly": (232, 216, 160),
              "crest": (48, 140, 140), "crest2": (90, 190, 180)},
}


class Canvas:
    def __init__(self, row: str) -> None:
        self.im = Image.new("RGBA", (FW, FH), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.pal = dict(C)
        self.pal.update(SKIN[row])

    def px(self, x: int, y: int, c: str) -> None:
        self.d.point((x, y), fill=self.pal[c])

    def rect(self, x: int, y: int, w: int, h: int, c: str) -> None:
        if w > 0 and h > 0:
            self.d.rectangle((x, y, x + w - 1, y + h - 1), fill=self.pal[c])

    def oval(self, x: int, y: int, w: int, h: int, c: str) -> None:
        self.d.ellipse((x, y, x + w - 1, y + h - 1), fill=self.pal[c])

    def poly(self, pts: list[tuple[int, int]], c: str) -> None:
        self.d.polygon(pts, fill=self.pal[c])

    def line(self, a: tuple[int, int], b: tuple[int, int], c: str, w: int = 1) -> None:
        self.d.line((a, b), fill=self.pal[c], width=w)


def tail(c: Canvas, ox: int, hip: int, sway: int) -> None:
    tip = (ox - 18, 29 + (1 if sway else 0))
    c.poly([(ox - 3, hip - 3), (ox - 1, hip + 3), (tip[0] + 2, tip[1] + 1), tip], "ink")
    c.poly([(ox - 3, hip - 2), (ox - 2, hip + 2), (tip[0] + 3, tip[1]), (tip[0] + 1, tip[1] - 1)], "s1")
    for k in range(4):
        c.px(ox - 6 - k * 3, hip + 1 + k, "s0")


def legs(c: Canvas, ox: int, phase: int, crouch: int = 0) -> None:
    """phase -1 stands; 0..3 is a walk cycle. Back-bent lizard legs."""
    offs = [(0, 0), (-3, 3), (0, 0), (3, -3)][phase] if phase >= 0 else (0, 0)
    for i, fx in enumerate((ox - 4, ox + 1)):
        dx = offs[i]
        lift = 2 if (phase in (1, 3) and i == (phase // 2)) else 0
        thigh_y = 22 + crouch
        c.rect(fx - 1, thigh_y - 1, 6, 5, "ink")
        c.rect(fx, thigh_y, 4, 3, "s0" if i == 0 else "s1")
        c.rect(fx + dx, 26 - lift, 4, 4, "ink")
        c.rect(fx + dx + 1, 26 - lift, 2, 3, "s0" if i == 0 else "s1")
        c.rect(fx + dx, 29 - lift, 6, 2, "ink")
        c.rect(fx + dx + 1, 29 - lift, 4, 1, "s2")


def torso(c: Canvas, ox: int, top: int, row: str) -> None:
    c.oval(ox - 6, top, 13, 13, "ink")
    c.oval(ox - 5, top + 1, 11, 11, "s1")
    c.oval(ox - 5, top + 1, 7, 8, "s2")
    c.oval(ox - 1, top + 3, 6, 9, "belly")
    for k in range(3):
        c.rect(ox, top + 5 + k * 3, 4, 1, "s2")
    # Loincloth and gear.
    c.rect(ox - 4, top + 9, 9, 3, "cloth")
    c.rect(ox - 4, top + 9, 9, 1, "cloth2")
    c.rect(ox - 1, top + 12, 3, 2, "cloth")
    if row == "jade":
        for k, (x, y) in enumerate(((-2, 3), (0, 4), (2, 4), (4, 3))):
            c.px(ox + x, top + y, "bone")
    else:
        c.line((ox - 4, top + 2), (ox + 4, top + 9), "strap", 2)
        c.px(ox, top + 5, "strap2")


def head(c: Canvas, ox: int, top: int, hiss: bool, squint: bool, crest_up: bool) -> None:
    hx = ox - 1
    hy = top - 9
    # Crest along the back of the skull: taller when hissing.
    spikes = [(hx - 3, 6), (hx, 8), (hx + 3, 7), (hx + 6, 4)] if crest_up else [(hx - 2, 4), (hx + 1, 5), (hx + 4, 4)]
    for sx, sh in spikes:
        c.poly([(sx - 2, hy + 3), (sx + 2, hy + 3), (sx - 1, hy + 3 - sh)], "ink")
        c.poly([(sx - 1, hy + 3), (sx + 1, hy + 3), (sx - 1, hy + 4 - sh)], "crest")
        c.px(sx - 1, hy + 3 - sh + 2, "crest2")
    c.oval(hx - 3, hy, 12, 11, "ink")
    c.oval(hx - 2, hy + 1, 10, 9, "s1")
    # Long snout.
    jaw = 3 if hiss else 0
    c.poly([(hx + 5, hy + 2), (hx + 15, hy + 4), (hx + 15, hy + 7), (hx + 5, hy + 8)], "ink")
    c.poly([(hx + 5, hy + 3), (hx + 14, hy + 5), (hx + 14, hy + 6), (hx + 5, hy + 7)], "s1")
    c.rect(hx + 6, hy + 3, 6, 1, "s2")
    c.px(hx + 13, hy + 4, "ink")    # nostril
    if hiss:
        c.poly([(hx + 5, hy + 7), (hx + 14, hy + 7 + jaw), (hx + 13, hy + 9 + jaw), (hx + 5, hy + 10)], "ink")
        c.poly([(hx + 6, hy + 7), (hx + 12, hy + 7 + jaw - 1), (hx + 6, hy + 8 + jaw - 1)], "mouth")
        c.px(hx + 9, hy + 7, "tooth")
        c.px(hx + 12, hy + 7, "tooth")
        c.px(hx + 10, hy + 7 + jaw, "tooth")
    else:
        c.rect(hx + 6, hy + 7, 8, 1, "ink")
    if squint:
        c.rect(hx + 2, hy + 4, 3, 1, "ink")
    else:
        c.rect(hx + 2, hy + 3, 3, 3, "eye")
        c.px(hx + 3, hy + 3, "pupil")
        c.px(hx + 3, hy + 4, "pupil")
        c.px(hx + 3, hy + 5, "pupil")


def arm(c: Canvas, x: int, y: int) -> None:
    c.rect(x - 1, y - 1, 5, 5, "ink")
    c.rect(x, y, 3, 3, "s0")
    c.px(x + 3, y + 1, "s2")


def spear_up(c: Canvas, x: int, top: int) -> None:
    c.rect(x - 1, top + 3, 3, 30 - top - 3, "ink")
    c.rect(x, top + 4, 1, 30 - top - 5, "wood2")
    c.poly([(x - 2, top + 4), (x + 2, top + 4), (x, top - 2)], "ink")
    c.poly([(x - 1, top + 3), (x + 1, top + 3), (x, top - 1)], "tip2")
    c.rect(x - 1, top + 5, 3, 1, "cloth")


def spear_flat(c: Canvas, x0: int, x1: int, y: int) -> None:
    c.rect(x0, y - 1, x1 - x0, 3, "ink")
    c.rect(x0 + 1, y, x1 - x0 - 2, 1, "wood2")
    c.poly([(x1 - 1, y - 2), (x1 - 1, y + 2), (x1 + 5, y)], "ink")
    c.poly([(x1, y - 1), (x1, y + 1), (x1 + 4, y)], "tip2")
    c.rect(x1 - 3, y - 1, 1, 3, "cloth")


def frame(row: str, col: str) -> Image.Image:
    c = Canvas(row)
    ox = 20
    top = 12
    phase = -1
    hiss = col == "hiss"
    squint = col in ("hurt", "stun")
    crest_up = col in ("hiss", "windup", "jab")
    crouch = 0
    lean = 0
    if col == "idle1":
        top = 13
    elif col.startswith("walk"):
        phase = int(col[-1])
        top = 12 + (1 if phase in (1, 3) else 0)
    elif col == "windup":
        lean = -2
    elif col == "jab":
        lean = 2
    elif col == "hurt":
        lean = -3
        top = 13
    elif col == "stun":
        top = 15
        crouch = 2
    ox_body = ox + lean
    tail(c, ox_body, 24, phase in (1, 3) or col == "idle1")
    legs(c, ox, phase, crouch)
    torso(c, ox_body, top, row)
    head(c, ox_body, top, hiss, squint, crest_up)
    if col == "windup":
        spear_flat(c, ox_body - 12, ox_body + 8, top + 6)
        arm(c, ox_body - 2, top + 5)
    elif col == "jab":
        spear_flat(c, ox_body - 2, ox_body + 21, top + 6)
        arm(c, ox_body + 7, top + 5)
    elif col == "stun":
        spear_flat(c, ox - 14, ox + 8, 29)
        for sx, sy in ((ox - 5, top - 12), (ox + 3, top - 14), (ox + 9, top - 11)):
            c.px(sx, sy, "star")
            c.px(sx - 1, sy, "star")
            c.px(sx + 1, sy, "star")
            c.px(sx, sy - 1, "star")
            c.px(sx, sy + 1, "star")
    else:
        sx = ox_body + 8 + ([0, 1, 0, -1][phase] if phase >= 0 else 0)
        spear_up(c, sx, top - 10 if col != "hurt" else top - 8)
        arm(c, sx - 1, top + 6)
    return c.im


def main() -> None:
    sheet = Image.new("RGBA", (FW * len(COLS), FH * len(ROWS)), (0, 0, 0, 0))
    for r, row in enumerate(ROWS):
        for k, col in enumerate(COLS):
            sheet.alpha_composite(frame(row, col), (k * FW, r * FH))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "lizardfolk.png"))


if __name__ == "__main__":
    main()
