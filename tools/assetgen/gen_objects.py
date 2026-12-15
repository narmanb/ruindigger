"""Code-drawn interactive objects and small props, at world pixel size.

    python3 tools/assetgen/gen_objects.py  ->  assets/gen/objects/*.png

Sheets are horizontal strips. Frame orders (hazards.gd / entities.gd /
water_prop.gd / zone_keepsake.gd rely on them):
  valve.png        20x22 x4: heat shut, heat open, coolant shut, coolant open
  valve_wheel.png  9x9   x1: the hand wheel (rotated in game)
  lever.png        20x22 x4: cold off, cold on, hot off, hot on
  bolt.png         12x14 x1: anchor bolt pointing up (plate at the top)
  props.png        12x12 x4: crate, canister, stone, scrap
  keepsakes.png    16x16 x6: Balance.KEEPSAKES order
"""
import os
import sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gen_explosives import canvas, px, outline  # noqa: E402


def sheet(frames):
    w, h = frames[0].size
    out = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.paste(f, (i * w, 0), f)
    return out


# --- valve console: bronze cabinet on a foot, a gauge, a lamp, pipe stubs ---
def valve(system, is_open):
    im = canvas(20, 22)
    d = ImageDraw.Draw(im)
    hot = system == "heat"
    pipe = "#a2552c" if hot else "#3f7f96"
    pipe_hi = "#e0874e" if hot else "#7ec8e0"
    d.rectangle([1, 15, 4, 17], fill=pipe)                         # pipe stubs
    d.line([1, 15, 4, 15], fill=pipe_hi)
    d.rectangle([15, 15, 18, 17], fill=pipe)
    d.line([15, 15, 18, 15], fill=pipe_hi)
    d.rectangle([5, 3, 14, 20], fill="#51422a")                    # cabinet
    d.line([5, 3, 14, 3], fill="#d4b878")
    d.line([5, 4, 5, 20], fill="#7a6640")
    d.line([14, 4, 14, 20], fill="#3a2e1c")
    d.rectangle([4, 20, 15, 21], fill="#3a2e1c")                   # foot
    d.line([4, 20, 15, 20], fill="#6a5636")
    px(d, [(6, 5), (13, 5), (6, 18), (13, 18)], "#b59a5e")         # rivets
    d.rectangle([7, 15, 12, 17], fill="#1c1812")                   # lamp window
    lit = ("#ffb04a" if hot else "#6fe0ff") if is_open else "#2e241a"
    d.rectangle([8, 16, 11, 16], fill=lit)
    if is_open:
        px(d, [(8, 15), (11, 15)], "#fff0c0" if hot else "#d8fbff")
    return outline(im)


def valve_wheel():
    im = canvas(9, 9)
    d = ImageDraw.Draw(im)
    d.ellipse([0, 0, 8, 8], outline="#d4b878")
    d.line([4, 1, 4, 7], fill="#9a8250")
    d.line([1, 4, 7, 4], fill="#9a8250")
    d.rectangle([3, 3, 5, 5], fill="#e8d098")
    d.point((4, 4), fill="#51422a")
    d.point((4, 0), fill="#ff5a3a")                                # handle knob
    return im


# --- bridge lever: a stand with a striped base, a throw arm, a lamp knob ---
def lever(hot, on):
    im = canvas(20, 22)
    d = ImageDraw.Draw(im)
    lamp = "#79edc6" if on else "#ffcf55"
    lamp_hi = "#d8fff0" if on else "#fff2b0"
    # arm: from the pivot (10, 13) toward the knob
    kx = 15 if on else 5
    d.line([10, 13, kx, 5], fill="#dddbc0", width=2)
    d.line([10, 13, kx, 5], fill="#8a8670", width=1)
    d.rectangle([kx - 2, 3, kx + 2, 7], fill=lamp)                  # knob lamp
    d.line([kx - 2, 3, kx + 1, 3], fill=lamp_hi)
    d.rectangle([2, 12, 17, 21], fill="#3c3226")                   # stand
    d.rectangle([3, 13, 16, 20], fill="#74614b")
    d.line([3, 13, 16, 13], fill="#a8916c")
    stripe = "#fa7545" if hot else "#59c5ff"
    d.rectangle([4, 17, 15, 18], fill=stripe)                      # system stripe
    for x in (5, 9, 13):
        d.line([x, 17, x + 1, 18], fill="#2a2018")
    d.rectangle([8, 11, 11, 14], fill="#2a2018")                   # pivot boss
    d.point((9, 12), fill="#c8c0a0")
    px(d, [(4, 15), (15, 15)], lamp)                               # status pips
    return outline(im)


# --- anchor bolt (pointing up: the plate presses the rock above) ---
def bolt():
    im = canvas(12, 14)
    d = ImageDraw.Draw(im)
    d.rectangle([1, 1, 10, 3], fill="#6a6f7a")                      # plate
    d.line([1, 1, 10, 1], fill="#b8c0cc")
    px(d, [(2, 2), (9, 2)], "#3a3f48")
    d.rectangle([5, 4, 6, 9], fill="#9aa2b0")                       # shaft
    d.line([5, 4, 5, 9], fill="#d0d8e4")
    for y in (5, 7):
        d.point((6, y), fill="#5a606c")                             # thread
    d.rectangle([3, 9, 8, 11], fill="#c8d0dc")                      # nut / head
    d.line([3, 9, 8, 9], fill="#eef2f8")
    d.line([3, 11, 8, 11], fill="#7a8290")
    return outline(im)


# --- floating props (sizes match Balance.WATER_PROPS halves) ---
def crate():                       # 12x12
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, 11, 11], fill="#5e3a24")
    d.rectangle([1, 1, 10, 10], fill="#9a6a3e")
    for y in (3, 6, 9):
        d.line([1, y, 10, y], fill="#7e5432")
    d.line([1, 1, 10, 10], fill="#c8955a", width=1)
    d.line([1, 2, 9, 10], fill="#5e3a24")
    d.line([1, 1, 10, 1], fill="#d4a468")
    px(d, [(1, 1), (10, 1), (1, 10), (10, 10)], "#b8c0cc")         # corner nails
    return im


def canister():                    # 8x12, centred in a 12x12 cell
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.rectangle([2, 1, 9, 11], fill="#2f5658")
    d.rectangle([3, 1, 8, 11], fill="#426d70")
    d.line([3, 1, 3, 11], fill="#6a9a98")
    d.rectangle([2, 3, 9, 3], fill="#a0d0bc")
    d.rectangle([2, 8, 9, 8], fill="#a0d0bc")
    d.rectangle([4, 0, 7, 0], fill="#8a9aa8")                       # cap
    d.rectangle([5, 5, 6, 6], fill="#ffd24a")                       # hazard label
    return im


def stone():                       # 10x8, centred
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.polygon([(1, 6), (3, 2), (9, 2), (11, 5), (10, 9), (2, 9)], fill="#736d7e")
    d.line([3, 2, 9, 2], fill="#b0a7ae")
    d.line([2, 3, 1, 6], fill="#958da0")
    d.line([2, 9, 10, 9], fill="#4c4758")
    px(d, [(5, 5), (8, 6), (4, 7)], "#5c5668")
    px(d, [(6, 3), (7, 4)], "#9a92a6")
    return im


def scrap():                       # 10x6, centred
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.polygon([(1, 4), (9, 3), (11, 5), (10, 8), (2, 8)], fill="#6a6d87")
    d.line([1, 4, 9, 3], fill="#bcb5c6")
    d.line([3, 5, 8, 7], fill="#a06850")                            # rust streak
    px(d, [(4, 6), (9, 5)], "#3e4052")
    d.line([2, 8, 10, 8], fill="#45475a")
    return im


# --- zone keepsakes (16x16, item sits on the 14 px plinth line below) ---
def keepsake(i):
    im = canvas(16, 16)
    d = ImageDraw.Draw(im)
    if i == 0:      # Miner's Token: a brass shift token on a string loop
        d.ellipse([3, 4, 12, 13], fill="#c8892c")
        d.ellipse([4, 5, 11, 12], fill="#ffb347")
        d.arc([4, 5, 11, 12], 200, 320, fill="#ffe0a0")
        d.rectangle([7, 7, 8, 10], fill="#8a5a22")                  # stamped mark
        d.point((7, 1), fill="#8a5a22")
        d.line([7, 1, 7, 3], fill="#8a5a22")
    elif i == 1:    # Glowspore Sample: corked vial of glowing spores
        d.rectangle([6, 1, 9, 3], fill="#9a6a3e")                   # cork
        d.rectangle([5, 4, 10, 14], fill="#2a4a48")
        d.rectangle([6, 6, 9, 13], fill="#6ff3d0")
        d.line([6, 6, 6, 13], fill="#c8fff0")
        px(d, [(8, 8), (7, 11), (9, 12)], "#ffffff")
    elif i == 2:    # Engine Cog
        cx, cy = 7.5, 8.5
        import math
        for k in range(8):
            a = k * math.pi / 4
            x, y = cx + math.cos(a) * 6, cy + math.sin(a) * 6
            d.rectangle([round(x) - 1, round(y) - 1, round(x), round(y)], fill="#9a6ad8")
        d.ellipse([3, 4, 12, 13], fill="#bc8cff")
        d.arc([3, 4, 12, 13], 190, 300, fill="#e8d0ff")
        d.ellipse([6, 7, 9, 10], fill="#2a1e3a")
    elif i == 3:    # Aqueduct Seal: stamped square valve seal
        d.rectangle([3, 4, 12, 13], fill="#2e6a96")
        d.rectangle([4, 5, 11, 12], fill="#5fc0ff")
        d.line([4, 5, 11, 5], fill="#c8ecff")
        d.rectangle([5, 7, 10, 7], fill="#1e3a56")
        d.rectangle([5, 10, 10, 10], fill="#1e3a56")
        px(d, [(4, 5), (11, 5), (4, 12), (11, 12)], "#e8f6ff")
    elif i == 4:    # Crystal Bloom: three crystals fanning out
        for (x0, top, c, hi) in ((4, 5, "#b86ad8", "#f0c8ff"), (11, 5, "#b86ad8", "#f0c8ff"), (7, 1, "#ef9aff", "#ffe8ff")):
            d.polygon([(x0, top), (x0 + 2, top + 5), (x0, 13), (x0 - 2, top + 5)], fill=c)
            d.line([x0, top, x0 - 1, top + 4], fill=hi)
        d.rectangle([3, 13, 12, 14], fill="#5a4a6a")
    else:           # First Light: a bronze ring holding a warm lens
        d.ellipse([2, 3, 13, 14], fill="#8a7448")
        d.ellipse([3, 4, 12, 13], fill="#b59a5e")
        d.ellipse([5, 6, 10, 11], fill="#ffb070")
        d.ellipse([6, 7, 9, 10], fill="#ffe0b8")
        d.point((6, 7), fill="#ffffff")
    return outline(im)


def main(out):
    os.makedirs(out, exist_ok=True)
    sheet([valve("heat", False), valve("heat", True), valve("coolant", False), valve("coolant", True)]).save(os.path.join(out, "valve.png"))
    valve_wheel().save(os.path.join(out, "valve_wheel.png"))
    sheet([lever(False, False), lever(False, True), lever(True, False), lever(True, True)]).save(os.path.join(out, "lever.png"))
    bolt().save(os.path.join(out, "bolt.png"))
    sheet([outline(f()) for f in (crate, canister, stone, scrap)]).save(os.path.join(out, "props.png"))
    sheet([keepsake(i) for i in range(6)]).save(os.path.join(out, "keepsakes.png"))


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "assets", "gen", "objects"))
