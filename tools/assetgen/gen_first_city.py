"""Carved wall reliefs, ordered as DeepDecor.RELIEFS. Run from any directory."""
import math
import random
from PIL import Image, ImageDraw
from art_common import hexc, save

SIZE = 96
atlas = Image.new("RGBA", (SIZE * 4, SIZE * 2))
ink, shade, rust, brass, light, jade, sea, cream, fire, glow = map(
    hexc, "171d27 272d36 584134 997447 c5a369 315554 578b78 9dc69e a54d2f e18d47".split()
)


def radial(n, r, steps=12, shift=0):
    angle = n * math.tau / steps + shift
    return 48 + round(r * math.sin(angle)), 43 - round(r * math.cos(angle))


def relief(index):
    tile = Image.new("RGBA", (SIZE, SIZE))
    d = ImageDraw.Draw(tile)
    rng = random.Random(3200 + index)

    def box(x, y, x1, y1, color, trim=None):
        d.rectangle((x, y, x1, y1), color, outline=trim)

    def ring(r, color, width=1, fill=None, x=48, y=43):
        d.ellipse((x - r, y - r, x + r, y + r), fill, color, width)

    def beam(x, y, length, face=rust):
        box(x, y, x + length, y + 5, face, ink)
        box(x + 1, y + 1, x + length - 1, y + 1, brass)
        for i in range(x + 3, x + length - 1, 8):
            d.point((i, y + 3), light)

    # Splintered bronze crest, paired piers and a stepped lower cornice.
    for x in (11, 78):
        box(x, 36, x + 7, 83, rust, ink)
        box(x + 2, 37, x + 3, 82, brass)
        for y in (33, 48, 72):
            beam(x - 2, y, 11)
        d.line((x + 4, 13, x + 4, 33), brass, 2)
    beam(10, 81, 76)
    beam(5, 87, 86, jade)
    if index in (2, 3, 5, 7):
        ring(39, ink, 2, shade)
        ring(37, brass, 2)
        ring(33, jade, 3, ink)
        for n in range(24):
            d.line((radial(n, 33, 24), radial(n, 36, 24)), light if n % 2 == 0 else rust, 2)

    if index == 0:  # stacked dwelling niches, warm shutters and hanging cloth
        for level, count in enumerate((1, 3, 3)):
            y = 13 + level * 24
            for i in range(count):
                x = 48 + (i - count // 2) * 21
                ring(10, brass, 2, ink, x, y + 2)
                box(x - 9, y + 2, x + 9, y + 19, ink)
                box(x - 7, y + 1, x + 7, y + 15, rust, shade)
                for j in range(3):
                    box(x - 5 + j * 4, y + 3, x - 4 + j * 4, y + 10, rng.choice([glow, fire, shade]))
                beam(x - 10, y + 15, 20)
        for x in (22, 65):
            d.polygon([(x, 54), (x + 8, 54), (x + 8, 72), (x + 4, 68), (x, 72)], sea, jade)
    elif index == 1:  # aquaponic terraces
        for level, y in enumerate((30, 55, 80)):
            x0 = 27 - level * 5
            for x in range(x0 + 3, 96 - x0, 10):
                top = y - rng.randint(13, 25)
                d.line((x, top, x, y), sea, 2)
                for j in range(top, y - 3, 5):
                    for sign in [-1, 1]:
                        tip = x + rng.randint(4, 9) * sign
                        d.polygon([(x, j + 3), (tip, j - 4), (tip - sign, j + 1), (x, j + 5)],
                                  rng.choice((jade, sea, cream)))
            beam(x0 - 3, y - 3, 104 - x0 * 2, jade)
            for x in (x0, 96 - x0):
                d.line((x, y + 2, x, min(y + 20, 81)), sea, 2)
    elif index == 2:  # nested lenses around a suspended crystal
        for tilt in (0.57, -0.57):
            points = []
            for n in range(65):
                t = math.tau * n / 64
                u, v = 34 * math.cos(t), 13 * math.sin(t)
                points.append((48 + u * math.cos(tilt) + v * math.sin(tilt),
                               43 + u * math.sin(tilt) - v * math.cos(tilt)))
            d.line(points, brass, 2)
        d.polygon([(48, 20), (60, 41), (48, 65), (36, 41)], sea, cream)
        d.polygon([(48, 23), (48, 42), (38, 41)], cream)
        d.polygon([(48, 63), (48, 42), (58, 41)], jade)
        for x, y in [(25, 32), (71, 54), (28, 57)]:
            ring(4, light, 1, jade, x, y)
    elif index == 3:  # impeller
        for n in range(8):
            pts = [radial(n + a, b, 8) for a, b in ((0, 9), (0.1, 20), (0.5, 31), (1, 28), (0.7, 17), (0.3, 9))]
            d.polygon(pts, jade, sea)
            d.line((pts[0], pts[1], pts[2]), cream, 2)
        ring(11, brass, 3, rust)
        ring(6, light, 1, shade)
        ring(2, brass, 1, brass)
    elif index == 4:  # smelting furnace and two zigzag bellows
        box(36, 8, 59, 67, rust, ink)
        for y in range(9, 44, 9):
            beam(33, y, 29)
        for x in (18, 61):
            for y in range(36, 69, 7):
                d.polygon([(x, y), (x + 8, y - 5), (x + 17, y), (x + 8, y + 3)], fire, ink)
                d.line((x, y, x + 8, y - 4, x + 16, y), brass)
        ring(18, brass, 3, rust, 48, 58)
        box(29, 58, 67, 80, rust, ink)
        ring(13, ink, 2, fire, 48, 59)
        box(36, 59, 60, 77, fire)
        for x in range(38, 60, 4):
            box(x, rng.randint(56, 72), x + 2, 76, glow)
            box(x - 1, 54, x, 77, ink)
        beam(28, 76, 40)
    elif index == 5:  # station clock
        ring(29, rust, 2, jade)
        for n in range(12):
            d.line((radial(n, 19 if n % 3 == 0 else 23), radial(n, 26)), light, 2)
        d.line((radial(2, 23), (48, 43), radial(10, 16)), cream, 3)
        ring(5, light, 2, rust)
        beam(18, 76, 60)
    elif index == 6:  # memory tablets
        for i in range(5):
            x = 19 + i * 12
            y = 5 + abs(i - 2) * 10
            box(x, y, x + 10, 80, rust, ink)
            box(x + 2, y + 2, x + 8, 77, jade, brass)
            for j in range(y + 6, 73, 5):
                d.line((x + 3, j, x + rng.randint(4, 7), j), rng.choice((light, cream, ink)))
                d.point((x + 6, j + 1), sea)
            beam(x - 1, y, 12)
    elif index == 7:  # disc of the first sunrise
        for n in range(24):
            d.polygon([radial(n - 0.4, 17, 24), radial(n, 31 if n % 2 == 0 else 25, 24),
                       radial(n + 0.4, 17, 24)], light if n % 2 == 0 else brass)
        ring(16, light, 2, rust)
        ring(12, brass, 2, fire)
        ring(8, glow, 2, light)
        for j in range(3):
            beam(30 - j * 4, 71 + j * 5, 36 + j * 8)
    return tile


if __name__ == "__main__":
    for slot in range(8):
        atlas.paste(relief(slot), ((slot % 4) * SIZE, (slot // 4) * SIZE))
    save(atlas, "first_city.png")
