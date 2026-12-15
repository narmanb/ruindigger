"""Plain code-drawn blueprints of the outpost's front and lift: the inputs that
Retro Diffusion redraws (see source/outpost/README.md).

    python3 tools/assetgen/blueprints/outpost_blueprints.py OUTDIR
"""
import os
import sys

from PIL import Image, ImageDraw

OUT = (17, 13, 28, 255)
WALL = (74, 68, 92, 255)
RIB = (90, 83, 110, 255)
DARK = (51, 46, 63, 255)
LIGHT = (124, 108, 166, 255)
AMBER = (201, 138, 62, 255)
AMBER_L = (232, 178, 92, 255)
OR = (224, 112, 40, 255)
Y = (232, 190, 60, 255)
RUST = (92, 42, 20, 255)
RUST_L = (150, 80, 40, 255)


class Pic:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)
        self.w, self.h = w, h

    def r(self, x, y, w, h, c):
        self.d.rectangle([x, y, x + w - 1, y + h - 1], fill=c)

    def hazard(self, x, y, w, h):
        self.r(x, y, w, h, OUT)
        for i in range(0, w, 8):
            for j in range(h):
                for k in range(4):
                    xx = x + i + k + j
                    if x <= xx < x + w:
                        self.d.point((xx, y + j), fill=Y)


def wall(p, top, bottom, pil=6):
    """Corrugated wall between rows top..bottom with a steel pilaster at each end."""
    p.r(0, top, p.w, bottom - top, WALL)
    for x in range(0, p.w, 4):
        p.r(x, top, 1, bottom - top, RIB)
        p.r(x + 2, top, 1, bottom - top, DARK)
    p.r(0, top, pil, bottom - top, LIGHT)
    p.r(pil - 2, top, 2, bottom - top, DARK)
    p.r(p.w - pil, top, pil, bottom - top, LIGHT)
    p.r(p.w - pil, top, 2, bottom - top, DARK)


def parapet(p, y):
    p.r(0, y, p.w, 16, OUT)
    p.r(0, y + 1, p.w, 13, DARK)
    p.r(0, y + 1, p.w, 3, LIGHT)


def foundation(p):
    y = p.h - 12
    p.r(0, y, p.w, 12, OUT)
    p.r(0, y + 1, p.w, 11, DARK)
    p.hazard(0, y + 2, p.w, 4)


def window(p, x, y):
    p.r(x - 3, y - 3, 70, 46, OUT)
    p.r(x, y, 64, 40, AMBER)
    p.r(x, y, 64, 14, AMBER_L)
    p.r(x + 31, y, 2, 40, OUT)
    p.r(x, y + 19, 64, 2, OUT)
    p.r(x - 3, y + 43, 70, 3, LIGHT)


def bay_a():
    p = Pic(192, 192)
    parapet(p, 0)
    wall(p, 16, 180)
    window(p, 24, 60)
    window(p, 104, 60)
    foundation(p)
    return p


def bay_b():
    p = Pic(192, 208)
    for vx in (30, 120):
        p.r(vx, 0, 36, 18, OUT)
        p.r(vx + 1, 1, 34, 16, DARK)
        p.r(vx + 1, 1, 34, 3, LIGHT)
        for i in range(4):
            p.r(vx + 5 + i * 8, 6, 4, 10, OUT)
    parapet(p, 16)
    wall(p, 32, 196)
    window(p, 24, 76)
    window(p, 104, 76)
    p.p = None
    q = Pic(192, 208)
    q.im = p.im
    q.d = p.d
    foundation(q)
    return q


def bay_sign():
    p = Pic(192, 192)
    parapet(p, 0)
    wall(p, 16, 180)
    p.r(32, 28, 128, 34, OUT)
    p.r(34, 30, 124, 30, (20, 16, 28, 255))
    p.r(34, 30, 124, 2, LIGHT)
    for lx in (38, 150):
        p.r(lx, 64, 4, 4, Y)
    p.r(24, 84, 144, 70, DARK)
    p.r(26, 86, 140, 66, RIB)
    for i in range(7):
        p.r(32 + i * 20, 92, 14, 54, OUT)
    foundation(p)
    return p


def door():
    p = Pic(72, 192)
    parapet(p, 0)
    wall(p, 16, 180)
    x = 32
    dh = 64
    dy = 180 - dh
    p.r(x - 7, dy - 9, 46, 9 + dh, OUT)
    p.r(x - 6, dy - 8, 44, 8, LIGHT)
    p.r(x - 6, dy, 6, dh, (88, 80, 108, 255))
    p.r(x + 32, dy, 6, dh, (88, 80, 108, 255))
    p.r(x, dy, 32, dh, (18, 15, 22, 255))
    p.hazard(x - 6, dy - 18, 44, 7)
    p.r(x + 8, dy - 28, 16, 8, OUT)
    p.r(x + 10, dy - 26, 12, 4, AMBER_L)
    foundation(p)
    return p


def el_window():
    p = Pic(72, 52)
    window(p, 4, 3)
    return p


def el_sign():
    p = Pic(136, 38)
    p.r(0, 0, 136, 34, OUT)
    p.r(2, 2, 132, 30, (20, 16, 28, 255))
    p.r(2, 2, 132, 2, LIGHT)
    for lx in (6, 126):
        p.r(lx, 34, 4, 4, Y)
    return p


def el_louver():
    p = Pic(120, 72)
    p.r(0, 0, 120, 72, OUT)
    p.r(2, 2, 116, 68, RIB)
    for i in range(6):
        p.r(8 + i * 18, 8, 12, 56, OUT)
    return p


def el_door():
    p = Pic(72, 100)
    x = 6
    dh = 64
    dy = 100 - dh
    p.r(x - 6, dy - 9 - 0, 44 + 0, 9 + dh, OUT)
    p.r(0, dy - 8, 44, 8, LIGHT)
    p.r(0, dy, 6, dh, (88, 80, 108, 255))
    p.r(38, dy, 6, dh, (88, 80, 108, 255))
    p.r(6, dy, 32, dh, (18, 15, 22, 255))
    p.hazard(0, dy - 18, 44, 7)
    p.r(14, dy - 28, 16, 8, OUT)
    p.r(16, dy - 26, 12, 4, AMBER_L)
    q = Pic(44, 100)
    q.im.paste(p.im.crop((0, 0, 44, 100)))
    return q


def el_vent():
    p = Pic(40, 22)
    p.r(0, 0, 40, 22, OUT)
    p.r(1, 1, 38, 20, DARK)
    p.r(1, 1, 38, 3, LIGHT)
    for i in range(4):
        p.r(5 + i * 8, 6, 4, 13, OUT)
    return p


def el_parapet():
    p = Pic(96, 16)
    parapet(p, 0)
    return p


def el_found():
    p = Pic(96, 16)
    p.r(0, 0, 96, 16, OUT)
    p.r(0, 1, 96, 15, DARK)
    p.r(0, 1, 96, 3, LIGHT)
    p.hazard(0, 8, 96, 5)
    return p


def el_wall():
    p = Pic(96, 96)
    p.r(0, 0, 96, 96, WALL)
    for x in range(0, 96, 4):
        p.r(x, 0, 1, 96, RIB)
        p.r(x + 2, 0, 1, 96, DARK)
    for y in (30, 64):
        p.r(0, y, 96, 3, OUT)
        p.r(0, y, 96, 1, LIGHT)
    return p


def headframe():
    p = Pic(176, 160)
    # two lattice legs leaning in to a top platform
    for side in (0, 1):
        x0 = 8 if side == 0 else 168
        x1 = 56 if side == 0 else 120
        for t in range(0, 4):
            p.d.line([(x0 + (x1 - x0) * 0 + (2 - 4 * side) * t, 158), (x1 + (2 - 4 * side) * t * 0, 24)], fill=OUT)
        p.d.line([(x0, 158), (x1, 24)], fill=RUST_L, width=6)
        p.d.line([(x0 + (4 if side == 0 else -4), 158), (x1 + (4 if side == 0 else -4), 24)], fill=OUT, width=1)
    # cross braces
    for yy in (60, 95, 130):
        f = (yy - 24) / 134.0
        xl = 56 + (8 - 56) * f
        xr = 120 + (168 - 120) * f
        p.d.line([(xl, yy), (xr, yy)], fill=RUST, width=3)
    for (ya, yb) in ((60, 95), (95, 130)):
        fa, fb = (ya - 24) / 134.0, (yb - 24) / 134.0
        p.d.line([(56 + (8 - 56) * fa, ya), (120 + (168 - 120) * fb, yb)], fill=RUST_L, width=2)
        p.d.line([(120 + (168 - 120) * fa, ya), (56 + (8 - 56) * fb, yb)], fill=RUST_L, width=2)
    # top platform and the winding wheel
    p.r(46, 16, 84, 10, OUT)
    p.r(48, 18, 80, 6, RUST_L)
    p.d.ellipse([70, 0, 106, 36], fill=OUT)
    p.d.ellipse([73, 3, 103, 33], fill=(60, 56, 72, 255))
    p.d.ellipse([83, 13, 93, 23], fill=OUT)
    for a in range(0, 180, 45):
        import math
        dx, dy = math.cos(math.radians(a)) * 14, math.sin(math.radians(a)) * 14
        p.d.line([(88 - dx, 18 - dy), (88 + dx, 18 + dy)], fill=LIGHT, width=2)
    return p


def cage():
    p = Pic(80, 44)
    p.r(0, 34, 80, 10, OUT)
    p.r(1, 35, 78, 8, DARK)
    p.hazard(1, 36, 78, 4)
    for x in (2, 38, 74):
        p.r(x, 4, 4, 32, OUT)
        p.r(x + 1, 4, 2, 32, RUST_L)
    p.r(2, 2, 76, 6, OUT)
    p.r(3, 3, 74, 4, RUST_L)
    p.r(2, 18, 76, 3, OUT)
    p.r(3, 19, 74, 1, RUST_L)
    p.r(36, 0, 8, 4, OUT)
    return p


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for n, fn in [("bay_a", bay_a), ("bay_b", bay_b), ("bay_sign", bay_sign), ("door", door), ("headframe", headframe), ("cage", cage), ("el_window", el_window), ("el_sign", el_sign), ("el_louver", el_louver), ("el_door", el_door), ("el_vent", el_vent), ("el_parapet", el_parapet), ("el_found", el_found), ("el_wall", el_wall)]:
        fn().im.save(os.path.join(out, n + "_in.png"))


# ---- interior (dark palette, matches OutpostArt's code-drawn fallback) ----
def _h(s):
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


I_WALL, I_LIGHT, I_DARK, I_SEAM = _h("2d2733"), _h("3b3342"), _h("221d29"), _h("1c1822")
I_STEEL, I_STEEL_L, I_BEAM = _h("4a4558"), _h("6c6580"), _h("352f3f")
I_FLOOR_TOP, I_FLOOR, I_FLOOR_D = _h("7a6a5e"), _h("4a4048"), _h("2f2830")


def int_wall():
    p = Pic(96, 160)
    p.r(0, 0, 96, 160, I_WALL)
    for x in range(0, 96, 32):
        p.r(x, 0, 1, 104, I_SEAM)
        p.r(x + 1, 0, 1, 104, I_LIGHT)
        for ry in (24, 76):
            p.r(x + 4, ry, 2, 2, I_SEAM)
            p.r(x + 26, ry, 2, 2, I_SEAM)
    p.r(0, 104, 96, 56, I_DARK)
    p.r(0, 104, 96, 2, I_STEEL)
    p.hazard(0, 106, 96, 3)
    for x in range(0, 96, 16):
        p.r(x, 112, 1, 48, I_SEAM)
    return p


def int_floor():
    p = Pic(96, 48)
    p.r(0, 0, 96, 48, I_FLOOR)
    p.r(0, 0, 96, 7, I_FLOOR_TOP)
    p.r(0, 7, 96, 1, I_FLOOR_D)
    for x in range(0, 96, 32):
        p.r(x, 8, 1, 40, I_FLOOR_D)
        p.r(x + 3, 11, 2, 2, I_FLOOR_D)
        p.r(x + 27, 11, 2, 2, I_FLOOR_D)
    p.r(0, 24, 96, 1, I_FLOOR_D)
    return p


def int_ceiling():
    p = Pic(96, 16)
    p.r(0, 0, 96, 16, I_BEAM)
    p.r(0, 14, 96, 2, I_SEAM)
    for x in range(0, 96, 24):
        p.r(x, 2, 1, 12, I_SEAM)
    return p


if __name__ == "__main__":
    out = sys.argv[1]
    for n, fn in [("int_wall", int_wall), ("int_floor", int_floor), ("int_ceiling", int_ceiling)]:
        fn().im.save(os.path.join(out, n + "_in.png"))
