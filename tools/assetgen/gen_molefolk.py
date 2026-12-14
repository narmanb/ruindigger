"""Molefolk resident sprites (chunk E).

    python3 tools/assetgen/gen_molefolk.py   ->  assets/gen/molefolk.png

32x32 frames on the player's grid, facing right, feet on y=30, body centred
on x=15. Columns: idle0, idle1, walk0..walk3, wave, flinch, burrow.
Rows: miner, trader, builder. Drawn from the approved concept
(docs/concepts/molefolk.png).
"""
from __future__ import annotations

import os

from PIL import Image, ImageDraw

from art_common import OUT

FW = 32
COLS = ["idle0", "idle1", "walk0", "walk1", "walk2", "walk3", "wave", "flinch", "burrow"]
ROWS = ["miner", "trader", "builder"]

C = {
    "ink": (22, 22, 36),
    "fur0": (52, 36, 28), "fur1": (74, 52, 38), "fur2": (104, 76, 54), "belly": (128, 98, 72),
    "pink": (232, 138, 154), "pink2": (246, 176, 186), "claw": (240, 220, 200),
    "eye": (14, 12, 18), "shine": (255, 255, 255),
    "helm": (226, 156, 48), "helm2": (250, 196, 92), "lamp": (255, 240, 171),
    "teal": (63, 127, 122), "teal2": (89, 166, 156), "brass": (231, 194, 122),
    "scarf": (196, 90, 122), "scarf2": (226, 130, 156), "pack": (101, 69, 54), "pack2": (188, 121, 80),
    "hat": (217, 112, 58), "hat2": (240, 160, 90), "belt": (60, 44, 34), "steel": (129, 164, 160),
    "apron": (200, 178, 132), "apron2": (226, 208, 166), "pot": (156, 74, 36),
    "dirt": (120, 90, 60), "dirt2": (150, 116, 80),
}


class Canvas:
    def __init__(self) -> None:
        self.im = Image.new("RGBA", (FW, FW), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def px(self, x: int, y: int, c: str) -> None:
        self.d.point((x, y), fill=C[c])

    def rect(self, x: int, y: int, w: int, h: int, c: str) -> None:
        if w > 0 and h > 0:
            self.d.rectangle((x, y, x + w - 1, y + h - 1), fill=C[c])

    def oval(self, x: int, y: int, w: int, h: int, c: str) -> None:
        self.d.ellipse((x, y, x + w - 1, y + h - 1), fill=C[c])


def body(c: Canvas, ox: int, top: int, feet: int, squint: bool = False) -> None:
    """Round neckless body. `top` lets idle and walk frames bob by a pixel."""
    h = feet - top
    c.oval(ox - 8, top, 17, h, "ink")
    c.oval(ox - 7, top + 1, 15, h - 2, "fur1")
    c.oval(ox - 7, top + 1, 11, h - 7, "fur2")
    c.oval(ox - 2, top + 7, 9, h - 8, "belly")
    for x, y in ((-5, 4), (-3, 8), (-6, 10), (-1, 3), (2, 5)):
        c.px(ox + x, top + y, "fur0")
    # Snout, nose, eye and whiskers.
    c.oval(ox + 3, top + 3, 10, 7, "ink")
    c.oval(ox + 4, top + 4, 8, 5, "fur2")
    c.rect(ox + 5, top + 7, 5, 1, "belly")
    c.oval(ox + 10, top + 3, 5, 5, "ink")
    c.oval(ox + 11, top + 4, 3, 3, "pink")
    c.px(ox + 11, top + 4, "pink2")
    if squint:
        c.rect(ox + 1, top + 3, 3, 1, "eye")
    else:
        c.rect(ox + 2, top + 2, 2, 2, "eye")
        c.px(ox + 3, top + 2, "shine")
    for wy in (4, 6):
        c.px(ox + 15, top + wy, "claw")
        c.px(ox + 16, top + wy - 1, "claw")


def feet(c: Canvas, ox: int, y: int, phase: int) -> None:
    """phase -1 stands still; 0..3 is a walk cycle."""
    offs = [(0, 0), (-1, 1), (0, 0), (1, -1)][phase] if phase >= 0 else (0, 0)
    for i, fx in enumerate((ox - 5, ox + 1)):
        dx = offs[i]
        lift = 1 if (phase in (1, 3) and i == (phase // 2)) else 0
        c.rect(fx + dx, y - 1 - lift, 5, 2, "pink")
        c.px(fx + dx + 4, y - lift, "claw")


def hand(c: Canvas, x: int, y: int) -> None:
    c.rect(x - 1, y - 1, 6, 5, "ink")
    c.rect(x, y, 4, 3, "pink")
    for k in range(3):
        c.px(x + 4, y + k, "claw")
        c.px(x + 5, y + k, "claw")


def outfit(c: Canvas, row: str, ox: int, top: int, feet_y: int) -> None:
    if row == "miner":
        c.rect(ox - 6, feet_y - 8, 12, 7, "teal")
        c.rect(ox - 6, feet_y - 8, 12, 1, "teal2")
        c.rect(ox - 4, top + 5, 2, feet_y - 8 - top - 5, "teal")
        c.rect(ox + 2, top + 5, 2, feet_y - 8 - top - 5, "teal")
        c.px(ox - 3, feet_y - 8, "brass")
        c.px(ox + 3, feet_y - 8, "brass")
        c.oval(ox - 7, top - 4, 13, 8, "ink")
        c.oval(ox - 6, top - 3, 11, 7, "helm")
        c.rect(ox - 5, top - 2, 4, 2, "helm2")
        c.rect(ox - 8, top + 2, 15, 2, "helm")
        c.rect(ox + 3, top - 2, 3, 3, "lamp")
    elif row == "trader":
        c.rect(ox - 6, top + 6, 12, 3, "scarf")
        c.rect(ox - 6, top + 6, 12, 1, "scarf2")
        c.rect(ox - 5, top + 9, 3, 4, "scarf")
        c.oval(ox - 6, top - 3, 10, 5, "ink")
        c.oval(ox - 5, top - 2, 8, 4, "scarf2")
    else:
        c.rect(ox - 5, feet_y - 9, 10, 8, "apron")
        c.rect(ox - 5, feet_y - 9, 10, 1, "apron2")
        c.rect(ox - 7, feet_y - 6, 14, 2, "belt")
        c.px(ox - 4, feet_y - 6, "brass")
        c.rect(ox - 6, top - 4, 11, 6, "ink")
        c.rect(ox - 5, top - 3, 9, 5, "hat")
        c.rect(ox - 4, top - 3, 3, 2, "hat2")
        c.rect(ox - 8, top + 1, 15, 2, "hat")


def backpack(c: Canvas, row: str, ox: int, top: int) -> None:
    if row == "trader":
        c.rect(ox - 12, top, 7, 13, "ink")
        c.rect(ox - 11, top + 1, 5, 11, "pack")
        c.rect(ox - 11, top + 5, 5, 1, "pack2")
        c.oval(ox - 12, top - 4, 5, 5, "pot")
        c.oval(ox - 9, top - 5, 4, 4, "teal2")
    elif row == "builder":
        c.rect(ox - 11, top + 3, 2, 10, "pack2")
        c.rect(ox - 13, top + 1, 6, 3, "steel")


def frame(row: str, col: str) -> Image.Image:
    c = Canvas()
    ox = 15
    feet_y = 30
    top = 13
    phase = -1
    if col == "idle1":
        top = 14
    elif col.startswith("walk"):
        phase = int(col[-1])
        top = 13 + (1 if phase in (1, 3) else 0)
    if col == "burrow":
        # Half sunk into a dirt mound, claws digging.
        c.oval(ox - 12, feet_y - 6, 25, 9, "ink")
        backpack(c, row, ox, top + 8)
        body(c, ox, top + 8, feet_y + 6, squint=True)
        outfit(c, row, ox, top + 8, feet_y + 6)
        c.oval(ox - 12, feet_y - 5, 25, 8, "dirt")
        for x in (-9, -4, 2, 7):
            c.px(ox + x, feet_y - 4, "dirt2")
        hand(c, ox + 7, feet_y - 9)
        hand(c, ox - 12, feet_y - 9)
        return c.im
    flinch = col == "flinch"
    if flinch:
        top = 15
    backpack(c, row, ox, top + 2)
    body(c, ox, top, feet_y, squint=flinch)
    outfit(c, row, ox, top, feet_y)
    feet(c, ox, feet_y, phase)
    if col == "wave":
        hand(c, ox + 7, top - 3)
    elif flinch:
        hand(c, ox + 4, top - 2)
        hand(c, ox - 9, top - 1)
    else:
        swing = [0, 1, 0, -1][phase] if phase >= 0 else 0
        hand(c, ox + 5 + swing, feet_y - 6)
    if row == "trader" and not flinch and col != "wave":
        c.rect(ox + 11, feet_y - 6, 1, 2, "ink")
        c.rect(ox + 10, feet_y - 4, 3, 4, "lamp")
    return c.im


def main() -> None:
    sheet = Image.new("RGBA", (FW * len(COLS), FW * len(ROWS)), (0, 0, 0, 0))
    for r, row in enumerate(ROWS):
        for k, col in enumerate(COLS):
            sheet.alpha_composite(frame(row, col), (k * FW, r * FW))
    os.makedirs(OUT, exist_ok=True)
    sheet.save(os.path.join(OUT, "molefolk.png"))


if __name__ == "__main__":
    main()
