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


def m_generator():
    p = Pic(48, 40)
    p.r(0, 8, 48, 32, OUT)
    p.r(1, 9, 46, 30, (86, 74, 104, 255))
    p.r(1, 9, 46, 3, LIGHT)
    p.r(36, 0, 6, 10, OUT)
    p.r(37, 1, 4, 9, DARK)
    p.d.ellipse([6, 14, 24, 32], fill=OUT)
    p.d.ellipse([8, 16, 22, 30], fill=(210, 200, 170, 255))
    p.r(14, 22, 1, 6, (180, 40, 40, 255))
    for i in range(4):
        p.r(28, 16 + i * 4, 14, 2, OUT)
    p.r(30, 33, 3, 3, (60, 220, 90, 255))
    p.hazard(1, 36, 46, 3)
    return p


def m_tank():
    p = Pic(32, 56)
    p.r(4, 6, 24, 50, OUT)
    p.r(5, 7, 22, 48, (92, 80, 112, 255))
    p.r(5, 7, 5, 48, LIGHT)
    p.r(24, 7, 3, 48, DARK)
    for y in (16, 30, 44):
        p.r(4, y, 24, 3, OUT)
        p.r(5, y + 1, 22, 1, RUST_L)
    p.r(12, 0, 8, 8, OUT)
    p.r(13, 1, 6, 7, RIB)
    p.d.ellipse([10, 20, 22, 32], fill=OUT)
    p.d.ellipse([12, 22, 20, 30], fill=(210, 200, 170, 255))
    p.r(8, 50, 16, 6, OUT)
    return p


def m_breaker():
    p = Pic(28, 36)
    p.r(0, 4, 28, 32, OUT)
    p.r(1, 5, 26, 30, (80, 74, 96, 255))
    p.r(1, 5, 26, 2, LIGHT)
    for r in range(3):
        for c in range(4):
            p.r(4 + c * 6, 10 + r * 8, 3, 5, OUT)
            p.r(4 + c * 6, 10 + (r * 8 if c % 2 else r * 8 + 2), 3, 3, (210, 200, 170, 255))
    p.r(10, 0, 8, 6, OUT)
    p.r(12, 28, 4, 4, RED_)
    return p


def m_manifold():
    p = Pic(40, 36)
    p.r(0, 28, 40, 8, OUT)
    p.r(1, 29, 38, 6, DARK)
    for y in (6, 16, 24):
        p.r(0, y, 40, 5, OUT)
        p.r(1, y + 1, 38, 3, RUST_L)
    for x in (8, 30):
        p.r(x, 0, 5, 30, OUT)
        p.r(x + 1, 1, 3, 28, RUST)
    p.d.ellipse([15, 8, 27, 20], fill=OUT)
    p.d.ellipse([17, 10, 25, 18], fill=(190, 50, 50, 255))
    return p


RED_ = (200, 50, 50, 255)


def m_girder():
    p = Pic(20, 24)
    p.r(7, 0, 6, 16, OUT)
    p.r(8, 0, 4, 16, I_STEEL)
    p.r(2, 14, 16, 5, OUT)
    p.r(3, 15, 14, 3, I_STEEL_L)
    return p


def m_pipe():
    p = Pic(96, 16)
    p.r(0, 5, 96, 6, OUT)
    p.r(0, 6, 96, 4, _h("5c3a2a"))
    p.r(0, 6, 96, 1, _h("8f5a3c"))
    p.r(38, 1, 6, 14, OUT)
    p.r(39, 2, 4, 12, I_STEEL_L)
    p.r(36, 1, 10, 2, I_STEEL)
    return p


WOOD = (150, 98, 54, 255)
WOOD_D = (104, 64, 36, 255)
WOOD_L = (190, 132, 76, 255)


def y_crate():
    p = Pic(28, 28)
    p.r(0, 0, 28, 28, OUT)
    p.r(2, 2, 24, 24, WOOD)
    p.r(2, 2, 24, 3, WOOD_L)
    p.r(2, 23, 24, 3, WOOD_D)
    p.d.line([(3, 3), (24, 24)], fill=WOOD_D, width=2)
    p.d.line([(24, 3), (3, 24)], fill=WOOD_D, width=2)
    return p


def y_barrel():
    p = Pic(20, 28)
    p.r(2, 0, 16, 28, OUT)
    p.r(3, 1, 14, 26, (96, 84, 116, 255))
    p.r(3, 1, 4, 26, LIGHT)
    p.r(2, 6, 16, 3, OUT)
    p.r(2, 19, 16, 3, OUT)
    p.hazard(3, 12, 14, 4)
    return p


def y_pipes():
    p = Pic(56, 26)
    for (x, y) in ((0, 14), (18, 14), (36, 14), (9, 2), (27, 2)):
        p.d.ellipse([x, y, x + 19, y + 11], fill=OUT)
        p.d.ellipse([x + 2, y + 2, x + 17, y + 9], fill=RUST_L)
        p.d.ellipse([x + 6, y + 4, x + 13, y + 7], fill=OUT)
    return p


def y_sign():
    p = Pic(28, 48)
    p.r(12, 14, 4, 34, OUT)
    p.r(13, 14, 2, 34, DARK)
    p.d.polygon([(14, 0), (27, 13), (14, 26), (1, 13)], fill=OUT)
    p.d.polygon([(14, 3), (24, 13), (14, 23), (4, 13)], fill=Y)
    p.r(13, 7, 2, 8, OUT)
    p.r(13, 17, 2, 2, OUT)
    return p


def y_cache():
    p = Pic(32, 22)
    p.r(0, 4, 32, 18, OUT)
    p.r(1, 5, 30, 16, (84, 96, 80, 255))
    p.r(1, 5, 30, 3, (126, 146, 112, 255))
    p.r(0, 0, 32, 8, OUT)
    p.r(1, 1, 30, 5, (100, 114, 92, 255))
    p.r(13, 8, 6, 6, Y)
    p.r(14, 10, 4, 3, OUT)
    return p


def y_lamp():
    p = Pic(24, 64)
    p.r(9, 8, 4, 56, OUT)
    p.r(10, 8, 2, 56, DARK)
    p.r(9, 6, 14, 3, OUT)
    p.r(18, 6, 4, 6, OUT)
    p.r(16, 10, 8, 12, OUT)
    p.r(17, 11, 6, 10, AMBER_L)
    p.r(6, 60, 10, 4, OUT)
    return p


def y_cart():
    p = Pic(48, 32)
    p.r(2, 10, 44, 16, OUT)
    p.r(3, 11, 42, 14, RUST_L)
    p.r(3, 11, 42, 3, (190, 110, 60, 255))
    p.r(6, 4, 36, 8, (70, 60, 80, 255))
    for x in (8, 18, 28):
        p.r(x, 2, 8, 6, (90, 80, 100, 255))
    for cx in (12, 36):
        p.d.ellipse([cx - 6, 20, cx + 6, 32], fill=OUT)
        p.d.ellipse([cx - 3, 23, cx + 3, 29], fill=LIGHT)
    return p


if __name__ == "__main__":
    out = sys.argv[1]
    for n, fn in [("int_wall", int_wall), ("int_floor", int_floor), ("int_ceiling", int_ceiling), ("m_generator", m_generator), ("m_tank", m_tank), ("m_breaker", m_breaker), ("m_manifold", m_manifold), ("m_girder", m_girder), ("m_pipe", m_pipe), ("y_crate", y_crate), ("y_barrel", y_barrel), ("y_pipes", y_pipes), ("y_sign", y_sign), ("y_cache", y_cache), ("y_lamp", y_lamp), ("y_cart", y_cart)]:
        fn().im.save(os.path.join(out, n + "_in.png"))
