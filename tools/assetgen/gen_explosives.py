"""Code-drawn explosives and gadgets, at world pixel size (one cell = 16 px).

    python3 tools/assetgen/gen_explosives.py  ->  assets/gen/explosives/*.png

Each sheet is a horizontal strip of frames: charge/sticky/remote/shear/prox and
lure are [off, lit], the rocket is three spin frames of its drill cone, cryo
is a single frame. hazards.gd relies on these frame counts and sizes.
"""
import os
import sys
from PIL import Image, ImageDraw

OUT = "#1a1420"


def canvas(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def px(d, pts, c):
    for p in pts:
        d.point(p, fill=c)


def outline(im):
    """One-pixel dark outline around opaque pixels."""
    src = im.copy()
    w, h = im.size
    d = ImageDraw.Draw(im)
    for y in range(h):
        for x in range(w):
            if src.getpixel((x, y))[3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src.getpixel((nx, ny))[3] and src.getpixel((nx, ny))[:3] != (26, 20, 32):
                    d.point((x, y), fill=OUT)
                    break
    return im


def sticks(d, x0, y0, n, h, body, hi, sh):
    for i in range(n):
        x = x0 + i * 3
        d.rectangle([x, y0, x + 2, y0 + h - 1], fill=body)
        d.line([x, y0, x, y0 + h - 1], fill=hi)
        d.line([x + 2, y0, x + 2, y0 + h - 1], fill=sh)
        d.line([x, y0, x + 2, y0], fill="#e8c9a0")   # paper cap


def charge(lit):
    """Demolition charge: three sticks taped to a little timer box."""
    im = canvas(16, 16)
    d = ImageDraw.Draw(im)
    sticks(d, 3, 4, 3, 10, "#b0262e", "#e0474c", "#6e1420")
    d.rectangle([2, 8, 12, 9], fill="#3a3a44")           # tape band
    d.rectangle([5, 6, 10, 11], fill="#2c2f38")          # timer box
    d.rectangle([6, 7, 9, 8], fill="#ff5040" if lit else "#5a1a18")   # timer face
    d.point((10, 10), fill="#ffd060" if lit else "#6a5020")
    d.line([7, 3, 7, 1], fill="#9a8a70")                 # fuse wire
    d.line([8, 1, 9, 0], fill="#9a8a70")
    return outline(im)


def sticky(lit):
    """Sticky charge: the bundle in a glob of green adhesive."""
    im = charge(lit)
    d = ImageDraw.Draw(im)
    goo = "#5fc23c"
    gd = "#2f7a24"
    gl = "#a8f070"
    d.rectangle([2, 12, 13, 14], fill=goo)
    d.line([2, 14, 13, 14], fill=gd)
    px(d, [(1, 13), (14, 13), (3, 11), (12, 11), (4, 15), (9, 15), (11, 15)], goo)
    px(d, [(3, 12), (7, 12), (11, 12), (1, 5), (2, 6)], gl)
    px(d, [(2, 5), (1, 6), (2, 7)], goo)
    return outline(im)


def remote(lit):
    """Remote charge: a squat grey case with an antenna and a status light."""
    im = canvas(16, 16)
    d = ImageDraw.Draw(im)
    d.rectangle([2, 7, 13, 14], fill="#5d6472")
    d.line([2, 7, 13, 7], fill="#8e97a8")
    d.line([2, 14, 13, 14], fill="#3a3f4a")
    d.rectangle([4, 9, 11, 12], fill="#b0262e")          # charge window
    d.line([4, 9, 11, 9], fill="#e0474c")
    d.line([11, 6, 11, 1], fill="#9aa2b0")               # antenna
    d.point((11, 0), fill="#58c8ff" if lit else "#1f4a66")
    d.point((4, 6), fill="#58c8ff" if lit else "#1f4a66")
    d.point((5, 6), fill="#58c8ff" if lit else "#1f4a66")
    return outline(im)


def shear(lit):
    """Shear charge: a flat blue cutting plate with a shaped-charge ridge."""
    im = canvas(16, 16)
    d = ImageDraw.Draw(im)
    d.rectangle([1, 9, 14, 13], fill="#3d6fae")
    d.line([1, 9, 14, 9], fill="#7fb2ee")
    d.line([1, 13, 14, 13], fill="#22426e")
    d.polygon([(4, 9), (7, 5), (8, 5), (11, 9)], fill="#5a8fd0")
    d.line([7, 5, 8, 5], fill="#bfe0ff")
    d.line([3, 11, 12, 11], fill="#c8d6e8")              # cutting edge line
    d.point((13, 10), fill="#9ff0ff" if lit else "#24486a")
    return outline(im)


def prox(lit):
    """Proximity mine: a low disc with a sensor dome and a light."""
    im = canvas(16, 16)
    d = ImageDraw.Draw(im)
    d.rectangle([1, 11, 14, 14], fill="#4a4e58")
    d.line([1, 11, 14, 11], fill="#7a808e")
    d.line([1, 14, 14, 14], fill="#2c2f36")
    px(d, [(3, 12), (6, 12), (9, 12), (12, 12)], "#d0a030")   # hazard ticks
    d.rectangle([5, 8, 10, 10], fill="#6b7080")
    d.line([5, 8, 10, 8], fill="#a8aebe")
    d.rectangle([7, 6, 8, 7], fill="#ff3a2a" if lit else "#5a1410")
    return outline(im)


def rocket(frame):
    """Drill rocket, pointing right: swept fins, banded body, spinning drill cone."""
    im = canvas(24, 12)
    d = ImageDraw.Draw(im)
    for top in (True, False):
        pts = [(1, 0), (4, 0), (8, 3), (3, 3)] if top else [(1, 11), (4, 11), (8, 8), (3, 8)]
        d.polygon(pts, fill="#b0302a")
        d.line([pts[0], pts[1]], fill="#e05444")
    d.rectangle([3, 3, 15, 8], fill="#8f97a6")                     # body
    d.line([4, 3, 15, 3], fill="#d0d8e4")
    d.line([4, 4, 15, 4], fill="#aab2c0")
    d.line([3, 8, 15, 8], fill="#555c6a")
    d.rectangle([10, 3, 11, 8], fill="#d8a020")                    # band
    d.line([10, 3, 11, 3], fill="#ffd860")
    d.rectangle([1, 4, 2, 7], fill="#3a3f4a")                      # nozzle
    d.polygon([(16, 2), (22, 5), (22, 6), (16, 9)], fill="#b8c0cc")
    d.line([16, 2, 22, 5], fill="#e4eaf2")
    for k in range(2):                                             # flutes turn
        x = 17 + (k * 3 + frame) % 6
        if x > 21:
            continue
        top = 2 + (x - 16) // 2 + 1
        d.line([x, top, x, 11 - top], fill="#6a7280")
    d.point((22, 5), fill="#ffffff")
    return outline(im)


def lure(lit):
    """Lure beacon: a small box with a teal pinger."""
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.rectangle([2, 6, 9, 11], fill="#3d4652")
    d.line([2, 6, 9, 6], fill="#8a9aa8")
    d.rectangle([4, 8, 7, 9], fill="#22282f")
    d.rectangle([5, 3, 6, 5], fill="#66f0e0" if lit else "#1e5a54")
    d.point((5, 2), fill="#c8fff6" if lit else "#1e5a54")
    return outline(im)


def cryo():
    """Cryo canister: frosted cylinder with a blue cap and gauge."""
    im = canvas(12, 12)
    d = ImageDraw.Draw(im)
    d.rectangle([3, 3, 8, 11], fill="#cfe8f2")
    d.line([3, 3, 3, 11], fill="#ffffff")
    d.line([8, 3, 8, 11], fill="#8fb4c4")
    d.rectangle([3, 1, 8, 3], fill="#3fa8e8")
    d.line([3, 1, 8, 1], fill="#8fd8ff")
    d.rectangle([5, 6, 6, 8], fill="#6fd8ff")
    px(d, [(4, 10), (7, 5)], "#ffffff")
    return outline(im)


ITEMS = {
    "charge": [charge(False), charge(True)],
    "sticky": [sticky(False), sticky(True)],
    "remote": [remote(False), remote(True)],
    "shear": [shear(False), shear(True)],
    "prox": [prox(False), prox(True)],
    "rocket": [rocket(f) for f in range(3)],
    "lure": [lure(False), lure(True)],
    "cryo": [cryo()],
}


def main(out):
    os.makedirs(out, exist_ok=True)
    for name, frames in ITEMS.items():
        w, h = frames[0].size
        sheet = Image.new("RGBA", (w * len(frames), h), (0, 0, 0, 0))
        for i, f in enumerate(frames):
            sheet.paste(f, (i * w, 0), f)
        sheet.save(os.path.join(out, name + ".png"))


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(root, "assets", "gen", "explosives"))
