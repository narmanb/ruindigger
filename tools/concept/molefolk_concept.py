"""Molefolk character concept sheet (chunk E preview, not a game asset).

    python3 tools/concept/molefolk_concept.py docs/concepts/molefolk.png

Pixel art on the game's 32x32 character grid, shown beside the player for
scale. When residents are implemented, move the drawing into
tools/assetgen/gen_sprites.py and generate frames there.
"""
from __future__ import annotations

import sys

from PIL import Image, ImageDraw

FW = 32
SCALE = 6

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
}


class Canvas:
    def __init__(self, w: int, h: int) -> None:
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def px(self, x: int, y: int, c: str) -> None:
        self.d.point((x, y), fill=C[c])

    def rect(self, x: int, y: int, w: int, h: int, c: str) -> None:
        self.d.rectangle((x, y, x + w - 1, y + h - 1), fill=C[c])

    def oval(self, x: int, y: int, w: int, h: int, c: str) -> None:
        self.d.ellipse((x, y, x + w - 1, y + h - 1), fill=C[c])


def body(c: Canvas, ox: int, feet: int) -> None:
    """Round, neckless mole body facing right; (ox) is the body centre."""
    # Outline, fur and belly.
    c.oval(ox - 8, feet - 17, 17, 17, "ink")
    c.oval(ox - 7, feet - 16, 15, 15, "fur1")
    c.oval(ox - 7, feet - 16, 11, 10, "fur2")
    c.oval(ox - 2, feet - 10, 9, 9, "belly")
    # Fur texture.
    for x, y in ((-5, -13), (-3, -9), (-6, -7), (-1, -14), (2, -12)):
        c.px(ox + x, feet + y, "fur0")
    # Chunky rounded snout and a big pink nose, pointing right.
    c.oval(ox + 3, feet - 14, 10, 7, "ink")
    c.oval(ox + 4, feet - 13, 8, 5, "fur2")
    c.rect(ox + 5, feet - 10, 5, 1, "belly")
    c.oval(ox + 10, feet - 14, 5, 5, "ink")
    c.oval(ox + 11, feet - 13, 3, 3, "pink")
    c.px(ox + 11, feet - 13, "pink2")
    # Tiny eye with a glint, just behind the snout.
    c.rect(ox + 2, feet - 15, 2, 2, "eye")
    c.px(ox + 3, feet - 15, "shine")
    # Whiskers.
    for wy in (-13, -11):
        c.px(ox + 15, feet + wy, "claw")
        c.px(ox + 16, feet + wy - 1, "claw")
    # Feet.
    for fx in (ox - 5, ox + 1):
        c.rect(fx, feet - 1, 5, 2, "pink")
        c.px(fx + 4, feet, "claw")


def hand(c: Canvas, x: int, y: int) -> None:
    """Big spade claws: the mole's signature."""
    c.rect(x - 1, y - 1, 6, 5, "ink")
    c.rect(x, y, 4, 3, "pink")
    for k in range(3):
        c.px(x + 4, y + k, "claw")
        c.px(x + 5, y + k, "claw")


def miner(c: Canvas, ox: int, feet: int) -> None:
    body(c, ox, feet)
    # Overalls with straps and a brass button.
    c.rect(ox - 6, feet - 8, 12, 7, "teal")
    c.rect(ox - 6, feet - 8, 12, 1, "teal2")
    c.rect(ox - 4, feet - 12, 2, 4, "teal")
    c.rect(ox + 2, feet - 12, 2, 4, "teal")
    c.px(ox - 3, feet - 8, "brass")
    c.px(ox + 3, feet - 8, "brass")
    # Helmet with a lamp.
    c.oval(ox - 7, feet - 21, 13, 8, "ink")
    c.oval(ox - 6, feet - 20, 11, 7, "helm")
    c.rect(ox - 5, feet - 19, 4, 2, "helm2")
    c.rect(ox - 8, feet - 15, 15, 2, "helm")
    c.rect(ox + 3, feet - 19, 3, 3, "lamp")
    hand(c, ox + 5, feet - 6)


def trader(c: Canvas, ox: int, feet: int) -> None:
    # Backpack of pots behind the body.
    c.rect(ox - 12, feet - 17, 7, 13, "ink")
    c.rect(ox - 11, feet - 16, 5, 11, "pack")
    c.rect(ox - 11, feet - 12, 5, 1, "pack2")
    c.oval(ox - 12, feet - 21, 5, 5, "pot")
    c.oval(ox - 9, feet - 22, 4, 4, "teal2")
    body(c, ox, feet)
    # Scarf.
    c.rect(ox - 6, feet - 11, 12, 3, "scarf")
    c.rect(ox - 6, feet - 11, 12, 1, "scarf2")
    c.rect(ox - 5, feet - 8, 3, 4, "scarf")
    # Soft cap.
    c.oval(ox - 6, feet - 20, 10, 5, "ink")
    c.oval(ox - 5, feet - 19, 8, 4, "scarf2")
    hand(c, ox + 5, feet - 5)
    # A little lantern held out front.
    c.rect(ox + 11, feet - 6, 1, 2, "ink")
    c.rect(ox + 10, feet - 4, 3, 4, "lamp")


def builder(c: Canvas, ox: int, feet: int) -> None:
    body(c, ox, feet)
    # Apron and tool belt.
    c.rect(ox - 5, feet - 9, 10, 8, "apron")
    c.rect(ox - 5, feet - 9, 10, 1, "apron2")
    c.rect(ox - 7, feet - 6, 14, 2, "belt")
    c.px(ox - 4, feet - 6, "brass")
    # Hard hat with a brim.
    c.rect(ox - 6, feet - 21, 11, 6, "ink")
    c.rect(ox - 5, feet - 20, 9, 5, "hat")
    c.rect(ox - 4, feet - 20, 3, 2, "hat2")
    c.rect(ox - 8, feet - 16, 15, 2, "hat")
    # Hammer raised in the claw.
    c.rect(ox - 11, feet - 14, 2, 10, "pack2")
    c.rect(ox - 13, feet - 16, 6, 3, "steel")
    hand(c, ox + 5, feet - 6)


def main(out: str) -> None:
    player = Image.open("assets/gen/player.png").crop((0, 0, FW, FW))
    cols = 4
    pad = 4
    sheet = Image.new("RGBA", (cols * (FW + pad) + pad, FW + pad * 2), (34, 28, 26, 255))
    floor = Image.new("RGBA", (sheet.width, 2), (80, 60, 44, 255))
    sheet.paste(floor, (0, FW + pad - 1))
    sheet.alpha_composite(player, (pad, pad))
    for i, draw in enumerate((miner, trader, builder)):
        cv = Canvas(FW, FW)
        draw(cv, 15, 30)
        sheet.alpha_composite(cv.im, (pad + (i + 1) * (FW + pad), pad))
    big = sheet.resize((sheet.width * SCALE, sheet.height * SCALE), Image.NEAREST)
    labels = ["digger (scale)", "molefolk miner", "molefolk trader", "molefolk builder"]
    canvas = Image.new("RGBA", (big.width, big.height + 26), (22, 22, 36, 255))
    canvas.paste(big, (0, 0))
    d = ImageDraw.Draw(canvas)
    for i, text in enumerate(labels):
        d.text((i * (FW + pad) * SCALE + pad * SCALE + 4, big.height + 6), text, fill=(240, 226, 192))
    canvas.save(out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "molefolk_concept.png")
