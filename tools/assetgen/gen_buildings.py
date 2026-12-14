"""Settlement building sprites from Retro Diffusion source art.

    python3 tools/assetgen/gen_buildings.py   ->  assets/gen/buildings/<kind>.png

Source art is in tools/assetgen/source/buildings/ (see its README): one RD
image per building kind, drawn at the plot's size. This script only
post-processes it. It stands the building on the bottom row, centred in the
plot, and makes the four plot variants (v 0-3) as a horizontal strip by
recolouring (house roofs) or flipping and weathering (raider shacks).

The settlement view (src/world/settlement_view.gd) draws a kind from this
strip when the file exists, and falls back to its procedural drawing
otherwise. Frame width = plot width in cells x 16; height = the faction's
street height (room rows - 2) x 16.
"""
from __future__ import annotations

import colorsys
import os

from PIL import Image, ImageOps

from art_common import OUT

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "buildings")
DST = os.path.join(OUT, "buildings")
CELL = 16

# kind: (plot width in cells, street height in px, variant rule, accent colours)
#   roofs   - the roof's main colour becomes each of ROOFS
#   accent  - the main colour of the top part becomes each accent colour
#   flip    - as drawn, mirrored, as drawn, mirrored
#   weather - as drawn, mirrored, then both darker and rustier
KINDS = {
    # Molefolk (street 80 px)
    "house": (4, 80, "roofs", None),
    "workshop": (6, 80, "flip", None),
    "store": (4, 80, "accent", ["d9703a", "e8c45a", "6fb5a5", "c45a7a"]),
    "farm": (5, 80, "flip", None),
    "tavern": (6, 80, "roofs", None),
    "pump": (2, 80, "flip", None),
    "lift": (2, 80, "flip", None),
    # Lizardfolk (street 96 px). Terraces rise away from the entrance: the
    # art rises to the right and the view mirrors it for entrances on the right.
    "terrace": (5, 96, "same", None),
    "shrine": (4, 96, "flip", None),
    "hatchery": (5, 96, "flip", None),
    "sunstone": (4, 96, "accent", ["4fd1a0", "ffad46", "4fd1a0", "ffad46"]),
    "totem": (2, 96, "flip", None),
    # Raiders (street 80 px)
    "shack": (4, 80, "weather", None),
    "tower": (3, 80, "weather", None),
    "loot": (3, 80, "weather", None),
    "forge": (4, 80, "weather", None),
}

# Molefolk roof colours per variant (settlement_view SHINGLE, shifted by one
# as the procedural house does).
ROOFS = ["4f6a5a", "7a5a8a", "9a7a3a", "8c4a32"]


def place(im: Image.Image, fw: int, fh: int) -> Image.Image:
    """Stand the building on the bottom row, centred."""
    bb = im.getbbox()
    body = im.crop(bb)
    f = Image.new("RGBA", (fw, fh), (0, 0, 0, 0))
    f.alpha_composite(body, ((fw - body.width) // 2, fh - body.height))
    return f


def _hsv(c: tuple) -> tuple:
    return colorsys.rgb_to_hsv(c[0] / 255, c[1] / 255, c[2] / 255)


def roof_mask(im: Image.Image) -> set:
    """Roof pixels: the dominant saturated hue in the top third."""
    px = im.load()
    bb = im.getbbox()
    top = bb[1] + (bb[3] - bb[1]) // 3
    hues: dict = {}
    for y in range(bb[1], top):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a < 200:
                continue
            h, s, v = _hsv((r, g, b))
            if s > 0.2 and v > 0.2:
                key = round(h * 12) % 12
                hues[key] = hues.get(key, 0) + 1
    if not hues:
        return set()
    main = max(hues, key=hues.get)
    out = set()
    for y in range(bb[1], bb[1] + (bb[3] - bb[1]) // 2):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a < 200:
                continue
            h, s, v = _hsv((r, g, b))
            if s > 0.15 and abs(((h * 12 - main + 6) % 12) - 6) <= 1:
                out.add((x, y))
    return out


def recolour(im: Image.Image, pixels: set, target: str) -> Image.Image:
    th, ts, tv = _hsv(tuple(int(target[i:i + 2], 16) for i in (0, 2, 4)))
    out = im.copy()
    px = out.load()
    vs = [_hsv(px[x, y][:3])[2] for x, y in pixels] or [1.0]
    mean_v = sum(vs) / len(vs)
    for x, y in pixels:
        r, g, b, a = px[x, y]
        _h, s, v = _hsv((r, g, b))
        nv = min(1.0, tv * v / max(0.05, mean_v))
        nr, ng, nb = colorsys.hsv_to_rgb(th, min(1.0, ts * (0.6 + s)), nv)
        px[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
    return out


def weather(im: Image.Image, amount: float) -> Image.Image:
    """Darker and rustier."""
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a:
                px[x, y] = (round(min(255, r * (1 - amount * 0.5) + 18 * amount)), round(g * (1 - amount * 0.7)), round(b * (1 - amount * 0.85)), a)
    return out


def variants(kind: str, base: Image.Image) -> list:
    how, accents = KINDS[kind][2], KINDS[kind][3]
    if how == "roofs":
        mask = roof_mask(base)
        return [recolour(base, mask, c) for c in ROOFS]
    if how == "accent":
        mask = roof_mask(base)
        return [recolour(base, mask, c) for c in accents]
    if how == "same":
        return [base] * 4
    flip = ImageOps.mirror(base)
    if how == "flip":
        return [base, flip, base, flip]
    return [base, flip, weather(base, 0.35), weather(flip, 0.35)]


def main() -> None:
    os.makedirs(DST, exist_ok=True)
    for kind, (w, h, _how, _acc) in KINDS.items():
        path = os.path.join(SRC, kind + ".png")
        if not os.path.exists(path):
            continue
        fw = w * CELL
        base = place(Image.open(path).convert("RGBA"), fw, h)
        strip = Image.new("RGBA", (fw * 4, h), (0, 0, 0, 0))
        for i, f in enumerate(variants(kind, base)):
            strip.alpha_composite(f, (i * fw, 0))
        strip.save(os.path.join(DST, kind + ".png"))
        print(kind, strip.size)


if __name__ == "__main__":
    main()
