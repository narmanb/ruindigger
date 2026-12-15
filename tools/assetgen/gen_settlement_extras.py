"""Settlement entrance gates and the raider jail cell from Retro Diffusion source art.

    python3 tools/assetgen/gen_settlement_extras.py -> assets/gen/buildings/{gate_<faction>,jail}.png

Source art is in tools/assetgen/source/settlement/ (see its README). The files are
already the right size, so this only copies them where SettlementView looks.
"""
from __future__ import annotations

import os

from PIL import Image

from art_common import OUT

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "source", "settlement")
DST = os.path.join(OUT, "buildings")


def main() -> None:
    os.makedirs(DST, exist_ok=True)
    for n in ["gate_molefolk", "gate_lizardfolk", "gate_raiders", "jail"]:
        im = Image.open(os.path.join(SRC, n + ".png")).convert("RGBA")
        im.save(os.path.join(DST, n + ".png"))
        print(n, im.size)


if __name__ == "__main__":
    main()
