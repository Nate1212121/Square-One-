"""Builds the night sky and skyline behind the Council tower in the intro
(scenes/story/intro.tscn) and the alarm cutaway (scripts/story/alarm_cutaway.gd)
into assets/sprites/story/, saved into art/story/*.aseprite first and exported
back with the Aseprite CLI. Since 2026-12-04 it's the title screen's night
(design-reference/src/build_title_city.py -> title_city.png), drawn with the
same code as the city outside the office windows (city.py's "The night"): the
navy sky with the indigo glow under the moon and purple low down, the purple
cloud banks, crisp 4-point stars, dark navy towers whose roofs and right edges
catch the moon, their window grids lit orange / cream / yellow / blue.
Run: python3 intro_skyline.py (needs Pillow). Every color is from art/apollo.gpl.

  night_sky.png     416 x 592, hangs at (-8, -56) behind everything: the camera
                    pans from the moon and the clouds over the roof down to the
                    purple low over the street (y 470)
  skyline_far.png   400 x 150 at y 320: the far towers behind the middle distance
                    (with the tall orange one)
  skyline_near.png  400 x 90 at y 380: the blocks across the street

The Council tower covers x 112..288, so only the two sides are drawn.
"""
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from city import (BAYER, CLOUD_RUNS, CLOUD_STARS, NIGHT_FAR_L, NIGHT_MID_L,  # noqa: E402
                  NIGHT_NEAR_L, Canvas, night_building, star)
import random  # noqa: E402

SKY_X, SKY_Y = -8, -56   # where night_sky.png hangs in the world
MOON = (330.0, -6.0, 15.8)    # center (world) and radius: right of the tower, high in the first shot


def bank(cv, part, dx, dy, mirror=False):
    """One of the title's three cloud banks (city.CLOUD_RUNS, part = its x range), moved
    (dx, dy) in the world (mirrored left to right first if asked), with its glowing star."""
    def place(x, y):
        x = (408 - x) if mirror else x
        return x + dx - SKY_X, y + dy - SKY_Y
    mask = set()
    for y, runs in CLOUD_RUNS.items():
        for x0, x1 in runs:
            for x in range(x0, x1 + 1):
                if part[0] <= x <= part[1]:
                    mask.add((x, y))
    for x, y in mask:   # lit body, shaded underside
        c = 'pl0' if any((x, y + k) not in mask for k in (1, 2, 3)) else 'pl1'
        cv.set(*place(x, y), c, wrap=False)
    for x, y in CLOUD_STARS:
        if part[0] <= x <= part[1]:
            px, py = place(x, y)
            for ddx, ddy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, 2), (0, -2),
                             (1, 1), (-1, 1), (1, -1), (-1, -1)):
                cv.set(px + ddx, py + ddy, 'pl2', wrap=False)


LEFT, MIDDLE, RIGHT = (0, 160), (161, 300), (301, 400)   # the title's banks, by x
# Stars (world x, y, kind), out on the sides of the tower and over its roof
STARS = [
    (24, -24, 'small'), (88, -16, 'tall'), (58, 56, 'small'), (14, 80, 'big'), (98, 102, 'small'),
    (298, -22, 'small'), (386, -28, 'small'), (370, -2, 'tall'), (304, 72, 'small'), (392, 88, 'big'),
    (346, 112, 'small'), (298, 140, 'tall'), (70, 124, 'small'),
    (12, 196, 'small'), (102, 212, 'tall'), (54, 234, 'small'), (378, 168, 'small'), (318, 184, 'big'),
    (330, 262, 'small'), (394, 290, 'tall'), (24, 316, 'small'), (300, 316, 'small'), (96, 338, 'small'),
    (362, 330, 'small'),
]


def sky(out):
    W, H = 416, 592
    cv = Canvas(W, H)
    mx, my, r = MOON
    gx, gy = mx - 11.0, my - 41.5   # the glow's middle, where the title has it from its moon
    for y in range(H):
        for x in range(W):
            wx, wy = x + SKY_X, y + SKY_Y
            # the glow (a wide ellipse over the moon) and purple low down, a few px of
            # ordered dither where they meet the navy (city.night_sky's way)
            d = (((wx - gx) / 250.0) ** 2 + ((wy - gy) / 95.0) ** 2) ** 0.5
            c = 'ink1'
            if max(0.0, min(1.0, 0.5 + (1.0 - d) * 10.0)) * 16 > BAYER[y % 4][x % 4]:
                c = 'pu0'
            if max(0.0, min(1.0, 0.5 + (wy - (366.0 - 0.075 * wx)) / 4.0)) * 16 > BAYER[y % 4][x % 4]:
                c = 'pl0'
            cv.set(x, y, c, wrap=False)
    for x, y, kind in STARS:
        star(cv, x - SKY_X, y - SKY_Y, kind)
    for y in range(int(my - r) - 1, int(my + r) + 2):   # lit rim top left, shaded side bottom right
        for x in range(int(mx - r) - 1, int(mx + r) + 2):
            fx, fy = x + 0.5, y + 0.5
            if (fx - mx) ** 2 + (fy - my) ** 2 > r * r:
                continue
            c = 'br5'
            if (fx - mx + 5) ** 2 + (fy - my + 5) ** 2 > r * r:
                c = 'br4'
            elif (fx - mx - 2.5) ** 2 + (fy - my - 2.5) ** 2 > r * r:
                c = 'tn5'
            cv.set(x - SKY_X, y - SKY_Y, c, wrap=False)
    # The title's banks: two under the moon in the first shot, the rest down the sides
    bank(cv, LEFT, -14, -36)    # (clear of the sign)
    bank(cv, RIGHT, 0, -28)    # (under the moon)
    bank(cv, MIDDLE, -143, 98)
    bank(cv, LEFT, 0, 156, mirror=True)
    bank(cv, RIGHT, -17, 204, mirror=True)   # (its flat end, the title's edge, off the left edge)
    cv.rect(0, 470 - SKY_Y, W, H - (470 - SKY_Y), 'ink1')   # under the street (never seen)
    cv.save(os.path.join(out, 'night_sky.png'))


# skyline_far.png: two depths, the far towers behind the middle distance
FAR = [
    # left of the Council tower
    dict(x=0, w=14, top=58), dict(x=12, w=9, top=30, roof='spire', spire=12, face=2),
    dict(x=24, w=20, top=50, roof='step', steps=[(3, 7)]),
    dict(x=48, w=12, top=18, roof='crown'),
    dict(x=62, w=22, top=60), dict(x=84, w=10, top=36, mast=10, crossbar=True), dict(x=96, w=18, top=52),
    # right of it
    dict(x=288, w=16, top=54), dict(x=304, w=10, top=26, roof='spire', spire=14, face=2),
    dict(x=318, w=16, top=48, roof='dome'),
    dict(x=366, w=12, top=22, roof='crown'), dict(x=380, w=20, top=56),
]
# The middle distance, each one's windows lit one color, the title's way: orange, cream,
# yellow, blue, amber, tan ('ink1' = dark)
MID = [
    dict(x=0, w=26, top=84, win='tall', color='br3'),
    dict(x=28, w=16, top=70, roof='step', steps=[(3, 6)], win='dots', color='tn5'),
    dict(x=46, w=30, top=96, win='pair', color='nv2'),
    dict(x=78, w=20, top=64, roof='slant', rise=7, win='tall', color='tn3'),
    dict(x=100, w=14, top=88, win='dots', color='br5'),
    dict(x=288, w=22, top=80, win='tall', color='br4'),
    dict(x=312, w=22, top=94, win='pair', color='tn5'),
    dict(x=336, w=26, top=32, roof='step', steps=[(3, 5), (5, 4)], mast=16, win='tower', color='br3'),
    dict(x=364, w=18, top=72, roof='step', steps=[(3, 6)], win='dots', color='nv2'),
    dict(x=382, w=18, top=90, win='wide', color='br5'),
]
NEAR = [
    dict(x=0, w=30, top=36, roof='water', tank_at=8, win='wide', color='br4'),
    dict(x=32, w=36, top=52, win='big', boxes=[(6, 6, 4)], color='tn5'),
    dict(x=70, w=44, top=24, win='tallbig', color='br3'),
    dict(x=286, w=42, top=42, win='big', color='ink1'),
    dict(x=330, w=28, top=58, roof='water', tank_at=12, win='wide', color='br5'),
    dict(x=358, w=42, top=30, roof='step', steps=[(4, 6)], win='tallbig', color='tn5'),
]


def paint(cv, L, buildings, seed):
    """One depth of buildings the night way (city.night_skyline, onto a given canvas)."""
    rng = random.Random(seed)
    x = 0   # low roofs behind everything, so no gap between two buildings shows sky all the way down
    while x < cv.w:
        w = rng.randint(8, 24)
        night_building(cv, L, dict(x=x, w=w, top=L['base'] + rng.randint(-5, 4)), None)
        x += w
    for b in buildings:   # left to right; later ones stand in front
        wc = b.get('color')
        if wc is None:
            wc = None if rng.random() < L['unlit'] else rng.choice(L['lit'])
        night_building(cv, L, b, wc)


def aseprite_round_trip(out, names):
    """Into Aseprite first (art/story/*.aseprite), then the game's PNG from it."""
    ase = '/Applications/Aseprite.app/Contents/MacOS/aseprite'
    if not os.path.exists(ase):
        print('no Aseprite: left the PNGs as drawn')
        return
    art = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'story')
    os.makedirs(art, exist_ok=True)
    for n in names:
        png, doc = os.path.join(out, n + '.png'), os.path.join(art, n + '.aseprite')
        subprocess.run([ase, '-b', png, '--save-as', doc], check=True, capture_output=True)
        subprocess.run([ase, '-b', doc, '--save-as', png], check=True, capture_output=True)


def main(out, round_trip=True):
    os.makedirs(out, exist_ok=True)
    sky(out)
    far = Canvas(400, 150)
    paint(far, dict(NIGHT_FAR_L, base=66, stop=30), FAR, 31)
    paint(far, dict(NIGHT_MID_L, base=102, stop=20), MID, 37)
    far.save(os.path.join(out, 'skyline_far.png'))
    near = Canvas(400, 90)
    paint(near, dict(NIGHT_NEAR_L, base=64, stop=4), NEAR, 41)
    near.save(os.path.join(out, 'skyline_near.png'))
    if round_trip:
        aseprite_round_trip(out, ['night_sky', 'skyline_far', 'skyline_near'])
    print('ok')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    args = [a for a in sys.argv[1:] if a != '--no-aseprite']
    main(args[0] if args else os.path.join(here, '..', '..', 'assets', 'sprites', 'story'),
         round_trip='--no-aseprite' not in sys.argv)
